import Ideil.Project.Workspace
import Ideil.Rt.IO

/-!
# `lake build` runner (WP-05), generalised to the blueprint (round 4 B1)

`start ws` spawns the workspace toolchain's `lake build` in the root (through
`Ideil.Rt.IO.spawn`, WP-09) and returns at once. Two background tasks append stdout and stderr lines to one
ref as they arrive; a third waits for the exit code. The UI thread reads
`Run.snapshot` from `Hooks.poll` (it only reads refs, so it never blocks).

`parseLocation` recognises both `error: Path/File.lean:6:8: msg` (Lake's log
prefix) and `Path/File.lean:6:8: error: msg` (plain `lean`).

Round 4 B1: `startWith ws kind sub` runs any `lake <sub>`; `BuildKind.blueprint` is `lake exe vbp
build --verbose`, `.blueprintServe` the same with `--serve` (the embedded preview server prints
`Preview URL: http://127.0.0.1:<port>/`, kept in `Run.url`). `Run.cancel` ends a run and its
descendants (SIGTERM, 300 ms later SIGKILL; exit code 130, a last line `cancelled`).
-/

namespace Ideil.Project

/-- A `file:line:col` diagnostic found in build output. -/
structure BuildError where
  /-- Path as printed (relative to the workspace root unless absolute). -/
  file : String
  /-- 1-based, as printed. -/
  line : Nat
  col : Nat
  isError : Bool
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
    return { file, line, col, isError := true, message := (rest.drop 6).trimAscii.toString, outLine }
  if rest.startsWith "warning:" then
    return { file, line, col, isError := false, message := (rest.drop 8).trimAscii.toString, outLine }
  none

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

/-! ## Round 4 B1: build kinds and the blueprint's output -/

/-- What a `Run` runs: `lake build`, `lake exe vbp build --verbose`, or the same with `--serve`. -/
inductive BuildKind | lake | blueprint | blueprintServe
  deriving Repr, BEq, Inhabited

/-- The `lake` subcommand of a kind. -/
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
    l.startsWith "Blueprint: building" || l.startsWith "Blueprint: writing" || l.startsWith "Blueprint: skipping"

/-- F-2 (QA7-203): `parseOutput` for a run of `kind`: a blueprint run's progress lines
(`isBlueprintProgress`) are never diagnostics, whatever they mention. -/
def parseOutputFor (kind : BuildKind) (lines : Array String) : Array BuildError :=
  if kind == .lake then parseOutput lines
  else (parseOutput lines).filter fun e => !isBlueprintProgress (lines.getD e.outLine "")

structure Snapshot where
  lines : Array String
  /-- Exit code once finished. -/
  exitCode? : Option UInt32
  elapsedMs : Nat
  /-- B1: the preview URL once the server printed it (`.blueprintServe`). -/
  url? : Option String := none
  deriving Inhabited

structure Run where
  root : System.FilePath
  /-- B1: what runs. -/
  kind : BuildKind := .lake
  lines : IO.Ref (Array String)
  exitCode : IO.Ref (Option UInt32)
  startMs : Nat
  endMs : IO.Ref Nat
  /-- B1: the `lake` child (`none` when the spawn failed or the run is synthetic). -/
  child? : Option Ideil.Rt.IO.Child := none
  /-- B1: `Preview URL` once printed. -/
  url : IO.Ref (Option String)
  /-- B1: `cancel` was called (the waiter reports exit 130 and `cancelled`). -/
  cancelled : IO.Ref Bool

namespace Run

def snapshot (r : Run) : IO Snapshot := do
  let code ← r.exitCode.get
  let now ← Ideil.Rt.IO.monoMs
  let stop ← if code.isSome then r.endMs.get else pure now
  return { lines := ← r.lines.get, exitCode? := code, elapsedMs := stop - r.startMs, url? := ← r.url.get }

def running (r : Run) : IO Bool := return (← r.exitCode.get).isNone

/-- A finished synthetic run that only shows `lines` (no process). -/
def message (root : System.FilePath) (lines : Array String) (kind : BuildKind := .lake) (code : UInt32 := 1) :
    IO Run := do
  let now ← Ideil.Rt.IO.monoMs
  return { root, kind, lines := ← IO.mkRef lines, exitCode := ← IO.mkRef (some code), startMs := now,
           endMs := ← IO.mkRef now, url := ← IO.mkRef none, cancelled := ← IO.mkRef false }

/-- SIGSTOP / SIGCONT numbers (macOS 17 / 19, Linux 19 / 18). -/
private def sigStop : UInt32 := if System.Platform.isOSX then 17 else 19
private def sigCont : UInt32 := if System.Platform.isOSX then 19 else 18

/-- B1: end the run: the child is stopped first (SIGSTOP, so it cannot fork while its tree is
listed), its descendants (`lake` → `vbp` → the preview server, `Rt.IO.descendants`) and the child
get SIGTERM (then SIGCONT, so the child handles it) and SIGKILL 300 ms later if still alive (in a
task; the UI thread never waits). The waiter task then reports exit 130 and appends `cancelled`. -/
def cancel (r : Run) : IO Unit := do
  let some c := r.child? | return
  if (← r.exitCode.get).isSome then return
  r.cancelled.set true
  try c.kill sigStop catch _ => pure ()
  let kids ← try Ideil.Rt.IO.descendants c.pid.toNat catch _ => pure #[]
  if (← IO.getEnv "IDEIL_BUILD_TRACE").isSome then  -- QA: what the cancel found (stderr)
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

/-- B1: start `<binDir>/lake <sub>` in the workspace root as a run of `kind`. -/
def startWith (ws : Workspace) (kind : BuildKind) (sub : Array String) : IO Run := do
  let lake := (← binDir (some ws)) / "lake"
  let lines ← IO.mkRef #[s!"$ lake {" ".intercalate sub.toList}".trimAscii.toString]
  let exitCode ← IO.mkRef none
  let endMs ← IO.mkRef 0
  let url ← IO.mkRef none
  let cancelled ← IO.mkRef false
  let startMs ← Ideil.Rt.IO.monoMs
  let child? ← try
      some <$> Ideil.Rt.IO.spawn {
        cmd := lake.toString, args := sub, cwd := some ws.root
        stdin := .null, stdout := .piped, stderr := .piped }
    catch e =>
      lines.modify (·.push s!"cannot run {lake}: {e}")
      endMs.set (← Ideil.Rt.IO.monoMs)
      exitCode.set (some 127)
      pure none
  let r : Run := { root := ws.root, kind, lines, exitCode, startMs, endMs, child?, url, cancelled }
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

/-- Start `lake build` (extra `args` appended) in the workspace root. -/
def start (ws : Workspace) (args : Array String := #[]) : IO Run :=
  startWith ws .lake (vbpArgs .lake ++ args)

end Ideil.Project
