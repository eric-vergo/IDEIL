/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.RefNamesake

/-!
# A guarded reference saved and set back, beside a namesake

Planted for the proofs check's self-test: the reference `cell` is read whole into a second
reference and set back to the saved state, so its view goes back to an older generation. Another
module (`ProofsPlanted.RefNamesake`) declares a private constant with the same user name. The
check must hold this module's reference, not the namesake, and refuse the save, the set, the
second reference and the namesake.
-/

namespace ProofsPlanted.RefSaved

open ProofsPlanted.Cell

/-- The guarded reference. -/
private initialize cell : IO.Ref Cell ← IO.mkRef ∅

/-- A saved state. -/
private initialize saved : IO.Ref (Option Cell) ← IO.mkRef none

/-- Saves the state. -/
def save : IO Unit := do saved.set (some (← cell.get))

/-- Sets the state back to the saved one: the view goes back to an older generation. -/
def restore : IO Unit := do
  if let some c ← saved.get then cell.set c

end ProofsPlanted.RefSaved
