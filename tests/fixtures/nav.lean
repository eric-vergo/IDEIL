/-- Doubles a number. -/
def double (n : Nat) : Nat := n + n

def quad (n : Nat) : Nat := double (double n)

theorem quad_eq (n : Nat) : quad n = double n + double n := rfl

def next (n : Nat) : Nat := Nat.succ n

theorem todo : quad 1 = 4 := sorry
