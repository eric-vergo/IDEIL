import Beam436.Basic

/-! Errors on purpose, outside the library root: a type error and a failing proof. -/

def wrong : Nat := "not a number"

theorem double_two : double 2 = 5 := by
  decide
