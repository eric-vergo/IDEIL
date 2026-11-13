/-! Basic definitions of the beam436 fixture. -/

def hello := "world"

/-- Twice a natural number. -/
def double (n : Nat) : Nat := n + n

theorem double_eq (n : Nat) : double n = 2 * n := by
  unfold double
  omega
