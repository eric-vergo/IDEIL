/-- Doubling is adding a number to itself. -/
theorem two_mul' (n : Nat) : 2 * n = n + n := by
  omega

/-- A number below another is at most its predecessor. -/
theorem le_pred_of_lt' {m n : Nat} (h : m < n) : m ≤ n - 1 := by
  omega
