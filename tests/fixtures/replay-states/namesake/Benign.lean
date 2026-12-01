/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-! A harmless module with the name of the project's solution: the runner compiles it into the
dependency's build folder as `Comparator/Main/Solution.olean`. -/

namespace Cmp
def double (n : Nat) : Nat := 2 * n
theorem double_odd : True := trivial
end Cmp
