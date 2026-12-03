/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.Cell

/-!
# A starting value outside the initializer

Planted for the proofs check's self-test: `hitFresh` writes the cell with an operation, but
names the empty cell to compute its argument. The check must refuse the empty cell outside the
initializer.
-/

namespace ProofsPlanted.RefStartValue

open ProofsPlanted.Cell

/-- The cell of the module. -/
private initialize cell : IO.Ref Cell ← IO.mkRef {}

/-- The hits of the empty cell added to the cell. -/
def hitFresh : IO Unit := do
  let c : Cell := {}
  cell.modify fun x => x.hit c.hits

end ProofsPlanted.RefStartValue
