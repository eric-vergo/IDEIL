namespace Features

/-- A point in the plane. -/
structure Point where
  x : Nat
  y : Nat
  deriving Repr

instance : Add Point where
  add p q := ⟨p.x + q.x, p.y + q.y⟩

section Lemmas

/- an outer comment /- with a nested one -/ still a comment -/
@[simp] theorem swap_add (a b : Nat) : a + b = b + a := Nat.add_comm a b

theorem pair (p q : Prop) (h : p ∧ q) (n m : Nat) : q ∧ n + m = m + n := by
  obtain ⟨hp, hq⟩ := h
  have hc : n + m = m + n := Nat.add_comm n m
  let k := n + m
  exact ⟨hq, hc⟩

theorem later (n : Nat) : n = n := by
  sorry

def describe (pt : Point) : String :=
  s!"({pt.x}, {pt.y})"

end Lemmas

def origin : Point := { x := 0, y := 0 }

#check swap_add

end Features

example : Nat := Nat.succ 0

def countdown (n : Nat) : List Nat := go n
where go : Nat → List Nat
  | 0 => [0]
  | k + 1 => (k + 1) :: go k
