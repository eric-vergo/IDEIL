/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# A sorry

Planted for the proofs check's self-test: a proof left as `sorry` must fail it.
-/

namespace ProofsPlanted.Sorry

/-- A statement whose proof is missing. -/
theorem planted (n : Nat) : n + 0 = n := sorry

end ProofsPlanted.Sorry
