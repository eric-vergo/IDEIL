def fib : Nat → Nat
  | 0 => 0
  | 1 => 1
  | n + 2 => fib n + fib (n + 1)

def sumTo (n : Nat) : Nat := Id.run do
  let mut acc := 0
  for i in [0:n+1] do
    acc := acc + i
  return acc

theorem sumTo_zero : sumTo 0 = 0 := by
  decide

structure Point where
  x : Nat
  y : Nat
deriving Repr

def Point.add (p q : Point) : Point := ⟨p.x + q.x, p.y + q.y⟩
#eval (Point.add ⟨1, 2⟩ ⟨3, 4⟩).x + fib 10 + sumTo 4
