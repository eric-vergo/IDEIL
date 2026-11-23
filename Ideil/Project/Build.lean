/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.Permit
import Ideil.Project.Workspace
import Ideil.Rt.IO
import Ideil.Project.BlueprintCache

/-!
# `lake build` runner

Runs the workspace toolchain's `lake` in the project root as a background process and collects its
output, for the Build panel and the blueprint commands. A `Run` is a handle on one such process:
the UI thread reads it with `Run.snapshot` from `Hooks.poll`, which only reads refs and never
blocks.

## Main definitions

* `start`, `startWith`: spawn `lake build` (or any `lake <sub>`) and return at once. Two background
  tasks append stdout and stderr lines to one ref as they arrive; a third waits for the exit code.
* `Run.cancel`: ends a run and its descendants.
* `parseLocation`, `parseOutput`: the `file:line:col` diagnostics of the output.
* `startBlueprint`: a blueprint build, one-shot or through a resident session.
* `finishedSummary`, `lastErrorLine?`: the status line of a finished run; a failure without a
  parsed error quotes its last error line.

## Implementation notes

`parseLocation` recognises both `error: Path/File.lean:6:8: msg` (Lake's log prefix) and
`Path/File.lean:6:8: error: msg` (plain `lean`).

`BuildKind.blueprint` is `lake exe vbp build --verbose`, `.blueprintServe` the same with `--serve`
(the embedded preview server prints `Preview URL: http://127.0.0.1:<port>/`, kept in `Run.url`).
`Run.cancel` ends a run and its descendants (SIGTERM, 300 ms later SIGKILL; exit code 130, a last
line `cancelled`).

## References

* `docs/design/blueprint.md`: the idle timeout of the resident session.
-/

namespace Ideil.Project

/-- A `file:line:col` diagnostic found in build output. -/
structure BuildError where
  /-- Path as printed (relative to the workspace root unless absolute). -/
  file : String
  /-- 1-based line, as printed. -/
  line : Nat
  /-- 1-based column, as printed. -/
  col : Nat
  /-- `true` for an `error`, `false` for a `warning`. -/
  isError : Bool
  /-- The text after the severity and the location. -/
  message : String
  /-- Index of the output line it came from. -/
  outLine : Nat
  deriving Repr, Inhabited, BEq

private def natPrefix (s : String) : Option (Nat × String) :=
  let ds := s.takeWhile Char.isDigit |>.toString
  if ds.isEmpty then none else some (ds.toNat!, (s.drop ds.length).toString)

/-- `PATH.lean:L:C: REST` at the start of `s`. -/
private def locPrefix (s : String) : Option (String × Nat × Nat × String) := do
  -- the path ends at the first ".lean:" followed by digits
  let parts := s.splitOn ".lean:"
  guard (parts.length ≥ 2)
  let file := parts[0]! ++ ".lean"
  let rest := ".lean:".intercalate (parts.drop 1)
  let (line, rest) ← natPrefix rest
  guard (rest.startsWith ":")
  let (col, rest) ← natPrefix (rest.drop 1).toString
  guard (rest.startsWith ":")
  guard (!file.contains ' ')
  return (file, line, col, (rest.drop 1).trimAscii.toString)

/-- Recognise one build-output line. -/
def parseLocation (outLine : Nat) (l : String) : Option BuildError := do
  let l := l.trimAscii.toString
  for (pfx, isError) in [("error: ", true), ("warning: ", false)] do
    if l.startsWith pfx then
      if let some (file, line, col, msg) := locPrefix (l.drop pfx.length).toString then
        return { file, line, col, isError, message := msg, outLine }
  let (file, line, col, rest) ← locPrefix l
  if rest.startsWith "error:" then
    return { file, line, col, isError := true, message := (rest.drop 6).trimAscii.toString,
             outLine }
  if rest.startsWith "warning:" then
    return { file, line, col, isError := false, message := (rest.drop 8).trimAscii.toString,
             outLine }
  none

/-- The diagnostics (`parseLocation`) of an output, in order; `outLine` is the 0-based index of
the line each came from. -/
def parseOutput (lines : Array String) : Array BuildError := Id.run do
  let mut out := #[]
  for h : i in [0:lines.size] do
    if let some e := parseLocation i lines[i] then out := out.push e
  return out

/-- Strip ANSI escape sequences and carriage-return progress redraws. -/
def cleanLine (s : String) : String := Id.run do
  let s := match (s.splitOn "\r").getLast? with | some t => t | none => s
  let mut out := ""
  let mut esc := false
  for c in s.toList do
    if esc then
      if c.isAlpha then esc := false
    else if c == '\x1b' then esc := true
    else if c == '\t' then out := out ++ "  "
    else if c.toNat ≥ 0x20 then out := out.push c
  return out

/-! ## Build kinds and the blueprint's output -/

/-- What a `Run` runs: `lake build`, `lake exe vbp build --verbose`, or the same with `--serve`. -/
inductive BuildKind
  /-- `lake build`. -/
  | lake
  /-- `lake exe vbp build --verbose`. -/
  | blueprint
  /-- `lake exe vbp build --verbose --serve`: the build, then the preview server. -/
  | blueprintServe
  deriving Repr, BEq, Inhabited

/-- The `lake` arguments of a kind. -/
def vbpArgs : BuildKind → Array String
  | .lake => #["build", "--no-ansi"]
  | .blueprint => #["exe", "vbp", "build", "--verbose"]
  | .blueprintServe => #["exe", "vbp", "build", "--verbose", "--serve"]

/-- `Preview URL: http://127.0.0.1:8123/` → the URL (trimmed; anything after a space dropped). -/
def parsePreviewUrl? (line : String) : Option String :=
  let l := (cleanLine line).trimAscii.toString
  let key := "Preview URL:"
  if !l.startsWith key then none else
  let rest := ((l.drop key.length).trimAscii.toString.splitOn " ").headD ""
  if rest.startsWith "http://" || rest.startsWith "https://" then some rest else none

/-- The port of a preview URL (`http://127.0.0.1:8123/` → `8123`). -/
def previewPort? (url : String) : Option Nat :=
  match url.splitOn "://" with
  | [_, rest] =>
    let host := (rest.splitOn "/").headD ""
    match host.splitOn ":" with
    | [_, p] => p.toNat?
    | _ => none
  | _ => none

/-- A `vbp build --verbose` progress line: `Blueprint: starting …` / `Blueprint: finished … in Nms`
(shown dimmed in the Build panel). -/
def isBlueprintProgress (line : String) : Bool :=
  let l := line.trimAscii.toString
  l.startsWith "Blueprint: starting" || l.startsWith "Blueprint: finished" ||
    l.startsWith "Blueprint: building" || l.startsWith "Blueprint: writing" ||
    l.startsWith "Blueprint: skipping" || l.startsWith "vbp resident:"

/-- `parseOutput` for a run of `kind`: a blueprint run's progress lines
(`isBlueprintProgress`) are never diagnostics, whatever they mention. -/
def parseOutputFor (kind : BuildKind) (lines : Array String) : Array BuildError :=
  if kind == .lake then parseOutput lines
  else (parseOutput lines).filter fun e => !isBlueprintProgress (lines.getD e.outLine "")

/-! ## The status line -/

/-- The longest error line `finishedSummary` quotes (longer ones are cut with `…`). -/
def summaryLineMax : Nat := 120

/-- The line a failed run's summary quotes when its output has no parsed error: the last line
that starts with `error:` (Lake's and `lean`'s form), Lake's closing `error: build failed` only
when there is no other; else the last non-empty line that is neither the command (`$ …`) nor a
blueprint progress line. Cut to `summaryLineMax` characters. -/
def lastErrorLine? (lines : Array String) : Option String := Id.run do
  let ls : Array String := lines.map (fun l => (cleanLine l).trimAscii.toString)
  let errs := ls.filter (·.startsWith "error:")
  let pick : Option String := match (errs.filter (· != "error: build failed")).back? with
    | some l => some l
    | none => errs.back?.orElse fun _ =>
      (ls.filter fun (l : String) => !l.isEmpty && !l.startsWith "$ " &&
        !isBlueprintProgress l).back?
  return pick.map fun (l : String) =>
    if l.length ≤ summaryLineMax then l else (l.take (summaryLineMax - 1)).toString ++ "…"

/-- The summary of a finished run (the Build panel's header and the message line when it ends):
`exit 0 in 2.1 s, 0 errors`; a failing run whose output has no parsed error quotes its last
error line (`lastErrorLine?`) in place of `0 errors`: `exit 1 in 0.4 s: error: unknown
executable vbp`. -/
def finishedSummary (exit : UInt32) (secs : String) (nErr : Nat) (lines : Array String) :
    String :=
  let head := s!"exit {exit} in {secs}"
  if exit != 0 && nErr == 0 then
    match lastErrorLine? lines with
    | some l => s!"{head}: {l}"
    | none => s!"{head}, 0 errors"
  else s!"{head}, {if nErr == 1 then "1 error" else s!"{nErr} errors"}"

/-- The state of a `Run` at one moment, as `Run.snapshot` reads it. -/
structure Snapshot where
  /-- The output lines so far (ANSI sequences removed), stdout and stderr interleaved. -/
  lines : Array String
  /-- Exit code once finished (`none` while running). -/
  exitCode? : Option UInt32
  /-- Milliseconds since the start; the run's duration once it has finished. -/
  elapsedMs : Nat
  /-- The preview URL once the server printed it (`.blueprintServe`). -/
  url? : Option String := none
  deriving Inhabited

/-- A `lake` run in a workspace root: the refs its background tasks fill and the UI reads. -/
structure Run where
  /-- The workspace root the run's process works in. -/
  root : System.FilePath
  /-- What runs. -/
  kind : BuildKind := .lake
  /-- The output lines so far; appended by the pump tasks. -/
  lines : IO.Ref (Array String)
  /-- The exit code, `none` while the run is going; set once by the waiter task. -/
  exitCode : IO.Ref (Option UInt32)
  /-- `Rt.IO.monoMs` at the start. -/
  startMs : Nat
  /-- `Rt.IO.monoMs` at the end (0 until the run has finished). -/
  endMs : IO.Ref Nat
  /-- The `lake` child (`none` when the spawn failed or the run is synthetic). -/
  child? : Option Ideil.Rt.IO.Child := none
  /-- The `Preview URL` once printed. -/
  url : IO.Ref (Option String)
  /-- `cancel` was called (the waiter reports exit 130 and `cancelled`). -/
  cancelled : IO.Ref Bool

namespace Run

/-- The run's current `Snapshot`; only reads refs, so the UI thread may call it. -/
def snapshot (r : Run) : IO Snapshot := do
  let code ← r.exitCode.get
  let now ← Ideil.Rt.IO.monoMs
  let stop ← if code.isSome then r.endMs.get else pure now
  return { lines := ← r.lines.get, exitCode? := code, elapsedMs := stop - r.startMs,
           url? := ← r.url.get }

/-- Whether the run has not finished yet (no exit code). -/
def running (r : Run) : IO Bool := return (← r.exitCode.get).isNone

/-- A finished synthetic run that only shows `lines` (no process). -/
def message (root : System.FilePath) (lines : Array String) (kind : BuildKind := .lake)
    (code : UInt32 := 1) : IO Run := do
  let now ← Ideil.Rt.IO.monoMs
  return { root, kind, lines := ← IO.mkRef lines, exitCode := ← IO.mkRef (some code),
           startMs := now, endMs := ← IO.mkRef now, url := ← IO.mkRef none,
           cancelled := ← IO.mkRef false }

/-- SIGSTOP / SIGCONT numbers (macOS 17 / 19, Linux 19 / 18). -/
private def sigStop : UInt32 := if System.Platform.isOSX then 17 else 19
private def sigCont : UInt32 := if System.Platform.isOSX then 19 else 18

/-- End the run: the child is stopped first (SIGSTOP, so it cannot fork while its tree is
listed), its descendants (`lake` → `vbp` → the preview server, `Rt.IO.descendants`) and the child
get SIGTERM (then SIGCONT, so the child handles it) and SIGKILL 300 ms later if still alive (in a
task; the UI thread never waits). The waiter task then reports exit 130 and appends `cancelled`. -/
def cancel (r : Run) : IO Unit := do
  let some c := r.child? | return
  if (← r.exitCode.get).isSome then return
  r.cancelled.set true
  try c.kill sigStop catch _ => pure ()
  let kids ← try Ideil.Rt.IO.descendants c.pid.toNat catch _ => pure #[]
  if (← IO.getEnv "IDEIL_BUILD_TRACE").isSome then  -- what the cancel found (stderr)
    IO.eprintln s!"build cancel: child {c.pid} descendants {kids} at {← Ideil.Rt.IO.monoMs}"
  Ideil.Rt.IO.killAll kids 15
  try c.kill 15 catch _ => pure ()
  try c.kill sigCont catch _ => pure ()
  let _ ← IO.asTask (prio := .dedicated) do
    IO.sleep 300
    if (← r.exitCode.get).isNone then
      Ideil.Rt.IO.killAll kids 9
      try c.kill 9 catch _ => pure ()

end Run

private partial def pump (r : Ideil.Rt.IO.LineReader) (lines : IO.Ref (Array String))
    (url : IO.Ref (Option String)) : IO Unit := do
  let some l ← r.next | return
  let l := cleanLine (l.trimAsciiEnd.toString)
  if let some u := parsePreviewUrl? l then url.set (some u)
  lines.modify (·.push l)
  pump r lines url

/-- Pump a pipe into `lines` until EOF, then close it. -/
private def pumpFd (fd? : Option Ideil.Rt.IO.Fd) (lines : IO.Ref (Array String))
    (url : IO.Ref (Option String)) : IO Unit := do
  let some fd := fd? | return
  try pump (← Ideil.Rt.IO.LineReader.new fd) lines url finally fd.close

/-- The class a build runs at, with all it starts. A build IDEiL starts by itself (`byHand` false:
a rebuild on save) is clamped at utility, so that the active file's worker and the editor keep the
performance cores while it fills the others (`Ideil.Rt.Qos`); a build the user started (`byHand`:
the Build commands, F7) runs at the normal priority, as a build typed in a terminal does. -/
def buildQos (byHand : Bool) : Ideil.Rt.IO.SpawnQos := if byHand then .inherit else .utility

/-- The generator's variable for the file that records the exports a kernel replay accepted. -/
def replayRecordVar : String := "VERSO_BLUEPRINT_KERNEL_REPLAY_RECORD"

/-- The file name of the record of exports both of a kernel replay's checkers accepted (the
generator's own name for it, `kernel-replay-checkers.json`). -/
def replayRecordName : String := "kernel-replay-checkers.json"

/-- The generator's variables that name the programs its kernel replay runs as `con-leche` and
`con-ron`, and its switch of the replay (`off`). -/
def replayCheckerVars : Array String :=
  #["VERSO_BLUEPRINT_CON_LECHE", "VERSO_BLUEPRINT_CON_RON", "VERSO_BLUEPRINT_KERNEL_CHECKER"]

/-- The values of `replayCheckerVars` a generator IDEiL starts gets. In the product each is
removed from the environment the generator would inherit, so the environment IDEiL was started
with cannot choose the checkers behind a site's "proved": the generator runs those of the
project's Lean installation (`LEAN_SYSROOT`'s `bin`). In the test build each takes its test hook's
value (`siteConLeche`, `siteConRon`, `siteKernelChecker`), and is removed when the hook is unset:
the replay flows' stand-in checkers. -/
def replayCheckerEnv : IO (Array (String × Option String)) := do
  let hooks := #[Ideil.Rt.TestHooks.Hook.siteConLeche, .siteConRon, .siteKernelChecker]
  (replayCheckerVars.zip hooks).mapM fun (var, h) => return (var, ← Ideil.Rt.TestHooks.get h)

/-- The environment a blueprint build adds: the record of the generator's kernel replay is kept
in IDEiL's blueprint cache (`BlueprintCache.dir`, `replayRecordName`), and nowhere when that
cache is off (an empty value: no record), so a build IDEiL starts writes no file of the
generator's own into the user's cache folder and reads no record the environment names; the
checker variables are `replayCheckerEnv`'s. -/
def replayRecordEnv : IO (Array (String × Option String)) := do
  let file := (← BlueprintCache.dir).map (· / replayRecordName)
  return #[(replayRecordVar, some ((file.map (·.toString)).getD ""))] ++ (← replayCheckerEnv)

/-- Start `<binDir>/lake <sub>` in the workspace root as a run of `kind`, at `buildQos byHand`, in
a process group that ends with the editor (`Ideil.Rt.IO.SpawnArgs.ownGroup`). A blueprint build
gets `replayRecordEnv`. -/
def startWith {e : Ideil.Rt.Permit.For} (permit : Ideil.Rt.Permit e)
    (ws : Workspace) (kind : BuildKind) (sub : Array String) (byHand : Bool := true) :
    IO Run := do
  -- a malformed or missing toolchain: the reason, and no build with another toolchain
  if let some why ← ws.toolchainProblem? then
    return ← Run.message ws.root #[s!"$ lake {" ".intercalate sub.toList}".trimAscii.toString, why]
      kind
  let lake := (← binDir (some ws)) / "lake"
  let lines ← IO.mkRef #[s!"$ lake {" ".intercalate sub.toList}".trimAscii.toString]
  let exitCode ← IO.mkRef none
  let endMs ← IO.mkRef 0
  let url ← IO.mkRef none
  let cancelled ← IO.mkRef false
  let startMs ← Ideil.Rt.IO.monoMs
  let env ← if kind == .lake then pure #[] else replayRecordEnv
  let child? ← try
      some <$> permit.spawn {
        cmd := lake.toString, args := sub, cwd := some ws.root, env
        stdin := .null, stdout := .piped, stderr := .piped, qos := buildQos byHand,
        ownGroup := true }
    catch e =>
      lines.modify (·.push s!"cannot run {lake}: {e}")
      endMs.set (← Ideil.Rt.IO.monoMs)
      exitCode.set (some 127)
      pure none
  let r : Run :=
    { root := ws.root, kind, lines, exitCode, startMs, endMs, child?, url, cancelled }
  if let some child := child? then
    let outT ← IO.asTask (prio := .dedicated) (pumpFd child.stdout? lines url)
    let errT ← IO.asTask (prio := .dedicated) (pumpFd child.stderr? lines url)
    let _ ← IO.asTask (prio := .dedicated) do
      let code ← try child.wait catch _ => pure 255
      -- drain the pipes before reporting the end
      let _ ← IO.wait outT
      let _ ← IO.wait errT
      let wasCancelled ← cancelled.get
      if wasCancelled then lines.modify (·.push "cancelled")
      endMs.set (← Ideil.Rt.IO.monoMs)
      exitCode.set (some (if wasCancelled then 130 else code))
  return r

/-- Start `lake build` (extra `args` appended) in the workspace root, at the normal priority
(`byHand`, the default: F7) or clamped at utility. -/
def start {e : Ideil.Rt.Permit.For} (permit : Ideil.Rt.Permit e)
    (ws : Workspace) (args : Array String := #[]) (byHand : Bool := true) : IO Run :=
  startWith permit ws .lake (vbpArgs .lake ++ args) byHand

/-! ## Resident blueprint builds

A project whose VersoBlueprint has `vbp build --resident` (`BlueprintCache.residentAvailable`)
builds through one long-lived `lake exe vbp build --verbose [flags] --resident` per workspace: the
session builds once when it starts, then once per request line written to its stdin (`build`, or
`build --full` for Rebuild (force)); every build it serves ends with a line `vbp resident: done
exit=<n> mode=<full|chapters|unchanged> ms=<t> chapters=<…>`. When only included chapters changed
it elaborates them in-process (seconds instead of a full Lake rebuild); anything else goes through
Lake. Its output is byte-identical to `vbp build` (verso-blueprint's MANUAL, "Resident builds").

`startBlueprint` keeps the interface of a one-shot run: it returns a `Run` that collects the lines
of that one request and ends at its `done` line, so the bridge (freshness, page reloads, cancel)
is the same for both. A session that ends (cancel, a crash, `vbp resident: restart` after a
lakefile change) is started again by the next request. One session at a time: a request for
another workspace ends the previous session. Quitting IDEiL closes the session's stdin, which ends
it. -/

/-- The `done` line of a resident build. -/
structure ResidentDone where
  /-- The exit code of the build. -/
  exit : UInt32
  /-- How the session built: `full` (a Lake build and a reload), `chapters` (the changed chapters
  elaborated in the session), `unchanged` (nothing changed; the generator ran again), or
  `prepare` (the reply to a `prepare` hint, which builds nothing). -/
  mode : String
  /-- The build time the session reports, in milliseconds. -/
  ms : Nat
  /-- The chapter modules it elaborated again (for `prepare`, the one it prepared); empty when it
  names none. -/
  chapters : Array String
  deriving Repr, BEq, Inhabited

/-- `vbp resident: done exit=0 mode=chapters ms=2230 chapters=A.B,C` → its fields. -/
def parseResidentDone? (line : String) : Option ResidentDone := do
  let l := (cleanLine line).trimAscii.toString
  let key := "vbp resident: done "
  guard (l.startsWith key)
  let fields := ((l.drop key.length).toString.splitOn " ").filterMap fun f =>
    match f.splitOn "=" with
    | k :: v => some (k, "=".intercalate v)
    | [] => none
  let get (k : String) : Option String := (fields.find? (·.1 == k)).map (·.2)
  let exit ← (← get "exit").toNat?
  return { exit := exit.toUInt32, mode := (get "mode").getD "",
           ms := ((get "ms").bind String.toNat?).getD 0,
           chapters := ((get "chapters").getD "").splitOn "," |>.filter (!·.isEmpty) |>.toArray }

/-- `vbp resident: restart (…)`: the session ended because the workspace configuration changed. -/
def isResidentRestart (line : String) : Bool :=
  (cleanLine line).trimAscii.toString.startsWith "vbp resident: restart"

/-- The `lake` arguments that start a session. -/
def residentArgs (flags : Array String) : Array String :=
  vbpArgs .blueprint ++ flags ++ #["--resident"]

/-- The request line for one build (`full`: Lake builds the generator's imports first). -/
def residentRequest (full : Bool) : String :=
  if full then "build --full" else "build"

/-- A running session. -/
structure ResidentSession where
  /-- The workspace root the session builds. -/
  root : System.FilePath
  /-- The `lake` arguments it was started with. -/
  args : Array String
  /-- The `lake` executable it runs. -/
  lake : System.FilePath
  /-- The process; owned by the session (`stopResident` and the idle watchdog kill it). -/
  child : Ideil.Rt.IO.Child
  /-- The request being served: its run receives the session's lines until its `done` line. -/
  current : IO.Ref (Option Run)
  /-- The session printed `vbp resident: restart`. -/
  restarting : IO.Ref Bool
  /-- The process is still running. -/
  alive : IO.Ref Bool
  /-- When the session last served a request or a hint (`monoMs`): the idle timeout's clock. -/
  lastUse : IO.Ref Nat
  /-- This session's number (the idle watchdog stops only its own session). -/
  id : Nat
  /-- Its stdin was closed: closed once only (a second `close` of the number could hit the pipe
  of the next session, which reuses it). -/
  inClosed : IO.Ref Bool
  /-- The class it was started at (`buildQos`): the normal priority when a build the user started
  spawned it. -/
  qos : Ideil.Rt.IO.SpawnQos := .utility

/-- The session (at most one). -/
initialize residentSession : IO.Ref (Option ResidentSession) ← IO.mkRef none

/-- Sessions started so far (`ResidentSession.id`). -/
initialize residentCount : IO.Ref Nat ← IO.mkRef 0

/-- Tests: the idle timeout in ms (`some none`: none), over the environment's. -/
initialize residentIdleTest : IO.Ref (Option (Option Nat)) ← IO.mkRef none

/-- How long an idle session lives (ms): `IDEIL_BLUEPRINT_RESIDENT_IDLE=<minutes>` (default 20),
`off` keeps it until IDEiL quits or builds another workspace. A session holds the generator and
its chapters' environments (about 6.5 GB on Rokicki), so it ends when nothing asked it anything for
that long; the next build starts a new one. -/
def residentIdleMs : IO (Option Nat) := do
  if let some t ← residentIdleTest.get then return t
  match (← IO.getEnv "IDEIL_BLUEPRINT_RESIDENT_IDLE").map (·.trimAscii.toString) with
  | some "off" => return none
  | some v => return some ((v.toNat?.getD 20) * 60_000)
  | none => return some (20 * 60_000)

/-- A fresh run for one request (no process of its own: the session's child, for `cancel`). -/
private def requestRun (root : System.FilePath) (first : String)
    (child? : Option Ideil.Rt.IO.Child) : IO Run := do
  return { root, kind := .blueprint, lines := ← IO.mkRef #[first], exitCode := ← IO.mkRef none,
           startMs := ← Ideil.Rt.IO.monoMs, endMs := ← IO.mkRef 0, child?, url := ← IO.mkRef none,
           cancelled := ← IO.mkRef false }

/-- End `r` with `code` (and `line`, if any) unless it already ended. -/
private def finishRun (r : Run) (code : UInt32) (line? : Option String := none) : IO Unit := do
  if (← r.exitCode.get).isSome then return
  if let some l := line? then r.lines.modify (·.push l)
  let cancelled ← r.cancelled.get
  if cancelled then r.lines.modify (·.push "cancelled")
  r.endMs.set (← Ideil.Rt.IO.monoMs)
  r.exitCode.set (some (if cancelled then 130 else code))

/-- One line of the session's output: to the current run; a `done` line ends it. -/
private def residentLine (s : ResidentSession) (raw : String) : IO Unit := do
  let l := cleanLine raw.trimAsciiEnd.toString
  if isResidentRestart l then s.restarting.set true
  -- a `prepare` hint's reply is not a build's end
  if (parseResidentDone? l).any (·.mode == "prepare") then return
  let some r ← s.current.get | return
  r.lines.modify (·.push l)
  if let some d := parseResidentDone? l then
    s.current.set none
    s.lastUse.set (← Ideil.Rt.IO.monoMs)
    finishRun r d.exit

private partial def residentPump (s : ResidentSession) (rd : Ideil.Rt.IO.LineReader) :
    IO Unit := do
  let some l ← rd.next | return
  residentLine s l
  residentPump s rd

/-- Close session `s`'s stdin, once. -/
private def closeIn (s : ResidentSession) : IO Unit := do
  if ← s.inClosed.modifyGet fun c => (c, true) then return
  if let some stdin := s.child.stdin? then try stdin.close catch _ => pure ()

/-- Every 10 s (a quarter of `idle` when shorter) until session `s` ends: once it has been idle
(no request running, none sent) for `idle` ms, it is stopped (only if it is still the current
session). -/
private partial def residentWatch (s : ResidentSession) (idle : Nat) : IO Unit := do
  IO.sleep (min 10_000 (max 100 (idle / 4))).toUInt32
  if !(← s.alive.get) then return
  let now ← Ideil.Rt.IO.monoMs
  if (← s.current.get).isNone && now ≥ (← s.lastUse.get) + idle then
    let cur ← residentSession.get
    if cur.any (·.id == s.id) then
      residentSession.set none
      closeIn s
      try s.child.kill 15 catch _ => pure ()
    return
  residentWatch s idle

/-- Start a session whose first build is `r`'s, at `qos`, in a process group that ends with the
editor (`Ideil.Rt.IO.SpawnArgs.ownGroup`). -/
partial def spawnResident {e : Ideil.Rt.Permit.For} (permit : Ideil.Rt.Permit e)
    (root lake : System.FilePath) (args : Array String) (r : Run)
    (qos : Ideil.Rt.IO.SpawnQos := buildQos false) : IO (Option ResidentSession) := do
  let env ← replayRecordEnv
  let child ← try
      some <$> permit.spawn {
        cmd := lake.toString, args, cwd := some root, env
        stdin := .piped, stdout := .piped, stderr := .piped, qos, ownGroup := true }
    catch e =>
      finishRun r 127 s!"cannot run {lake}: {e}"
      pure none
  let some child := child | return none
  let current ← IO.mkRef (some { r with child? := some child })
  let restarting ← IO.mkRef false
  let alive ← IO.mkRef true
  let lastUse ← IO.mkRef (← Ideil.Rt.IO.monoMs)
  let id ← residentCount.modifyGet fun n => (n + 1, n + 1)
  let inClosed ← IO.mkRef false
  let s : ResidentSession :=
    { root, args, lake, child, current, restarting, alive, lastUse, id, inClosed, qos }
  residentSession.set (some s)
  -- the idle timeout: a watchdog that ends this session after `residentIdleMs` without a request
  if let some idle ← residentIdleMs then
    let _ ← IO.asTask (prio := .dedicated) (residentWatch s idle)
  let pumpOf (fd? : Option Ideil.Rt.IO.Fd) : IO Unit := do
    let some fd := fd? | return
    try residentPump s (← Ideil.Rt.IO.LineReader.new fd) finally fd.close
  let outT ← IO.asTask (prio := .dedicated) (pumpOf child.stdout?)
  let errT ← IO.asTask (prio := .dedicated) (pumpOf child.stderr?)
  let _ ← IO.asTask (prio := .dedicated) do
    let code ← try child.wait catch _ => pure 255
    let _ ← IO.wait outT
    let _ ← IO.wait errT
    s.alive.set false
    closeIn s
    let pending ← s.current.get
    s.current.set none
    if let some p := pending then
      if (← s.restarting.get) && !(← p.cancelled.get) then
        -- the workspace configuration changed: a new session builds this request
        p.lines.modify (·.push s!"$ lake {" ".intercalate args.toList}")
        discard <| spawnResident permit root lake args p qos
      else
        finishRun p (if code == 0 then 1 else code) "the resident blueprint build ended"
  return some s

/-- End the session (if any) and everything it started, as a build's cancel does
(`Ideil.Rt.IO.termTree`: the tree stopped, SIGTERM to each member, SIGKILL 300 ms later), in a task:
the caller never waits. A replaced session's children (a `lake build`, its `lean` processes) do not
run on. -/
def stopResident : IO Unit := do
  let some s ← residentSession.get | return
  residentSession.set none
  closeIn s
  let pid := s.child.pid.toNat
  discard <| IO.asTask (prio := .dedicated) (Ideil.Rt.IO.termTree pid)

/-- A request to the session of `root` started as `lake <args>` (a new one when there is none,
it ended, or it is another workspace's). A build the user started (`byHand`) needs a session at the
normal priority: one that an automatic build started at utility is replaced (a session cannot be
raised once spawned, `Ideil.Rt.Qos`); an automatic build uses whichever session is live. -/
def startResidentBuild {e : Ideil.Rt.Permit.For} (permit : Ideil.Rt.Permit e)
    (root lake : System.FilePath) (args : Array String) (full : Bool)
    (byHand : Bool := true) : IO (Run × String) := do
  let qos := buildQos byHand
  let live ← match ← residentSession.get with
    | some s => do
      if s.root == root && s.args == args && (← s.alive.get) && (← s.current.get).isNone &&
          (!byHand || s.qos == qos) then
        pure (some s)
      else
        stopResident
        pure none
    | none => pure none
  match live with
  | some s =>
    let r ← requestRun root s!"$ vbp resident ‹{residentRequest full}›" (some s.child)
    s.current.set (some r)
    s.lastUse.set (← Ideil.Rt.IO.monoMs)
    let sent ← match s.child.stdin? with
      | some stdin => try stdin.writeAll (residentRequest full ++ "\n").toUTF8; pure true
                      catch _ => pure false
      | none => pure false
    if sent then return (r, "resident")
    s.current.set none
    stopResident
    spawnRequest root lake args qos
  | none => spawnRequest root lake args qos
where
  /-- A new session at `qos` whose first build is this request. -/
  spawnRequest (root lake : System.FilePath) (args : Array String) (qos : Ideil.Rt.IO.SpawnQos) :
      IO (Run × String) := do
    let r ← requestRun root s!"$ lake {" ".intercalate args.toList}" none
    match ← spawnResident permit root lake args r qos with
    | some s => return ({ r with child? := some s.child }, "resident (new session)")
    | none => return (r, "resident (failed)")

/-- Ask the session of `root` (if one runs and is idle) to elaborate `path` now
(`prepare <path relative to root>`), so that the first rebuild of that chapter reuses its imports.
Whether the hint was sent. The session ignores a file that is not one of its chapters. -/
def prepareResident (root : System.FilePath) (path : String) : IO Bool := do
  let some s ← residentSession.get | return false
  if s.root != root || !(← s.alive.get) || (← s.current.get).isSome then return false
  let rootStr := root.toString ++ "/"
  let rel := if path.startsWith rootStr then (path.drop rootStr.length).toString else path
  let some stdin := s.child.stdin? | return false
  s.lastUse.set (← Ideil.Rt.IO.monoMs)
  try stdin.writeAll s!"prepare {rel}\n".toUTF8; return true catch _ => return false

/-- Start a blueprint build. With `resident` (the project's VersoBlueprint has
`--resident`), the build is a request to the workspace's resident session, started on first use;
otherwise (or when it cannot be used) `lake exe vbp build --verbose <flags>` runs once.
`full` asks the session for a Lake build first (Rebuild (force)); `byHand` is a build the user
started (`buildQos`). The mode is returned for the trace: `one-shot`, `resident (new session)` or
`resident`. -/
def startBlueprint {e : Ideil.Rt.Permit.For} (permit : Ideil.Rt.Permit e)
    (ws : Workspace) (flags : Array String) (resident full : Bool)
    (byHand : Bool := true) : IO (Run × String) := do
  if !resident || (← ws.toolchainProblem?).isSome then
    return (← startWith permit ws .blueprint (vbpArgs .blueprint ++ flags) byHand, "one-shot")
  startResidentBuild permit ws.root ((← binDir (some ws)) / "lake") (residentArgs flags) full
    byHand

end Ideil.Project
