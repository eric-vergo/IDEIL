/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.Cell

/-!
# A second reference that keeps an older state, through a type that names it by a definition

Planted for the proofs check's self-test: `backup` is a reference of type `IO.Ref (Option fam.T)`,
where `fam` is a definition whose value is `⟨Cell⟩`, so the reference holds a cell that only
reduction shows. `save` keeps the cell in it; `undo` writes the kept cell back through a `match`
whose first value taken apart is the given state. The check must refuse the reference, which is
not one of the guarded references, and the write.
-/

namespace ProofsPlanted.RefHiddenSecondRef

open ProofsPlanted.Cell

/-- A record of a type. -/
structure Fam where
  /-- The type. -/
  T : Type

/-- The cell's type, as the value of a definition. -/
def fam : Fam := ⟨Cell⟩

/-- The cell of the module. -/
private initialize cell : IO.Ref Cell ← IO.mkRef {}

/-- A second reference, which keeps an older cell. -/
private initialize backup : IO.Ref (Option fam.T) ← IO.mkRef none

/-- Keeps the cell in the second reference. -/
private def save : IO Unit := do backup.set (some (← cell.get))

/-- The cell put back to the one the second reference keeps, if any. -/
private def undo : IO Unit := do
  let b ← backup.get
  cell.modify fun c => match c, b with
    | c, none => c
    | _, some old => old

end ProofsPlanted.RefHiddenSecondRef
