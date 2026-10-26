/-! Comparator fixture (WP3-U7): the Challenge. Statements only; the proofs are `sorry`. -/

def double (n : Nat) : Nat := n + n

theorem double_eq (n : Nat) : double n = 2 * n := sorry

theorem double_even (n : Nat) : double n % 2 = 0 := sorry
