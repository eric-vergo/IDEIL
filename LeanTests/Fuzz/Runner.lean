/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Serve
import Ideil.Core.Url
import LeanTests.Fuzz.Harness
import LeanTests.Fuzz.Project

/-!
# Fuzz runner

Runs targets (`runTarget`: a fixed number of generated inputs from a seed), replays the stored
regression cases (`replay`), and checks the harness itself (`selftest`) on planted bugs.

**Regression cases.** `tests/fixtures/fuzz/<target>/<hash>.bin` holds an input that once failed
and must pass now; every run replays them first. A case named `open-<hash>.bin` is a defect that
is known and not fixed yet (its row in `docs/qa/BUGS.md` names it): it is replayed and reported,
and its failing does not fail the run; when it passes, the run says so, and the case is renamed
to a plain regression case. A folder that names no target fails the run (a renamed target).

**Found inputs.** A failing input is shrunk and written to `<found>/<target>/<hash>.bin`, where
`<found>` is `tests/fixtures/fuzz` unless `--found` names another folder (the `qa.sh` stage writes
into its log folder, so a stage never changes the tree).

**The self-test** plants bugs in copies of two real parsers (the static server's range header,
the percent-encoding round trip) and one panic, and checks that the runner finds each, shrinks
it to the smallest failing input, catches the panic, and replays a written case. It also plants a
writer bug in the recovery copy's and the session's round trips and checks that the targets'
own generators (`Project.copyGen`, `Project.sessionGen`) find it at the fixed seed.
-/

namespace LeanTests.Fuzz

/-- How a run is made. -/
structure RunCfg where
  /-- The seed; each target's stream is this seed mixed with the target's name. -/
  seed : Nat := 7
  /-- Inputs per target (scaled by its weight). -/
  count : Nat := 2000
  /-- The length scale of the generated inputs. -/
  scale : Nat := 1
  /-- Where shrunk failing inputs are written. -/
  found : System.FilePath := "tests/fixtures/fuzz"
  /-- Whether to write found inputs at all. -/
  write : Bool := true
  /-- Print nothing (the self-test's runs on planted bugs). -/
  quiet : Bool := false

/-- The generator state of target `name` in a run with `seed`. -/
def startState (cfg : RunCfg) (name : String) : GenState :=
  { rng := Rng.ofSeed (cfg.seed * 1000003 + (hashBytes name.toUTF8).toNat), scale := cfg.scale }

/-- What one target's run found: how many inputs it checked, the time, and the shrunk failing
input with its message when there was one. -/
structure Outcome where
  /-- Inputs checked. -/
  inputs : Nat
  /-- Milliseconds. -/
  ms : Nat
  /-- The first failure, shrunk: the input, the input before shrinking, the message. -/
  failure : Option (ByteArray × ByteArray × String) := none
  /-- Inputs that reached the oracle (`Target.reaches`; 0 when the target does not count). -/
  reached : Nat := 0
  /-- Too few inputs reached the oracle (`Target.minReachPct`): why. -/
  reachFail : Option String := none

/-- Write `b` as a case of `t` under `dir`; the path. -/
def writeCase (dir : System.FilePath) (t : String) (b : ByteArray) : IO System.FilePath := do
  let d := dir / t
  IO.FS.createDirAll d
  let p := d / s!"{hex16 (hashBytes b)}.bin"
  IO.FS.writeBinFile p b
  return p

/-- Run `t` on `cfg.count` (times its weight) inputs; stop at the first failure, shrink it, and
write it (when `cfg.write`). Counts the inputs that reach the oracle (`Target.reaches`) and fails a
run where they are fewer than `Target.minReachPct` percent. Prints one line, and the failure. -/
def runTarget (cfg : RunCfg) (t : Target) : IO Outcome := do
  let n := cfg.count * t.weight / 4
  let mut st := startState cfg t.name
  let t0 ← IO.monoMsNow
  let mut done := 0
  let mut failure := none
  let mut known : List String := []
  let mut reached := 0
  for _ in [0:n] do
    let (b, st') := t.gen.run st
    st := st'
    done := done + 1
    if let some r := t.reaches then
      if r b then reached := reached + 1
    if let some msg ← runCheck t b then
      if let some bug := t.knownOpen b then
        if !known.contains bug then known := known ++ [bug]
        continue
      let small ← shrink (fun c => return (← runCheck t c).isSome && (t.knownOpen c).isNone) b
      let msg := (← runCheck t small).getD msg
      failure := some (small, b, msg)
      break
  let ms := (← IO.monoMsNow) - t0
  let say (s : String) : IO Unit := unless cfg.quiet do IO.println s
  let open_ := if known.isEmpty then "" else s!" (known open: {", ".intercalate known})"
  -- how many inputs the oracle really checked, for the targets that count it
  let pct := reached * 100 / max done 1
  let reach := if t.reaches.isNone then "" else s!", oracle reached on {reached} ({pct} %)"
  let reachFail := if t.reaches.isSome && failure.isNone && pct < t.minReachPct then
    some s!"the oracle was reached on {pct} % of the inputs, below {t.minReachPct} %" else none
  match failure with
  | none =>
    match reachFail with
    | none => say s!"{t.name}: {done} inputs, {ms} ms, ok{reach}{open_}"
    | some why =>
      say s!"{t.name}: {done} inputs, {ms} ms, FAILED{reach}"
      say s!"FAIL: {t.name}: {why}"
  | some (small, orig, msg) =>
    say s!"{t.name}: {done} inputs, {ms} ms, FAILED{reach}"
    say s!"FAIL: {t.name}: {msg}"
    say s!"  input ({small.size} bytes, shrunk from {orig.size}): {showInput small}"
    if cfg.write then
      let p ← writeCase cfg.found t.name small
      say s!"  written to {p}"
  (← IO.getStdout).flush
  return { inputs := done, ms, failure, reached, reachFail }

/-- What replaying the stored cases found. -/
structure ReplayResult where
  /-- Regression cases replayed. -/
  cases : Nat := 0
  /-- Regression cases that failed, and folders that name no target. -/
  failed : Nat := 0
  /-- Known open defects replayed. -/
  open_ : Nat := 0

/-- Replay every case under `dir` against `targets` (only the selected ones when `only` is not
empty). Prints a line per failing case and per open case. -/
def replay (dir : System.FilePath) (targets : List Target) (only : List String := [])
    (quiet := false) : IO ReplayResult := do
  let say (s : String) : IO Unit := unless quiet do IO.println s
  let mut r : ReplayResult := {}
  if !(← dir.pathExists) then return r
  let entries := (← dir.readDir).qsort (·.fileName < ·.fileName)
  for e in entries do
    if !(← e.path.isDir) then continue
    let some t := targets.find? (·.name == e.fileName) | do
      say s!"FAIL: replay: {e.path} names no fuzz target"
      r := { r with failed := r.failed + 1 }
    if !only.isEmpty && !only.contains t.name then continue
    let files := (← e.path.readDir).qsort (·.fileName < ·.fileName)
    for f in files do
      if !f.fileName.endsWith ".bin" then continue
      let b ← IO.FS.readBinFile f.path
      let res ← runCheck t b
      if f.fileName.startsWith "open-" then
        r := { r with open_ := r.open_ + 1 }
        match res with
        | some msg => say s!"open: {t.name}/{f.fileName}: still fails: {msg}"
        | none => say s!"open: {t.name}/{f.fileName}: passes now; rename it without `open-`"
      else
        r := { r with cases := r.cases + 1 }
        if let some msg := res then
          say s!"FAIL: replay {t.name}/{f.fileName}: {msg}"
          say s!"  input: {showInput b}"
          r := { r with failed := r.failed + 1 }
  return r

/-! ## Planted bugs -/

/-- The static server's range parsing with a planted bug: an open-ended or too long range ends at
`size` instead of `size - 1` (one byte past the file). -/
private def plantedRange (h : String) (size : Nat) : Option (Option (Nat × Nat)) :=
  match Ideil.Project.Serve.parseRange h size with
  | some (some (a, b)) => some (some (a, if b + 1 == size then size else b))
  | r => r

/-- The range oracle of the `serve-range` target against the planted parser. -/
private def plantedRangeTarget : Target := .pure "planted-range" "a planted off-by-one"
  (Gen.withParams 1 (Gen.tokens (chars "0123456789- ,") 12)) fun b => Reader.run b do
    let size ← Reader.below 64
    let h := "bytes=" ++ text (← Reader.rest)
    return match plantedRange h size with
      | some (some (a, c)) => expect (a ≤ c && c < size) fun _ => s!"span {a}-{c} of {size}"
      | _ => none

/-- Percent-encoding that forgets to encode `%`. -/
private def plantedEncode (s : String) : String :=
  String.join (s.toList.map fun c =>
    if c == '%' then "%" else Ideil.Project.Serve.encodeSegment (String.singleton c))

/-- The round trip against the planted encoder. -/
private def plantedUrlTarget : Target := .pure "planted-url" "a planted encoding bug"
  (Gen.tokens (chars "a/%. -~é€?#\\" ++ #["😀", "\x00"]) 20) fun b =>
    let s := text b
    expect (Ideil.Core.Url.percentDecode (plantedEncode s) == some s) fun _ => "round trip"

/-- A planted out-of-range index on inputs holding `#`. -/
private def plantedPanicTarget : Target := .pure "planted-panic" "a planted panic"
  (Gen.tokens (chars "ab#") 10) fun b =>
    let xs : Array Nat := #[1, 2, 3]
    let i := if b.toList.contains 35 then b.size + 3 else 0
    expect (xs[i]! < 10) fun _ => "unreachable"

/-- The recovery copy round trip (the `recovery-copy` target's generator and oracle) against a
writer with a planted bug: the root gets an extra `x`. -/
private def plantedCopyTarget : Target := .pure "planted-copy" "a planted copy writer bug"
  Project.copyGen (Project.copyOracle fun c => { c with root := c.root ++ "x" }.encode)

/-- The session round trip (the `settings-session` target's generator and oracle) against a writer
with a planted bug: the root gets an extra `x`. -/
private def plantedSessionTarget : Target := .pure "planted-session" "a planted session writer bug"
  Project.sessionGen (Project.sessionOracle fun s => { s with root := s.root ++ "x" }.toText)

/-- Whether every input of `b` with one byte fewer passes `t`: the shrunk input is 1-minimal. -/
private def minimal (t : Target) (b : ByteArray) : IO Bool := do
  for i in [0:b.size] do
    if (← runCheck t (b.extract 0 i ++ b.extract (i + 1) b.size)).isSome then return false
  return true

/-- The self-test: each planted bug found at the fixed seed and shrunk to a 1-minimal input (the
encoding bug to the single byte `%`), the planted panic caught, the planted writer bugs of the
copy and session round trips found, a written case replayed. The
number of failed checks (each printed as `FAIL: selftest …`). -/
def selftest (scratch : System.FilePath) : IO Nat := do
  let cfg : RunCfg := { found := scratch, count := 2000, quiet := true }
  let mut failed := 0
  let check (name : String) (ok : Bool) (detail : String) : IO Nat := do
    if ok then IO.println s!"selftest {name}: ok"; return 0
    IO.println s!"FAIL: selftest {name}: {detail}"; return 1
  let r ← runTarget cfg plantedRangeTarget
  match r.failure with
  | none => failed := failed + (← check "range found" false "the planted off-by-one was missed")
  | some (b, orig, _) =>
    failed := failed + (← check "range found" true "")
    failed := failed + (← check "range shrunk" (b.size ≤ orig.size) s!"{b.size}")
    failed := failed + (← check "range minimal" (← minimal plantedRangeTarget b) (showInput b))
  let u ← runTarget cfg plantedUrlTarget
  match u.failure with
  | none => failed := failed + (← check "url found" false "the planted encoding bug was missed")
  | some (b, _, _) =>
    failed := failed + (← check "url shrunk to %" (b == "%".toUTF8) (showInput b))
  let p ← runTarget cfg plantedPanicTarget
  match p.failure with
  | none => failed := failed + (← check "panic caught" false "the planted panic was missed")
  | some (b, _, msg) =>
    failed := failed + (← check "panic caught" ((msg.splitOn "index out of bounds").length > 1) msg)
    failed := failed + (← check "panic shrunk to #" (b == "#".toUTF8) (showInput b))
  -- the round trips whose generators once never reached their oracle find a planted writer bug
  for (name, t) in [("copy", plantedCopyTarget), ("session", plantedSessionTarget)] do
    let o ← runTarget { cfg with write := false } t
    failed := failed + (← check s!"{name} round trip found" o.failure.isSome
      s!"the planted {name} writer bug was missed in {o.inputs} inputs")
  let rr ← replay scratch [plantedRangeTarget, plantedUrlTarget, plantedPanicTarget] (quiet := true)
  failed := failed + (← check "cases replayed" (rr.cases == 3 && rr.failed == 3)
    s!"{rr.cases} cases, {rr.failed} failed")
  return failed

end LeanTests.Fuzz
