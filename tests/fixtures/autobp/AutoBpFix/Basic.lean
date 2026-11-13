module

public section

/-- A binary tree. -/
inductive Tree where
  | leaf
  | node (l r : Tree)

/-- The number of nodes and leaves. -/
def Tree.size : Tree → Nat
  | .leaf => 1
  | .node l r => l.size + r.size + 1

theorem Tree.size_pos (t : Tree) : 0 < t.size := by
  cases t <;> simp [Tree.size]

/-- A point of the plane. -/
structure Point where
  x : Nat
  y : Nat

/-- The origin. -/
@[expose] def Point.origin : Point := ⟨0, 0⟩

@[simp] theorem Point.origin_x : Point.origin.x = 0 := rfl

/-- Things with a size. -/
class HasSize (α : Type) where
  size : α → Nat

instance : HasSize Tree := ⟨Tree.size⟩

end
