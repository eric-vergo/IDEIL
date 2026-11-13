/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# A clean module

Planted for the proofs check's self-test: it must pass (the standard axioms only).
-/

namespace ProofsPlanted.Clean

/-- Excluded middle, which uses all three standard axioms. -/
theorem em' (p : Prop) : p ∨ ¬p := Classical.em p

end ProofsPlanted.Clean
