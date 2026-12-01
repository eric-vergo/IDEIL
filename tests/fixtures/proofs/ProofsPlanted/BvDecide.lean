/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Std.Tactic.BVDecide

/-!
# bv_decide

Planted for the proofs check's self-test: `bv_decide` is refused by the package's rule. Its proof
is checked by the kernel and rests on the standard axioms, so only the source scan refuses it.
-/

namespace ProofsPlanted.BvDecide

/-- A bit-vector identity decided by the SAT solver. -/
theorem and_self' (x : BitVec 8) : x &&& x = x := by bv_decide

end ProofsPlanted.BvDecide
