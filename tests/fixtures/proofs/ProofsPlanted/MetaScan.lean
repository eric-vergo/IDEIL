/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# A source that the scan before the build refuses whole

Planted for the proofs check's self-test of the source scan (`ProofsCheck.scanFaults`): an
`implemented_by`, which replaces compiled code, in a file that is not pinned by its text. The
library builds it; only the scan reads it.
-/

namespace ProofsPlanted.MetaScan

/-- The compiled code of `same`. -/
unsafe def sameImpl (a b : Nat) : Bool := ptrAddrUnsafe a == ptrAddrUnsafe b

/-- `false` to the kernel. -/
@[implemented_by sameImpl] def same (_a _b : Nat) : Bool := false

end ProofsPlanted.MetaScan
