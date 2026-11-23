def str : Nat → Nat
  | 0 => 0
  | n + 1 => str n
def wf (n : Nat) : Nat := if h : n ≤ 1 then n else wf (n / 2) + 1
termination_by n
decreasing_by omega
def wh : Nat := aux 2 where aux (n : Nat) : Nat := n
instance : Inhabited (Fin 3) := ⟨0⟩
opaque op : Nat
theorem t : str 0 = 0 := rfl
