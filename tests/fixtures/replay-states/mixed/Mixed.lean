/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
A module with an open proof beside a proved one: `sound` is proved, `open_step` is not (`sorry`),
`uses_open` depends on `open_step`, and `rests_on_axiom` rests on an axiom of the project. The
replay checks only what rests on Lean's standard three axioms alone, so it checks `sound` and
leaves the other three out.
-/

namespace Mixed

/-- Proved. -/
theorem sound : 2 + 2 = 4 := rfl

set_option warn.sorry false in
/-- Not proved yet. -/
theorem open_step : ∀ n : Nat, n + 0 = n := sorry

/-- Proved from the open step. -/
theorem uses_open : 3 + 0 = 3 := open_step 3

/-- An axiom of the project. -/
axiom assumed : ∀ n : Nat, n * 1 = n

/-- Proved from the project's axiom. -/
theorem rests_on_axiom : 5 * 1 = 5 := assumed 5

end Mixed
