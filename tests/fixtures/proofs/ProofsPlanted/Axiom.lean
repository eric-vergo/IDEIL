/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# An axiom

Planted for the proofs check's self-test: an axiom declared in the package must fail it.
-/

namespace ProofsPlanted.Axiom

/-- An axiom that proves anything. -/
axiom oracle (p : Prop) : p

/-- A statement proved by the planted axiom. -/
theorem planted : 1 = 2 := oracle _

end ProofsPlanted.Axiom
