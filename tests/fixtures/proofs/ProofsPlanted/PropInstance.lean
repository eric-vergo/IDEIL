/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# A Prop-valued instance

Planted for the proofs check's self-test: an instance is not a theorem the chapter lists and needs
no docstring (the style guide exempts instances), even when its type is a proposition. It must pass.
-/

namespace ProofsPlanted.PropInstance

/-- A class whose instances are proofs. -/
class Holds (p : Prop) : Prop where
  /-- The proof. -/
  out : p

instance : Holds True := ⟨trivial⟩

/-- A listed theorem, from the instance. -/
theorem holds_true : True := Holds.out

/-- A proof abstracted as an auxiliary `proof_1` and a `match_1`: generated, so neither is listed. -/
theorem pick (n : Nat) : (match n with | 0 => 1 | k + 1 => k + 2) > 0 := by
  cases n <;> simp

end ProofsPlanted.PropInstance
