/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.Cell

/-!
# A state kept in a class's type field, reached through an instance

Planted for the proofs check's self-test: the class `Store` has a type field `Snap`, and the
instance on `Unit` sets it to the cell's type, so `Store.Snap Unit` is a cell only after the
instance is unfolded. `keepS` gives the cell as a `Store.Snap Unit` and has no theorem;
`restoreS` writes back the cell an `Option (Store.Snap Unit)` keeps, through a `match` whose first
value taken apart is the given state. The check must refuse the maker and the write.
-/

namespace ProofsPlanted.RefHiddenClass

open ProofsPlanted.Cell

/-- A store with a type of snapshots. -/
class Store (σ : Type) where
  /-- The type of snapshots. -/
  Snap : Type

/-- The snapshots of the unit store are cells. -/
instance : Store Unit := ⟨Cell⟩

/-- The cell of the module. -/
private initialize cell : IO.Ref Cell ← IO.mkRef {}

/-- The cell, as a snapshot of the unit store. -/
def keepS : IO (Store.Snap Unit) := return (← cell.get : Cell)

/-- The cell put back to the snapshot `o` keeps, if any. -/
private def restoreS (o : Option (Store.Snap Unit)) : IO Unit :=
  cell.modify fun c => match c, o with
    | c, none => c
    | _, some old => old

end ProofsPlanted.RefHiddenClass
