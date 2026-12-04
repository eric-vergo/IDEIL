/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.Cell

/-!
# An older state brought back in the step of a fold, through a field that names it by a definition

Planted for the proofs check's self-test: `Hidden` holds a cell in a field of type `fam.T`, where
`fam` is a definition whose value is `⟨Cell⟩`. `restoreFold` folds a list of them over the given
state, and its step takes the accumulator and an element apart in one `match` and gives the
element's cell, so the generation goes back. The check must refuse the write.
-/

namespace ProofsPlanted.RefHiddenFold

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

/-- The cell put back, one element at a time, to the cells `hs` keep. -/
private def restoreFold (hs : List Hidden) : IO Unit :=
  cell.modify fun c => hs.foldl (fun acc h => match acc, h with | _, ⟨old⟩ => old) c

end ProofsPlanted.RefHiddenFold
