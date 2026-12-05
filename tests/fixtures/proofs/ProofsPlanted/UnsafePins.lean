/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.CellRef

/-!
# Unsafe declarations outside the closed list or not as pinned

Planted for the proofs check's self-test: an `unsafe` function that takes the cell's view and is
on no list; an `unsafe` declaration on the closed list whose body is not the one pinned; and an
allowed replacement whose compiled code is not the one pinned. The check must refuse each.
-/

namespace ProofsPlanted.UnsafePins

open ProofsPlanted.Cell

/-- Reads the view's object as a pointer. -/
unsafe def poke (t : Tick) : USize := ptrAddrUnsafe t

/-- On the closed list, with a digest no declaration has. -/
unsafe def pinnedPoke (n : Nat) : USize := ptrAddrUnsafe n

/-- The compiled code of `pinnedSame`. -/
unsafe def pinnedSameImpl (a b : Nat) : Bool := ptrAddrUnsafe a == ptrAddrUnsafe b

/-- An allowed replacement, with digests no declaration has. -/
@[implemented_by pinnedSameImpl] def pinnedSame (_a _b : Nat) : Bool := false

end ProofsPlanted.UnsafePins
