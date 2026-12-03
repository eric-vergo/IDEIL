/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.Cell

/-!
# A reference passed to a function

Planted for the proofs check's self-test: `leak` passes the reference to `put`, which sets it.
The check does not follow a reference into a function and must refuse the use.
-/

namespace ProofsPlanted.RefPassed

open ProofsPlanted.Cell

/-- The cell of the module. -/
private initialize cell : IO.Ref Cell ← IO.mkRef {}

/-- The reference `r` set to `c`. -/
def put (r : IO.Ref Cell) (c : Cell) : IO Unit := r.set c

/-- The cell written back through `put`. -/
def leak : IO Unit := do put cell (← cell.get)

end ProofsPlanted.RefPassed
