namespace Test
-- a tiny project for the blueprint tests
theorem thm_a (n : Nat) : n + 0 = n := rfl
def a : Nat := 1

theorem lem_b (n : Nat) : n ≤ n * n := Nat.le_mul_self n
end Test
