-- Fault fixture: an incomplete proof. Expect a "declaration uses 'sorry'" warning.
theorem incomplete (n : Nat) : n + 0 = n := by
  sorry

theorem also_incomplete : 2 + 2 = 4 := sorry
