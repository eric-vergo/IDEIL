/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
namespace Demo

/-- Twice a number. -/
def double (n : Nat) : Nat := 2 * n

/-- Doubling adds a number to itself. -/
theorem double_eq (n : Nat) : double n = n + n := Nat.two_mul n

theorem double_zero : double 0 = 0 := rfl

end Demo
