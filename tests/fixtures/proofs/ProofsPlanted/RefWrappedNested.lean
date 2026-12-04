/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.Cell

/-!
# An older state brought back through a wrapper nested in another type

Planted for the proofs check's self-test: `Slot` holds a cell in a field, and `Shelf` holds a list
of slots, so a shelf holds cells two types down. `rollbackShelved` keeps the cell on a shelf, runs
`act`, and writes the kept cell back through a `match` on the shelf; `rollbackFolded` writes it
back through a `match` on the element in the step of a left fold over kept slots. The check must
refuse both writes. `shelve` gives the cell on a shelf, so it makes a value that holds a cell and
has no theorem; `restoreShelf` is public and takes a shelf. The check must refuse both, which it
sees only by following the fields two types down.
-/

namespace ProofsPlanted.RefWrappedNested

open ProofsPlanted.Cell

/-- A slot that holds a cell. -/
inductive Slot where
  /-- A kept cell. -/
  | kept (c : Cell)

/-- A row of slots. -/
inductive Shelf where
  /-- The slots, in order. -/
  | row (slots : List Slot)

/-- The cell of the module. -/
private initialize cell : IO.Ref Cell ← IO.mkRef {}

/-- The cell as it was before `act`, kept on a shelf. -/
def rollbackShelved (act : IO Unit) : IO Unit := do
  let shelf := Shelf.row [.kept (← cell.get)]
  act
  cell.modify fun current =>
    match shelf with
    | .row (.kept previous :: _) => previous
    | _ => current

/-- The cell as it was before `act`, kept in a slot and taken back in a fold's step. -/
def rollbackFolded (act : IO Unit) : IO Unit := do
  let slots := #[Slot.kept (← cell.get)]
  act
  cell.modify fun current => slots.foldl (fun _ s => match s with | .kept previous => previous)
    current

/-- The cell, kept on a shelf. -/
def shelve : IO Shelf := return .row [.kept (← cell.get)]

/-- The cell put back to the first kept cell of `shelf`. -/
def restoreShelf (shelf : Shelf) : IO Unit :=
  cell.modify fun current =>
    match shelf with
    | .row (.kept previous :: _) => previous
    | _ => current

end ProofsPlanted.RefWrappedNested
