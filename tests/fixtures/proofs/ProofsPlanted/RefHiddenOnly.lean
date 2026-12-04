/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.Cell

/-!
# An older state taken out of the only value a `match` takes apart

Planted for the proofs check's self-test: `Hidden` holds a cell in a field of type `fam.T`, where
`fam` is a definition whose value is `⟨Cell⟩`. `restoreOnly` is private and writes the reference
with a `match` whose only value taken apart is a `Hidden` it is given, and gives that value's
cell. The given state is not taken apart at all. The check must refuse the write: the cell a
pattern binds comes from a value that the operations did not make.
-/

namespace ProofsPlanted.RefHiddenOnly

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

/-- The cell put back to the one `h` keeps. -/
private def restoreOnly (h : Hidden) : IO Unit :=
  cell.modify fun _ => match h with | ⟨old⟩ => old

end ProofsPlanted.RefHiddenOnly
