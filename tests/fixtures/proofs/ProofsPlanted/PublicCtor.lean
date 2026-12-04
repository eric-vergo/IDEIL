/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# A guarded type with a public constructor

Planted for the proofs check's self-test: the self-test holds `Box` to the rule of the types whose
operations have theorems, and its constructor is public, so any module can make a box. The check
must name the constructor.
-/

namespace ProofsPlanted.PublicCtor

/-- A box. -/
structure Box where
  /-- Its number. -/
  n : Nat

end ProofsPlanted.PublicCtor
