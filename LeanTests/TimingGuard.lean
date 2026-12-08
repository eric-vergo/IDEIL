/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.Support.Check

/-!
# The load guard of the timing stage

Run from `LeanTests/StubUnits.lean` (alone: `IDEIL_TEST_UNITS=TimingGuard.run`). A timing unit's
failure counts only when its attempt ran under a load at most the limit and under the timing lock
(`LeanTests.Support.runTimingUnit`). The load of an attempt is the larger of the 1-minute load
averages read before and after it (`attemptLoad`, `sampledAround`): a reading taken only after the
attempt missed a burst that ended during it (a bound failed twice at a load of 7.86 read after the
attempt, against a limit of 8). The checks inject the readings.
-/

namespace LeanTests.TimingGuard

open LeanTests.Support

/-- A sampler that gives the readings of `xs` in turn (the last one again when they run out). -/
def readings (xs : List Float) : IO (IO Float) := do
  let r ← IO.mkRef xs
  return do
    let l ← r.get
    match l with
    | [x] => return x
    | x :: rest => r.set rest; return x
    | [] => return 0

/-- The load of an attempt with the readings `before` and `after`, through `sampledAround`. -/
def loadOf (before after : Float) : IO Float := do
  return (← sampledAround (← readings [before, after]) (pure ())).2

/-- Every check of this module. -/
def run (check : Check) : IO Unit := do
  let high ← loadOf 9.0 7.86
  check "timing guard: a high reading before the attempt counts (9 before, 7.86 after)"
    (high == 9.0 && unfairAttempt high 8 true) s!"{high}"
  let late ← loadOf 7.86 9.0
  check "timing guard: a high reading after the attempt counts" (late == 9.0 &&
    unfairAttempt late 8 true) s!"{late}"
  let quiet ← loadOf 7.0 7.86
  check "timing guard: both readings at most the limit: a failure counts"
    (quiet == 7.86 && !unfairAttempt quiet 8 true) s!"{quiet}"
  check "timing guard: without the timing lock a failure is not comparable"
    (unfairAttempt 1.0 8 false) ""
  check "timing guard: the load of an attempt is the larger reading"
    (attemptLoad 3.5 2.0 == 3.5 && attemptLoad 2.0 3.5 == 3.5) ""

end LeanTests.TimingGuard
