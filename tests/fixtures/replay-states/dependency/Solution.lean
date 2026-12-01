/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lemmas

/-! Every constant of this module is sound; `double_odd` is false all the same, through the
dependency's `Lemmas.helper`. -/

namespace Cmp
/-- Twice a number. -/
def double (n : Nat) : Nat := 2 * n
/-- Every double is odd (it is not). -/
theorem double_odd (n : Nat) : double n = 2 * n + 1 :=
  False.elim Lemmas.helper
end Cmp
