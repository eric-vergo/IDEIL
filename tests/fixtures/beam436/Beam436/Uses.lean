import Beam436.Basic

/-! Uses `double` from `Beam436.Basic`: a finished proof, a `sorry` and a definition. -/

theorem double_add (a b : Nat) : double (a + b) = double a + double b := by
  unfold double
  omega

theorem double_pos (n : Nat) (h : 0 < n) : 0 < double n := by
  sorry

def quadruple (n : Nat) : Nat := double (double n)
