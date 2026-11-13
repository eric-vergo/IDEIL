/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# native_decide

Planted for the proofs check's self-test: a proof that trusts compiled code must fail it.
-/

namespace ProofsPlanted.NativeDecide

/-- A statement proved by evaluation in compiled code. -/
theorem planted : 2 + 2 = 4 := by native_decide

end ProofsPlanted.NativeDecide
