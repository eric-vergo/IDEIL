/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.Cell

/-!
# A private constant with the user name of a guarded reference

Planted for the proofs check's self-test: this module declares, private to itself, a reference
with the user name of the guarded reference of `ProofsPlanted.RefSaved`. Its private name has
another module in its prefix, so it is a second constant with that user name. `RefSaved` imports
it; the check must find the reference by its exact private name and refuse the namesake.
-/

open ProofsPlanted.Cell

/-- The namesake, private to this module. -/
private initialize ProofsPlanted.RefSaved.cell : IO.Ref Cell ← IO.mkRef ∅
