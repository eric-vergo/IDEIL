/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.Cell

/-!
# A state kept in a field whose type names it only through a definition's value

Planted for the proofs check's self-test: `Hidden` holds a cell in a field of type `fam.T`, where
`fam` is a definition (not a type alias) whose value is `⟨Cell⟩`. No constant of the field's type
is the cell's type; only reduction shows that the field holds a cell. `keepH` makes a `Hidden` and
has no theorem; `restoreH` takes a `Hidden` (it is public and names the reference) and writes its
cell back through a `match` whose first value taken apart is the given state, so the generation
goes back. The check must refuse the maker, the public argument and the write.
-/

namespace ProofsPlanted.RefHiddenField

open ProofsPlanted.Cell

/-- A record of a type. -/
structure Fam where
  /-- The type. -/
  T : Type

/-- The cell's type, as the value of a definition. -/
def fam : Fam := ⟨Cell⟩

/-- Holds a cell; the type of its field names `fam`, not `Cell`. -/
structure Hidden where
  /-- The kept cell. -/
  x : fam.T

/-- The cell of the module. -/
private initialize cell : IO.Ref Cell ← IO.mkRef {}

/-- The cell, kept in a `Hidden`. -/
def keepH : IO Hidden := return ⟨← cell.get⟩

/-- The cell put back to the one `h` keeps, with the given state as the first value matched. -/
def restoreH (h : Hidden) : IO Unit :=
  cell.modify fun c => match c, h with | _, ⟨old⟩ => old

end ProofsPlanted.RefHiddenField
