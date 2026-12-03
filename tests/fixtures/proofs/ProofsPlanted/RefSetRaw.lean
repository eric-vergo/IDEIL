/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.Cell

/-!
# A public writer of any state

Planted for the proofs check's self-test: `setRaw` is public, takes a cell and writes it;
`sendFrame` calls it with the empty cell. The check must refuse the writer and the empty cell
outside the initializer.
-/

namespace ProofsPlanted.RefSetRaw

open ProofsPlanted.Cell

/-- The cell of the module. -/
private initialize cell : IO.Ref Cell ← IO.mkRef {}

/-- The cell set to `c`. -/
def setRaw (c : Cell) : IO Unit := cell.set c

/-- A frame that resets the cell. -/
def sendFrame : IO Unit := setRaw {}

end ProofsPlanted.RefSetRaw
