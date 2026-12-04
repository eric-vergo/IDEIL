/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.Cell

/-!
# A reference set past the operations

Planted for the proofs check's self-test: `reset` sets the cell to the empty one with
`ST.Ref.set`, and `swapIn` swaps a cell in. The check must refuse both writes, and the empty cell
outside the initializer.
-/

namespace ProofsPlanted.RefSet

open ProofsPlanted.Cell

/-- The cell of the module. -/
private initialize cell : IO.Ref Cell ← IO.mkRef {}

/-- The cell set to the empty one. -/
def reset : IO Unit := cell.set {}

/-- The cell swapped for `c`. -/
def swapIn (c : Cell) : IO Cell := cell.swap c

end ProofsPlanted.RefSet
