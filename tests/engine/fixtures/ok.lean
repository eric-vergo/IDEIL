theorem t (p q : Prop) (hp : p) (hq : q) : p ∧ q := by
  constructor
  · exact hp
  · exact hq

def double (n : Nat) : Nat := 2 * n

#eval double 21
