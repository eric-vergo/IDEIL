/-! A tiny library about doubling. -/

namespace Demo

/-- Twice a natural number. -/
def double (n : Nat) : Nat := 2 * n

/-- Doubling is adding a number to itself: $2n = n + n$. -/
theorem double_eq (n : Nat) : double n = n + n := by
  unfold double; omega

theorem double_add (a b : Nat) : double (a + b) = double a + double b := by
  unfold double; omega

end Demo

namespace Demo

/-- Doubling is monotone. -/
theorem double_mono (a b : Nat) (h : a ≤ b) : double a ≤ double b := by
  sorry

/-- A fact settled by compiled code. -/
theorem double_big : double 1000 = 2000 := by native_decide

/-- Doubling twice. -/
theorem double_double (n : Nat) : double (double n) = 4 * n := by
  unfold double; omega

end Demo
