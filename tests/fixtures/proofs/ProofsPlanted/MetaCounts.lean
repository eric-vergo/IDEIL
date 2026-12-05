/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Sources that the scan before the build counts and refuses

Planted for the proofs check's self-test of the source scan (`ProofsCheck.scanFaults`): an
`unsafe` that the closed list does not count, an `initialize` whose term runs an action, and a
binding to the runtime's `lean_st_ref_put`. The library builds it; only the scan reads it.
-/

namespace ProofsPlanted.MetaCounts

/-- A pointer, read. -/
unsafe def addr (a : Nat) : USize := ptrAddrUnsafe a

/-- A reference made after a read. -/
initialize later : IO.Ref Nat ← IO.mkRef (← pure 0)

/-- The runtime's reference write. -/
@[extern "lean_st_ref_put"] opaque put (r : @& Nat) (v : Nat) : BaseIO Unit

end ProofsPlanted.MetaCounts
