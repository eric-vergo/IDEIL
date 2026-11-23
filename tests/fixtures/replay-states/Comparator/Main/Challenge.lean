/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
namespace Cmp

/-- Twice a number. -/
def double (n : Nat) : Nat := 2 * n

/-- Every double is even. -/
theorem double_even (n : Nat) : ∃ k, double n = 2 * k := by
  sorry

end Cmp
