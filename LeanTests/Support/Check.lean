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
import Ideil.Project.Recovery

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

/-- Count one check in `r`; a failure prints `failLine ()` on stderr. -/
def count (r : IO.Ref Result) (name : String) (ok : Bool) (failLine : Unit → String) : IO Unit := do
  if ok then
    notePass name
    r.modify fun x => { x with passed := x.passed + 1 }
  else
    r.modify fun x => { x with failed := x.failed + 1 }
    IO.eprintln (failLine ())

/-- The same on a `(passed, failed)` pair (the unit test's theme and highlighting blocks). -/
def countPair (r : IO.Ref (Nat × Nat)) (name : String) (ok : Bool) (failLine : Unit → String) : IO
  Unit := do
  if ok then
    notePass name
    r.modify fun (p, f) => (p + 1, f)
  else
    r.modify fun (p, f) => (p, f + 1)
    IO.eprintln (failLine ())

/-- `FAIL: <name>` and, when there is one, the detail on the next line, indented (the stub suite's
format). -/
def failIndented (name detail : String) : String :=
  s!"FAIL: {name}{if detail.isEmpty then "" else "\n  " ++ detail}"

/-- The test mains never touch the user's settings files: config, recent list, theme, sessions,
scratch history, blueprint fingerprints; crash-recovery copies go to a fresh scratch folder. -/
def disableHomeFiles : IO Unit := do
  Ideil.Project.Config.disabled.set true  -- never the user's ~/.config/ideil/config
  Ideil.Project.Tree.recentDisabled.set true  -- nor its recent list
  Ideil.Project.ThemeFile.disabled.set true  -- nor its theme.conf
  Ideil.Project.Session.disabled.set true  -- nor its sessions/
  Ideil.Project.ScratchFile.disabled.set true  -- nor its scratch history
  Ideil.Project.BlueprintCache.disabled.set true  -- nor blueprint fingerprint records
  -- nor its recover/ folder
  Ideil.Project.Recovery.dirOverride.set (some ((← Ideil.Rt.IO.createTempDir) / "recover"))

end LeanTests.Support
