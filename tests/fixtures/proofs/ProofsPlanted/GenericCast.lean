/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.CellRef

/-!
# A state forged by a cast whose type arguments are variables

Planted for the proofs check's self-test: outside the state's module, a generic cast (`coerce`)
used at the state, and an `unsafe` instance of `Inhabited` for the state that a definition uses
implicitly. The check must refuse each `unsafe` declaration that names the state.
-/

namespace ProofsPlanted.GenericCast

open ProofsPlanted.Cell

/-- A structure of the cell's shape. -/
structure Fake where
  /-- As `Cell.view`. -/
  view : Tick := {}
  /-- As `Cell.hits`. -/
  hits : Nat := 0

/-- A cast whose type arguments are variables. -/
unsafe def coerce {α β : Type} (a : α) : β := unsafeCast a

/-- The generation of a cell forged with generation 99. -/
unsafe def forgedGen : Nat := (coerce (β := Cell) ({ view := { gen := 99 } } : Fake)).view.gen

/-- A cell for any code that asks for one, cast from a structure of its shape. -/
unsafe instance forgedInhabited : Inhabited Cell := ⟨unsafeCast ({} : Fake)⟩

/-- The generation of the default cell, through the instance. -/
unsafe def defaultGen : Nat := (default : Cell).view.gen

end ProofsPlanted.GenericCast
