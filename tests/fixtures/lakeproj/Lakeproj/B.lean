import Lakeproj.A

/-! Fixture module `B`: imports `A` and uses its theorem. -/

open Lakeproj

theorem uses_a (m : Nat) : m + m = 2 * m := by
  exact double_eq m

example : answer = 42 := rfl
