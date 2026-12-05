/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Config
import Ideil.Project.Tree
import Ideil.Project.ThemeFile
import Ideil.Project.Session
import Ideil.Project.ScratchFile
import Ideil.Project.BlueprintCache
import Ideil.Project.AutoBlueprintCache
import Ideil.Project.Library
import Ideil.Project.Recovery
import Ideil.Project.Trust
import LeanTests.Support.Units

/-!
# Shared checking helpers

What every test module and test main shares for checking.

* `Check`: the callback a test module's `run` receives (`name`, `ok`, `detail`).
* `Result` and `count`: the pass/fail counter of the test mains (`ideil-test`, `ideil-gui-test`,
  `ideil-engine-test`); each main keeps its own failure line format.
* `IDEIL_TEST_NAMES` (any value): every passing check also prints `PASS: <name>` on stdout, so two
  trees can be compared check by check (`… | grep '^PASS: ' | sort | diff`). Unset (the default),
  only the counts and failures are printed.
* `disableHomeFiles`: the test mains never read or write the user's files under `~/.config/ideil/`.
* `trustFixtureRoots`: the test mains' workspace trust, a scratch trust file naming the fixture
  roots (`/tmp`, `$TMPDIR`, the working directory), as `scripts/home-isolate.sh` names them for
  the suites it starts; a test of trust itself sets its own mode (`Ideil.Project.Trust.override`).
-/

namespace LeanTests.Support

/-- A test module's check callback: the check's name, whether it held, a detail shown on failure. -/
abbrev Check := String → Bool → String → IO Unit

/-- The pass / fail counters of a test main. -/
structure Result where
  /-- The number of checks that passed. -/
  passed : Nat := 0
  /-- The number of checks that failed. -/
  failed : Nat := 0

/-- `PASS: <name>` on stdout when `IDEIL_TEST_NAMES` is set. -/
def notePass (name : String) : IO Unit := do
  if (← IO.getEnv "IDEIL_TEST_NAMES").isSome then IO.println s!"PASS: {name}"

/-- Count one check in `r`; a failure prints `failLine ()` on stderr. While a timing unit runs in
the timing stage the check is held back instead (`LeanTests.Support.holding`), and counted or
reported not comparable when the unit ends. -/
def count (r : IO.Ref Result) (name : String) (ok : Bool) (failLine : Unit → String) : IO Unit := do
  checksSeen.modify (· + 1)
  let work : IO Unit := do
    if ok then
      notePass name
      r.modify fun x => { x with passed := x.passed + 1 }
    else
      r.modify fun x => { x with failed := x.failed + 1 }
      IO.eprintln (failLine ())
  match ← holding.get with
  | some hs => holding.set (some (hs.push { name, ok, replay := work }))
  | none => work

/-- The same on a `(passed, failed)` pair (the unit test's theme and highlighting blocks). -/
def countPair (r : IO.Ref (Nat × Nat)) (name : String) (ok : Bool) (failLine : Unit → String) : IO
  Unit := do
  checksSeen.modify (· + 1)
  if ok then
    notePass name
    r.modify fun (p, f) => (p + 1, f)
  else
    r.modify fun (p, f) => (p, f + 1)
    IO.eprintln (failLine ())

/-- The words before the name of a failed bound (`boundCheck`): its `FAIL` line reads
`FAIL: time bound exceeded: <name>`, as a failed `load_bound` of the terminal suite reads
(`tests/pty/harness_py.py`). The retry rule (`scripts/timing-bound.txt`) lets a failed timing stage
pass on its retry only when each of its failed checks starts with them. -/
def timeBoundWords : String := "time bound exceeded: "

/-- A time, CPU or memory bound of a timing unit: the check `name` holds when `measured ≤ limit`
(`measured < limit` with `strict`). This is the one way a test asserts such a bound; a state of
the same run (a count, a cursor, a text) is a check of its own, through `check`. A failed bound is
named `timeBoundWords ++ name`, a bound that holds `name`; the detail gives both values, then
`detail`. -/
def boundCheck {α : Type} [LE α] [LT α] [DecidableRel (α := α) (· ≤ ·)]
    [DecidableRel (α := α) (· < ·)] [ToString α] (check : Check) (name : String)
    (measured limit : α) (detail : String := "") (strict : Bool := false) : IO Unit :=
  let ok := if strict then decide (measured < limit) else decide (measured ≤ limit)
  let rel := if strict then "<" else "≤"
  let more := if detail.isEmpty then "" else s!"; {detail}"
  check (if ok then name else timeBoundWords ++ name) ok
    s!"measured {measured}, bound {rel} {limit}{more}"

/-- One try of a timed measurement: the bounds it measured (a name, the measured value, the limit:
the bound holds when the value is at most the limit) and the states of the same run (a name,
whether it holds), with a detail for the report. -/
structure Measured where
  /-- The bounds: name, measured value, limit. -/
  bounds : Array (String × Nat × Nat) := #[]
  /-- The states: name, whether it holds. -/
  states : Array (String × Bool) := #[]
  /-- The numbers, for the report. -/
  detail : String := ""

/-- Whether every bound of `m` holds. -/
def Measured.boundsHold (m : Measured) : Bool := m.bounds.all fun (_, v, l) => v ≤ l

/-- Reports `m` through `check`: each bound through `boundCheck`, each state as an ordinary check,
each with the detail. -/
def Measured.report (check : Check) (m : Measured) : IO Unit := do
  for (n, v, l) in m.bounds do boundCheck check n v l m.detail
  for (n, ok) in m.states do check n ok m.detail

/-- `measure` once, and once more when a bound of the first try failed (a busy moment of the
machine): the second try, its detail naming the first's. A state holds only when it held in both
tries, so a second try never hides a state that failed. -/
def measureTwice (measure : IO Measured) : IO Measured := do
  let m ← measure
  if m.boundsHold then return m
  let m2 ← measure
  let states := m2.states.mapIdx fun i (n, ok) => (n, ok && (m.states[i]?.map (·.2)).getD true)
  return { m2 with states, detail := s!"{m2.detail} (first try: {m.detail})" }

/-- `FAIL: <name>` and, when there is one, the detail on the next line, indented (the stub suite's
format). -/
def failIndented (name detail : String) : String :=
  s!"FAIL: {name}{if detail.isEmpty then "" else "\n  " ++ detail}"

/-- Workspace trust for a test main: `Ideil.Project.Trust.override` set to a trust file in a fresh
scratch folder that names the fixture roots (`/tmp`, `$TMPDIR` and the working directory, the
checkout, each by its real path), so a test that opens a fixture runs its engine and git as before
and no check reads or writes the user's `~/.config/ideil/trust`. -/
def trustFixtureRoots : IO Unit := do
  let tmp? := (← IO.getEnv "TMPDIR").filter (!·.isEmpty)
  let roots := #["/tmp"] ++ tmp?.toArray ++ #[(← IO.currentDir).toString]
  let mut text := ""
  for r in roots do
    let c ← Ideil.Project.ConfigDir.canonical r
    text := Ideil.UI.TrustStore.add text c
  let f := (← Ideil.Rt.IO.createTempDir) / "trust"
  IO.FS.writeFile f text
  Ideil.Project.Trust.override.set (some (.store (some f)))
  kept "the trust mode (Ideil.Project.Trust.override)" do
    return toString (repr (← Ideil.Project.Trust.override.get))

/-- The test mains never touch the user's settings files: config, recent list, theme, sessions,
scratch history, blueprint fingerprints, trust records (`trustFixtureRoots`); crash-recovery
copies go to a fresh scratch folder. -/
def disableHomeFiles : IO Unit := do
  Ideil.Project.Config.disabled.set true  -- never the user's ~/.config/ideil/config
  Ideil.Project.Tree.recentDisabled.set true  -- nor its recent list
  Ideil.Project.ThemeFile.disabled.set true  -- nor its theme.conf
  Ideil.Project.Session.disabled.set true  -- nor its sessions/
  Ideil.Project.ScratchFile.disabled.set true  -- nor its scratch history
  Ideil.Project.BlueprintCache.disabled.set true  -- nor blueprint fingerprint records
  Ideil.Project.AutoBlueprint.disabled.set true  -- nor auto-blueprint data
  Ideil.Project.Library.disabled.set true  -- nor the Library's downloads
  -- nor its recover/ folder
  Ideil.Project.Recovery.dirOverride.set (some ((← Ideil.Rt.IO.createTempDir) / "recover"))
  kept "the settings files switched off (Ideil.Project.*.disabled, Recovery.dirOverride)" do
    return toString [← Ideil.Project.Config.disabled.get, ← Ideil.Project.Tree.recentDisabled.get,
      ← Ideil.Project.ThemeFile.disabled.get, ← Ideil.Project.Session.disabled.get,
      ← Ideil.Project.ScratchFile.disabled.get, ← Ideil.Project.BlueprintCache.disabled.get,
      ← Ideil.Project.AutoBlueprint.disabled.get, ← Ideil.Project.Library.disabled.get] ++
      s!" {(← Ideil.Project.Recovery.dirOverride.get).isSome}"
  trustFixtureRoots  -- nor its trust file: the fixture roots are trusted

end LeanTests.Support
