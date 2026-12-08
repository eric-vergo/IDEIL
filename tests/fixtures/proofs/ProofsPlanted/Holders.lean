/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.CellRef

/-!
# Declarations that can hold a guarded state, outside its module

Planted for the proofs check's self-test: outside the module of `Cell`, a function that gives a
reference of a cell, a reference of an array of such references, a reference of an optional
cell, a structure with a reference field, a class whose instance carries one, and an alias of the
state used in a reference's type. Each could keep a state that no operation made, or a state
read whole. The check must refuse each.
-/

namespace ProofsPlanted.Holders

open ProofsPlanted.Cell

/-- A reference made on demand. -/
noncomputable opaque later : Unit → IO.Ref Cell

/-- References kept in an array. -/
initialize several : IO.Ref (Array (IO.Ref Cell)) ← IO.mkRef #[]

/-- An optional cell. -/
initialize saved : IO.Ref (Option Cell) ← IO.mkRef none

/-- A structure that holds a reference. -/
structure Box where
  /-- The reference. -/
  held : IO.Ref Cell

/-- A class whose instance carries a reference. -/
class Keeps where
  /-- The reference. -/
  kept : IO.Ref Cell

/-- The instance: its type names only `Keeps`. -/
noncomputable instance boxed : Keeps := ⟨later ()⟩

/-- Another name of the state. -/
abbrev Same := Cell

/-- A reference whose type names the state through the alias. -/
initialize viaAlias : IO.Ref (Option Same) ← IO.mkRef none

end ProofsPlanted.Holders
