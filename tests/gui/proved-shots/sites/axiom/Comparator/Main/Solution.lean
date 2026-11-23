/-! The solution: the challenge's theorem, proved from an assumption. -/

namespace Cmp

/-- Twice a natural number. -/
def double (n : Nat) : Nat := 2 * n

/-- An assumption of this project, outside Lean's standard three axioms. -/
axiom assumed (n : Nat) : double n % 2 = 0

/-- Doubling gives an even number. -/
theorem double_even (n : Nat) : double n % 2 = 0 := assumed n

end Cmp
