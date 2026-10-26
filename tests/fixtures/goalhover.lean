theorem addz (n m : Nat) (h : n = m) : n + 0 = m := by
  rw [Nat.add_zero]
  exact h
