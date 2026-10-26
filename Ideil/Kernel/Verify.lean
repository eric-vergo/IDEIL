import Lean
import LeanExport.Basic
import Ideil.Engine.Types
import Ideil.Rt.IO

/-!
# On-save verified re-check (WP-07 A)

Exports the constants the file itself defines (the exporter closes the set
under dependencies; never the whole import closure, see
`docs/decisions/phase0-checker-pipeline.md`) as NDJSON with
`LeanExport.dumpEnv`, writes it to a temp file, and runs an external checker:

* `con-leche --verified --jobs=2 FILE` (default): exit 0 accept, 1 reject,
  2 decline (e.g. `sorryAx`), 3 error.
* `leanchecker --from-export FILE`: the official C++ kernel on the same file.

`check` never throws; every outcome is a `Verdict`.
-/

namespace Ideil.Kernel.Verify

open Lean

inductive Checker where
  | conLeche
  | leanchecker
  | off
deriving BEq, Inhabited, Repr

namespace Checker

def name : Checker → String
  | .conLeche => "con-leche"
  | .leanchecker => "leanchecker"
  | .off => "off"

def parse? : String → Option Checker
  | "con-leche" => some .conLeche
  | "leanchecker" => some .leanchecker
  | "off" => some .off
  | _ => none

end Checker

inductive Outcome where
  | accepted
  | rejected
  | declined
  | error
  | timeout
  | unavailable
deriving BEq, Inhabited, Repr

structure Verdict where
  outcome : Outcome
  /-- Checker exit code; `none` for a timeout or when no checker ran. -/
  code : Option UInt32 := none
  /-- Declarations the checker reports as accepted. -/
  accepted : Nat := 0
  /-- Short reason for a decline/reject/error. -/
  reason : String := ""
  /-- Export plus checker wall time. -/
  ms : Nat := 0
  exportBytes : Nat := 0
  /-- Of `ms`, the time spent exporting. -/
  exportMs : Nat := 0
  checker : Checker := .conLeche
  /-- E1b: the declaration a reject/decline names (`[at theorem bad, …]`), if any. -/
  failingDecl? : Option Name := none
deriving Inhabited, Repr

/-- The constants added after the imports: the file's own declarations
(including auxiliary ones such as `match_1` and equation lemmas). -/
def localConstants (env : Environment) : Array Name :=
  env.constants.foldStage2 (fun acc n _ => acc.push n) #[]

/-- `LeanExport.dumpEnv env (some names)`, but with small initial hash maps:
`dumpEnv`'s default state preallocates room for ten million expressions (sized
for whole-library exports), which alone costs about 0.4 s per call. -/
def dumpConstants (env : Environment) (names : Array Name) : IO Unit := do
  let st : LeanExport.State := {
    visitedNames := (Std.HashMap.emptyWithCapacity 4096).insert .anonymous 0
    visitedLevels := (Std.HashMap.emptyWithCapacity 256).insert .zero 0
    visitedExprs := Std.HashMap.emptyWithCapacity 16384
    noMDataExprs := Std.HashMap.emptyWithCapacity 1024 }
  let act : LeanExport.M Unit := do
    LeanExport.initState env
    LeanExport.dumpMetadata
    for c in names do
      modify fun st => { st with noMDataExprs := {} }
      LeanExport.dumpConstant c
  let _ ← StateT.run (ReaderT.run act { env }) st

/-- NDJSON for `names` and their dependency closure. The exporter prints with
`IO.println`; the output is captured on this thread only. -/
def exportNdjson (env : Environment) (names : Array Name) : IO String := do
  let (out, _) ← IO.FS.withIsolatedStreams (isolateStderr := false) (dumpConstants env names)
  return out

/-- Path of a bundled checker: `$IDEIL_TOOLCHAIN/bin`, else the sysroot's `bin`. -/
def checkerPath (exe : String) : IO System.FilePath := do
  if let some tc ← IO.getEnv "IDEIL_TOOLCHAIN" then
    return (tc : System.FilePath) / "bin" / exe
  return (← Lean.findSysroot) / "bin" / exe

private def firstNonEmptyLine (s : String) : String :=
  ((s.splitOn "\n").map String.trimAscii |>.find? (!·.isEmpty) |>.map toString).getD ""

private def clip (s : String) (n : Nat := 120) : String :=
  if s.length ≤ n then s else (s.take n).toString ++ "…"

/-- `con-leche: accepted 26 declarations` ↦ `26`. -/
def parseAccepted? (out : String) : Option Nat := do
  let line ← (out.splitOn "\n").find? (·.contains "accepted")
  let words := (line.splitOn " ").filter (!·.isEmpty)
  let i ← words.findIdx? (· == "accepted")
  words[i + 1]? >>= String.toNat?

/-- The decline/reject reason: the first line that is not a progress line,
with a `con-leche:` prefix dropped. -/
def parseReason (out : String) : String :=
  let lines := (out.splitOn "\n").map (fun l => (l.trimAscii).toString) |>.filter (!·.isEmpty)
  let interesting := lines.filter fun l =>
    !l.startsWith "progress" && !(l.contains "accepted" && !l.contains "not")
  let l := (interesting.head?.orElse fun _ => lines.head?).getD ""
  let l := if l.startsWith "con-leche: " then (l.drop "con-leche: ".length).toString else l
  -- drop con-leche's location/mode/timing tail: ` [at theorem bad, …] (--verified) t=0.1s`
  let l := match l.splitOn " [at " with
    | head :: _ :: _ => head
    | _ => l
  let l := match l.splitOn " (--verified)" with
    | head :: _ :: _ => head
    | _ => l
  -- the badge already says declined/rejected
  let l := ["declined: ", "invalid: ", "rejected: "].foldl (init := l) fun l p =>
    if l.startsWith p then (l.drop p.length).toString else l
  clip l

/-- E1b: the declaration con-leche names in its location tag:
`… [at theorem bad, fold position 302] …` ↦ `bad` (`Foo.bar` for a dotted name). -/
def parseFailingDecl? (out : String) : Option Name := do
  let rest ← match out.splitOn "[at " with
    | _ :: r :: _ => some r
    | _ => none
  let tag := ((rest.splitOn ",").head?.getD "").splitOn "]" |>.head?.getD ""
  let words := (tag.splitOn " ").filter (!·.isEmpty)
  let w ← match words with
    | [_kind, name] => some name
    | _ => none
  let n := w.toName
  if n.isAnonymous then none else some n

/-- Runs `cmd args` with a timeout; `none` on timeout (the child is killed). -/
def runWithTimeout (cmd : String) (args : Array String) (timeoutMs : Nat) :
    IO (Option (UInt32 × String)) := do
  let some o ← Ideil.Rt.IO.run { cmd, args } (timeoutMs? := some timeoutMs) | return none
  return some (o.exitCode, o.stdout ++ o.stderr)

/-- Runs `checker` on an NDJSON file. -/
def runChecker (checker : Checker) (file : System.FilePath) (timeoutMs : Nat := 30000) :
    IO Verdict := do
  let (exe, args) := match checker with
    | .leanchecker => ("leanchecker", #["--from-export", file.toString])
    | _ => ("con-leche", #["--verified", "--jobs=2", file.toString])
  let path ← checkerPath exe
  unless ← Ideil.Rt.IO.fileExists path do
    return { outcome := .unavailable, reason := s!"{exe} not found", checker }
  let some (code, out) ← runWithTimeout path.toString args timeoutMs
    | return { outcome := .timeout, checker }
  let outcome := match code with
    | 0 => .accepted
    | 1 => .rejected
    | 2 => if checker == .leanchecker then .rejected else .declined
    | _ => .error
  -- leanchecker exits 1 on any kernel error; con-leche distinguishes them
  let outcome := if checker == .leanchecker && code != 0 then .rejected else outcome
  let accepted := (parseAccepted? out).getD 0
  let reason := if code == 0 then "" else parseReason out
  let failingDecl? := if code == 0 then none else parseFailingDecl? out
  return { outcome, code, accepted, reason, checker, failingDecl? }

/-- Export the file's constants from `env` and check them. -/
def check (checker : Checker) (env : Environment) (timeoutMs : Nat := 30000) :
    IO Verdict := do
  if checker == .off then return { outcome := .unavailable, checker }
  let t0 ← Ideil.Rt.IO.monoMs
  try
    let names := localConstants env
    let nd ← exportNdjson env names
    let dir ← Ideil.Rt.IO.createTempDir
    let file := dir / "check.ndjson"
    Ideil.Rt.IO.writeFile file nd
    let t1 ← Ideil.Rt.IO.monoMs
    let v ← runChecker checker file timeoutMs
    try Ideil.Rt.IO.removeAll dir catch _ => pure ()
    let v := if checker == .leanchecker && v.outcome == .accepted && v.accepted == 0 then
      { v with accepted := names.size } else v
    return { v with ms := (← Ideil.Rt.IO.monoMs) - t0, exportBytes := nd.utf8ByteSize,
                    exportMs := t1 - t0 }
  catch e =>
    return { outcome := .error, reason := clip (toString e), checker,
             ms := (← Ideil.Rt.IO.monoMs) - t0 }

/-- The status-bar badge. -/
def Verdict.label (v : Verdict) : String :=
  match v.outcome with
  | .accepted => s!"check: {v.checker.name} ✓ {v.accepted} ({v.ms} ms)"
  | .declined => s!"check: declined: {v.reason}"
  | .rejected => s!"check: rejected: {v.reason}"
  | .error => "check: error"
  | .timeout => "check: timeout"
  | .unavailable => if v.checker == .off then "check: off" else s!"check: n/a ({v.reason})"

/-- The CLI verdict line (`ideil-engine --check`). -/
def Verdict.line (v : Verdict) : String :=
  let base := match v.outcome with
    | .accepted => s!"{v.checker.name}: accepted {v.accepted} declarations"
    | .declined => s!"{v.checker.name}: declined: {v.reason}"
    | .rejected => s!"{v.checker.name}: rejected: {v.reason}"
    | .error => s!"{v.checker.name}: error: {v.reason}"
    | .timeout => s!"{v.checker.name}: timeout"
    | .unavailable => s!"{v.checker.name}: unavailable: {v.reason}"
  s!"{base} ({v.ms} ms, export {v.exportBytes} bytes in {v.exportMs} ms)"

/-- Exit code for the CLI: the checker's own code, 3 for errors, 4 for a timeout. -/
def Verdict.exitCode (v : Verdict) : UInt32 :=
  match v.outcome, v.code with
  | .timeout, _ => 4
  | .unavailable, _ => 3
  | _, some c => c
  | _, none => 3

end Ideil.Kernel.Verify
