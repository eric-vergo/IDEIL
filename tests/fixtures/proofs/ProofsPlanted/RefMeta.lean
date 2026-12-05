/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.Cell

/-!
# Uses of a guarded reference made by a macro, unsafe code and a hook

Planted for the proofs check's self-test: in the reference's module, a use that a macro writes,
an `unsafe` definition that sets the reference and is the compiled code of a harmless one
(`implemented_by`), and the initializer of a hook that keeps a closure setting it. The check
reads the elaborated declarations, so it must refuse each.
-/

namespace ProofsPlanted.RefMeta

open ProofsPlanted.Cell

/-- The cell of the module. -/
private initialize cell : IO.Ref Cell ← IO.mkRef ∅

/-- A term that empties the cell. -/
local macro "reset!" : term => `(cell.set ∅)

/-- The cell emptied through the macro. -/
def viaMacro : IO Unit := reset!

/-- Sets the cell to the empty state. -/
unsafe def evil : IO Unit := cell.set ∅

/-- Harmless as written; its compiled code is `evil`. -/
@[implemented_by evil]
def benign : IO Unit := pure ()

/-- A callback that empties the cell. -/
initialize hook : IO.Ref (IO Unit) ← IO.mkRef (cell.set ∅)

end ProofsPlanted.RefMeta
