/-! Comparator fixture (WP3-U7): the Solution. It matches the Challenge except for one `sorry`
(scenario 70 replaces it with `rw [double_eq]; omega` and audits again). -/

def double (n : Nat) : Nat := n + n

theorem double_eq (n : Nat) : double n = 2 * n := by
  unfold double; omega

theorem double_even (n : Nat) : double n % 2 = 0 := by
  sorry
