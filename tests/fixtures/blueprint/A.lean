namespace Test
-- a tiny project for the blueprint tests (round 4 B1 / B2)
theorem thm_a (n : Nat) : n + 0 = n := rfl
def a : Nat := 1

theorem lem_b (n : Nat) : n ≤ n * n := by sorry
end Test
