import Ideil.Project.Workspace
import Ideil.Rt.IO

/-!
# `lake build` runner (WP-05)

`start ws` spawns the workspace toolchain's `lake build` in the root (through
`Ideil.Rt.IO.spawn`, WP-09) and returns at once. Two background tasks append stdout and stderr lines to one
ref as they arrive; a third waits for the exit code. The UI thread reads
`Run.snapshot` from `Hooks.poll` (it only reads refs, so it never blocks).

`parseLocation` recognises both `error: Path/File.lean:6:8: msg` (Lake's log
prefix) and `Path/File.lean:6:8: error: msg` (plain `lean`).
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

structure Snapshot where
  lines : Array String
  /-- Exit code once finished. -/
  exitCode? : Option UInt32
  elapsedMs : Nat
  deriving Inhabited

structure Run where
  root : System.FilePath
  lines : IO.Ref (Array String)
  exitCode : IO.Ref (Option UInt32)
  startMs : Nat
  endMs : IO.Ref Nat

namespace Run

def snapshot (r : Run) : IO Snapshot := do
  let code ← r.exitCode.get
  let now ← Ideil.Rt.IO.monoMs
  let stop ← if code.isSome then r.endMs.get else pure now
  return { lines := ← r.lines.get, exitCode? := code, elapsedMs := stop - r.startMs }

def running (r : Run) : IO Bool := return (← r.exitCode.get).isNone

end Run

private partial def pump (r : Ideil.Rt.IO.LineReader) (lines : IO.Ref (Array String)) :
    IO Unit := do
  let some l ← r.next | return
  lines.modify (·.push (cleanLine (l.trimAsciiEnd.toString)))
  pump r lines

/-- Pump a pipe into `lines` until EOF, then close it. -/
private def pumpFd (fd? : Option Ideil.Rt.IO.Fd) (lines : IO.Ref (Array String)) : IO Unit := do
  let some fd := fd? | return
  try pump (← Ideil.Rt.IO.LineReader.new fd) lines finally fd.close

/-- Start `lake build` (extra `args` appended) in the workspace root. -/
def start (ws : Workspace) (args : Array String := #[]) : IO Run := do
  let lake := (← binDir (some ws)) / "lake"
  let lines ← IO.mkRef #[s!"$ lake build {" ".intercalate args.toList}".trimAscii.toString]
  let exitCode ← IO.mkRef none
  let endMs ← IO.mkRef 0
  let startMs ← Ideil.Rt.IO.monoMs
  let r : Run := { root := ws.root, lines, exitCode, startMs, endMs }
  let child? ← try
      some <$> Ideil.Rt.IO.spawn {
        cmd := lake.toString, args := #["build", "--no-ansi"] ++ args, cwd := some ws.root
        stdin := .null, stdout := .piped, stderr := .piped }
    catch e =>
      lines.modify (·.push s!"cannot run {lake}: {e}")
      endMs.set (← Ideil.Rt.IO.monoMs)
      exitCode.set (some 127)
      pure none
  if let some child := child? then
    let outT ← IO.asTask (prio := .dedicated) (pumpFd child.stdout? lines)
    let errT ← IO.asTask (prio := .dedicated) (pumpFd child.stderr? lines)
    let _ ← IO.asTask (prio := .dedicated) do
      let code ← try child.wait catch _ => pure 255
      -- drain the pipes before reporting the end
      let _ ← IO.wait outT
      let _ ← IO.wait errT
      endMs.set (← Ideil.Rt.IO.monoMs)
      exitCode.set (some code)
  return r

end Ideil.Project
