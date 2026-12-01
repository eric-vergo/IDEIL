theorem double_eq (n : Nat) : n + n = 2 * n := by omega

unsafe def fastDouble (n : Nat) : Nat := n <<< 1

partial def collatzSteps (n : Nat) : Nat :=
  if n ≤ 1 then 0 else collatzSteps (if n % 2 == 0 then n / 2 else 3 * n + 1) + 1

example : 2 + 2 = 4 := rfl
