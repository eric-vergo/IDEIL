/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-! Planted for the proofs check's self-test: a module docstring without a title must fail it. -/

namespace ProofsPlanted.Untitled

/-- A true statement. -/
theorem planted (n : Nat) : n + 0 = n := rfl

end ProofsPlanted.Untitled
