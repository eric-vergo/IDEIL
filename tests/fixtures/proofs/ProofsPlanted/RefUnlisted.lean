/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.Cell

/-!
# A writer that is not listed

Planted for the proofs check's self-test: `bumpTwice` writes the cell with operations only,
but the list of the users of the reference does not name it. The check must refuse it.
-/

namespace ProofsPlanted.RefUnlisted

open ProofsPlanted.Cell

/-- The cell of the module. -/
private initialize cell : IO.Ref Cell ← IO.mkRef {}

/-- The cell in two new generations. -/
def bumpTwice : IO Unit := cell.modify (·.bump.bump)

end ProofsPlanted.RefUnlisted
