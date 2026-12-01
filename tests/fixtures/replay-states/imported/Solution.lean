/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Demo.Basic

namespace Cmp

/-- Twice a number. -/
def double (n : Nat) : Nat := 2 * n

/-- Every double is even: `double n` is `Demo.double n`, which the library's `Demo.double_eq`
writes as `n + n`. -/
theorem double_even (n : Nat) : ∃ k, double n = 2 * k :=
  ⟨n, (Demo.double_eq n).trans (Nat.two_mul n).symm⟩

end Cmp
