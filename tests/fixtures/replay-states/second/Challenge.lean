/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
namespace Fgd

/-- Twice a number. -/
def double (n : Nat) : Nat := 2 * n

/-- Every double is odd (it is not). -/
theorem double_odd (n : Nat) : double n = 2 * n + 1 := by
  sorry

end Fgd
