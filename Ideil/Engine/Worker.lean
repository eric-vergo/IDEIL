/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Std.Sync.Mutex
import Ideil.Engine.Embedded
import Ideil.Engine.Protocol
import Ideil.Rt.IO
import Ideil.Rt.TestHooks

/-!
# Engine worker

The worker process of the supervised engine (`ideil-engine --serve`): it runs the embedded engine
in its own process so that the parent (`Ideil.Engine.Supervised`) can reclaim its memory by
ending it, since imported environments are never freed inside a process.

    ideil-engine --serve [--search-path P]* [--dynlib D]* [--plugin L]* [--options JSON]
                         [--src-root R]* [--skip-kernel-tc] [--interp] [--goal-timeout MS]

`--plugin` and `--options` carry what `lake setup-file` reports under `plugins` and `options`
(the project's plugin libraries and its lakefile's `leanOptions`), which Lean's own file worker
gives its import and its elaboration.

Requests arrive on fd 0, one `ReqMsg` per line (`Ideil.Engine.Protocol`). Mutations
(`openDoc`, `update`) run inline on the reader thread, in order; queries run in
dedicated tasks, so a slow `goalsAt` never blocks an `update`. Every line to fd 1 is written
under one mutex. A poller pushes `Notify.status` and `Notify.diagnostics` when they change
(every 50 ms; diagnostics at most 10/s while busy), and the same push runs, forced, right
before each response: a `waitIdle` answer therefore always follows the final diagnostics.

EOF on stdin (the parent died), a failed write to stdout and `shutdown` end the process with
exit code 0. Two faults let the tests produce failures on demand, in the engine program's test
build only (`ideil-engine-hooks`; the `fault` hook of `Ideil.Rt.TestHooks`, which the product
does not read): `worker-exit-on-goals` exits with code 3 on the first `goalsAt` (a crash), and
`worker-hang-hello` sleeps the `faultHangMs` hook's time (default 60 000 ms) before it starts and
says `hello` (a worker frozen, as by a macOS permission prompt).

## Implementation notes

Process exit and the pid come from the caller (`EngineMain`), which keeps this module free of
the toolchain's process API.

## References

* `docs/decisions/WP2-F1a-memory.md`: why imported environments are never freed in-process.
* `docs/PURITY.md`: which modules may use the toolchain's process API.
-/

namespace Ideil.Engine.Worker

open Ideil.Engine.Protocol Ideil.Rt.IO

/-- The worker's command line (everything after `--serve`). -/
structure Args where
  /-- The `.olean` search path (`--search-path`, repeatable). -/
  searchPath : Array System.FilePath := #[]
  /-- Shared libraries to load before elaborating (`--dynlib`, repeatable). -/
  dynlibs : Array System.FilePath := #[]
  /-- Plugin libraries the import loads (`--plugin`, repeatable; Lake's `plugins`). -/
  plugins : Array System.FilePath := #[]
  /-- The project's options as Lake's JSON object (`--options`; Lake's `options`), `{}` for
  none. -/
  options : String := "{}"
  /-- Source roots for go to definition (`--src-root`, repeatable; `Ideil.Engine.SrcPath`). -/
  srcRoots : Array System.FilePath := #[]
  /-- Skip the kernel's type check of declarations (`--skip-kernel-tc`). -/
  skipKernelTC : Bool := false
  /-- Turn on the `#eval` display through IDEiL's IR interpreter (`--interp`,
  `Embedded.interpDisplay`). -/
  interp : Bool := false
  /-- The embedded engine's goal timeout, in ms (`--goal-timeout`). -/
  goalTimeoutMs : Nat := 5000
  deriving Inhabited

/-- `a` updated by the worker arguments; an error names the first bad one. -/
def parseArgs (a : Args) : List String → Except String Args
  | [] => .ok a
  | "--search-path" :: p :: rest => parseArgs { a with searchPath := a.searchPath.push p } rest
  | "--dynlib" :: p :: rest => parseArgs { a with dynlibs := a.dynlibs.push p } rest
  | "--plugin" :: p :: rest => parseArgs { a with plugins := a.plugins.push p } rest
  | "--options" :: j :: rest =>
    match Lean.Json.parse j >>= Lean.fromJson? (α := Lean.LeanOptions) with
    | .ok _ => parseArgs { a with options := j } rest
    | .error e => .error s!"bad --options ({e})"
  | "--src-root" :: p :: rest => parseArgs { a with srcRoots := a.srcRoots.push p } rest
  | "--skip-kernel-tc" :: rest => parseArgs { a with skipKernelTC := true } rest
  | "--interp" :: rest => parseArgs { a with interp := true } rest
  | "--goal-timeout" :: t :: rest =>
    match t.toNat? with
    | some n => parseArgs { a with goalTimeoutMs := n } rest
    | none => .error s!"bad --goal-timeout '{t}'"
  | x :: _ => .error s!"unexpected worker argument '{x}'"

/-- The inverse of `parseArgs` (used by the parent). -/
def Args.toList (a : Args) : Array String := Id.run do
  let mut out := #["--serve"]
  for p in a.searchPath do out := out ++ #["--search-path", p.toString]
  for p in a.dynlibs do out := out ++ #["--dynlib", p.toString]
  for p in a.plugins do out := out ++ #["--plugin", p.toString]
  if a.options != "{}" then out := out ++ #["--options", a.options]
  for p in a.srcRoots do out := out ++ #["--src-root", p.toString]
  if a.skipKernelTC then out := out.push "--skip-kernel-tc"
  if a.interp then out := out.push "--interp"
  out ++ #["--goal-timeout", toString a.goalTimeoutMs]

/-- The worker's output side, shared by the reader thread, the query tasks and the poller. -/
structure Out where
  /-- Held for every line written to stdout, so lines never interleave. -/
  lock : Std.Mutex Unit
  /-- Mutations applied so far (`Notify.*.seq`). -/
  seq : IO.Ref Nat
  /-- The last status pushed, with its `seq`. -/
  sentStatus : IO.Ref (Option (Nat × EngineStatus))
  /-- The last diagnostics pushed, with their `seq`. -/
  sentDiags : IO.Ref (Option (Nat × Array Diagnostic))
  /-- When the last diagnostics push went out (`IO.monoMsNow`). -/
  lastDiagMs : IO.Ref Nat
  /-- Ends the process with an exit code (given by the caller). -/
  exit : UInt8 → IO Unit

/-! ### Messages that fit a line

The parent reads each line with a cap (`Ideil.Rt.IO.maxLineBytes`, 16 MiB) and drops a line cut
there, so every message text the worker sends is cut first: a diagnostics push or a scratch answer
always reaches the parent, with each cut message saying how much of it is not shown. -/

/-- The most UTF-8 bytes of one message's text that are sent whole. -/
def msgMaxBytes : Nat := 256 * 1024

/-- The most UTF-8 bytes of message text one push or answer sends in all (JSON escaping can make a
byte six, so this stays well below the line cap); past it each message keeps `msgTailBytes`. -/
def pushMaxBytes : Nat := 2 * 1024 * 1024

/-- How much of a message's text is kept once a push used up `pushMaxBytes`. -/
def msgTailBytes : Nat := 256

/-- `text` cut to at most `max` UTF-8 bytes (at a character boundary) with a line saying how many
bytes are not shown; unchanged when it fits. -/
def cutText (text : String) (max : Nat) : String :=
  let n := text.utf8ByteSize
  if n ≤ max then text else
  let bs := text.toUTF8
  -- a character starts at a byte that is not a continuation byte (0b10xxxxxx)
  let start := (List.range 4).find? (fun k => k ≤ max && (bs[max - k]?.getD 0) &&& 0xC0 != 0x80)
  let cut := max - start.getD 0
  let kept := (String.fromUTF8? (bs.extract 0 cut)).getD ""
  kept ++ s!"\n… [{n - kept.utf8ByteSize} more bytes of this message not shown: {n} in all]"

/-- `ds` with each message cut so that the push fits a line (module section above): at most
`msgMaxBytes` each, and once `pushMaxBytes` were sent, `msgTailBytes` each. -/
def capMessages (ds : Array Diagnostic) : Array Diagnostic := Id.run do
  let mut used := 0
  let mut out := #[]
  for d in ds do
    let max := if used ≥ pushMaxBytes then msgTailBytes else msgMaxBytes
    let m := cutText d.message max
    used := used + m.utf8ByteSize
    out := out.push { d with message := m }
  return out

/-- Writes one line; a dead parent ends the worker. Call under `o.lock`. -/
def writeMsg (o : Out) (m : Msg) : IO Unit := do
  try (Fd.mk 1).writeAll (encodeLine m ++ "\n").toUTF8
  catch _ => o.exit 0

/-- Pushes status/diagnostics that changed since the last push. Call under `o.lock`. -/
def pushState (o : Out) (eng : Engine) (force : Bool) : IO Unit := do
  let s1 ← o.seq.get
  let st ← eng.status
  let ds ← eng.diagnostics
  -- a mutation in between: these values may belong to either version, push next time
  if (← o.seq.get) != s1 then return
  if (← o.sentStatus.get) != some (s1, st) then
    writeMsg o (.notify (.status s1 st))
    o.sentStatus.set (some (s1, st))
  if (← o.sentDiags.get) != some (s1, ds) then
    let now ← IO.monoMsNow
    if force || !st.busy || now ≥ (← o.lastDiagMs.get) + 100 then
      writeMsg o (.notify (.diagnostics s1 (capMessages ds)))
      o.sentDiags.set (some (s1, ds))
      o.lastDiagMs.set now

/-- Sends the answer `r` to request `id`, after a forced push of the status and diagnostics. -/
def respond (o : Out) (eng : Engine) (id : Nat) (r : Resp) : IO Unit :=
  o.lock.atomically (m := IO) do
    pushState o eng true
    writeMsg o (.resp id r)

/-- Answers a query. Mutations and `shutdown` are handled in `serve`. -/
def query (eng : Engine) : Req → IO Resp
  | .goalsAt pos => return .goals (← eng.goalsAt pos)
  | .waitIdle t => return .bool (← eng.waitIdle t)
  | .hoverAt pos => return .hover (← eng.hoverAt pos)
  | .definitionAt pos => return .locations (← eng.definitionAt pos)
  | .completionsAt pos m r => return .completions (← eng.completionsAt pos m r)
  | .semanticTokens => return .tokens ((← eng.semanticTokens).map WireTokens.ofTokens)
  | .symbols => return .symbols (← eng.symbols)
  | .referencesAt pos => return .ranges (← eng.referencesAt pos)
  | .renameAt pos n => return .edits (← eng.renameAt pos n)
  | .goalsStructuredAt pos w spans => return .structured (← eng.goalsStructuredAt pos w spans)
  | .declStatus => return .declStatus (← eng.declStatus)
  | .auditDecls => return .audit (← eng.auditDecls)
  | .kernelCheck => return .kernel (← eng.kernelCheck)
  | .verify checker t => return .verdict (← eng.verify checker t)
  | .hoverGoalTerm pos g part line col w =>
    return .goalHover (← eng.hoverGoalTerm pos g part line col w)
  | .codeActionsAt r => return .codeActions (← eng.codeActionsAt r)
  | .evalScratch t => return .scratch (capMessages (← eng.evalScratch t))
  | .inputs => return .inputs (← eng.inputs)
  | r => return .error s!"not a query: {repr r}"

/-- The project's options of `a` (`Args.options`, checked by `parseArgs`). -/
def Args.leanOptions (a : Args) : Lean.LeanOptions :=
  ((Lean.Json.parse a.options >>= Lean.fromJson?).toOption).getD {}

/-- The worker's main loop: creates the embedded engine, says `hello` with `pid`, starts the
50 ms poller and serves requests from stdin until EOF or `shutdown`; then calls `exit 0`. A
request `extra` answers (`some`) runs on a thread of its own like a query: the caller's handler
for the requests that are not `Engine` fields (`Req.autoBlueprint`). -/
partial def serve (permit : Ideil.Rt.Permit .engine) (a : Args) (pid : Nat)
    (exit : UInt8 → IO Unit)
    (extra : Req → Option (IO Resp) := fun _ => none) : IO Unit := do
  if (← Ideil.Rt.TestHooks.get .fault) == some "worker-hang-hello" then
    IO.sleep (← Ideil.Rt.TestHooks.nat .faultHangMs 60000).toUInt32
  let eng ← Embedded.create permit a.goalTimeoutMs a.skipKernelTC (searchPath := a.searchPath)
    (dynlibs := a.dynlibs) (srcRoots := a.srcRoots) (options := a.leanOptions)
    (plugins := a.plugins)
  Embedded.interpDisplay.set a.interp
  let o : Out := {
    lock := ← Std.Mutex.new ()
    seq := ← IO.mkRef 0
    sentStatus := ← IO.mkRef none
    sentDiags := ← IO.mkRef none
    lastDiagMs := ← IO.mkRef 0
    exit
  }
  let exitOnGoals := (← Ideil.Rt.TestHooks.get .fault) == some "worker-exit-on-goals"
  o.lock.atomically (m := IO) (writeMsg o (.notify (.hello pid)))
  let _ ← IO.asTask (prio := .dedicated) do
    repeat
      IO.sleep 50
      try o.lock.atomically (m := IO) (pushState o eng false)
      catch e => IO.eprintln s!"worker: status poll: {e}"
  let rd ← LineReader.new (Fd.mk 0)
  let mutation (id : Nat) (k : IO Unit) : IO Unit := do
    let r ← try k; pure Resp.unit catch e => pure (.error (toString e))
    o.seq.modify (· + 1)
    respond o eng id r
  repeat
    let some line ← rd.next | break
    if line.trimAscii.isEmpty then continue
    match decodeLine (α := ReqMsg) line with
    | .error e => IO.eprintln s!"worker: bad request ({e}): {line.take 200}"
    | .ok { id, req } =>
      match req with
      | .openDoc path text => mutation id (eng.openDoc path text)
      | .update v text => mutation id (eng.update v text)
      | .shutdown =>
        respond o eng id .unit
        eng.shutdown
        exit 0
      | .goalsAt _ =>
        if exitOnGoals then
          IO.eprintln "worker: the test fault worker-exit-on-goals"
          exit 3
        let _ ← IO.asTask (prio := .dedicated) do
          let r ← try query eng req catch e => pure (.error (toString e))
          respond o eng id r
      | _ =>
        let _ ← IO.asTask (prio := .dedicated) do
          let r ← try (extra req).getD (query eng req) catch e => pure (.error (toString e))
          respond o eng id r
  exit 0

end Ideil.Engine.Worker
