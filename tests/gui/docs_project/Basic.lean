/-!
# Sums of odd numbers

The first $n$ odd numbers add up to a square:
$$\sum_{i<n} (2i+1) = n^2.$$
-/

/-- The sum of the first `n` odd numbers, $1 + 3 + \cdots + (2n-1)$. -/
def oddSum : Nat → Nat
  | 0 => 0
  | n + 1 => oddSum n + (2 * n + 1)

/-- The sum of the first $n$ odd numbers is $n^2$. -/
theorem oddSum_eq (n : Nat) : oddSum n = n * n := by
  induction n with
  | zero => rfl
  | succ k ih =>
    rw [oddSum, ih]
    sorry

example : oddSum 3 = 9 := by decide

example : oddSum 4 = 15 := by decide
