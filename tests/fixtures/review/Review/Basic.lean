/-! # Basic definitions for the reference shots -/

namespace Review

/-- The successor of a natural number. -/
def succ (n : Nat) : Nat := n + 1

theorem succ_pos (n : Nat) : 0 < succ n := by
  unfold succ
  omega

/-- A small structure. -/
structure Point where
  x : Nat
  y : Nat
deriving Repr

def Point.add (p q : Point) : Point := ⟨p.x + q.x, p.y + q.y⟩

theorem Point.add_comm (p q : Point) : p.add q = q.add p := by
  simp [Point.add, Nat.add_comm]

section Lists

def sumList : List Nat → Nat
  | [] => 0
  | x :: xs => x + sumList xs

theorem sumList_nil : sumList [] = 0 := rfl

end Lists

end Review
