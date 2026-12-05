/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.Cell
import Lean

/-!
# A holder tagged as a recursor, and a state forged by a generic cast

Planted for the proofs check's self-test: the state's module is unchanged. Beside the reference,
a second reference of a cell (`other`) is tagged as an auxiliary recursor by a metaprogram; the
cell it starts from is cast from a structure of the same shape by a cast whose type arguments are
variables (`coerce`); the guarded reference is compiled as `other`; `settle` runs a rollback; and
`alias` is compiled as the reference. The check must refuse the holder whatever its tag, the
`unsafe` declarations that name the state, the compiled replacements, the name of the reference
through an attribute and each declaration that is not on the module's list.
-/

namespace ProofsPlanted.TaggedHolder

open ProofsPlanted.Cell

/-- A structure of the cell's shape. -/
structure Fake where
  /-- As `Cell.view`. -/
  view : Tick := {}
  /-- As `Cell.hits`. -/
  hits : Nat := 0

/-- A cast whose type arguments are variables. -/
unsafe def coerce {α β : Type} (a : α) : β := unsafeCast a

/-- The second reference, made once as a closed term. -/
unsafe def other : IO.Ref Cell := unsafeBaseIO (IO.mkRef (coerce (β := Cell) ({} : Fake)))

open Lean Elab Command in
run_cmd liftTermElabM do
  for n in [``other] do modifyEnv (markAuxRecursor · n)

/-- The guarded reference, compiled as `other`. -/
@[implemented_by other]
private initialize cell : IO.Ref Cell ← IO.mkRef ∅

/-- A second name for the reference: its compiled code is the reference. -/
@[implemented_by cell] opaque alias : IO.Ref Cell

/-- A write in the allowed form. -/
def bumpNow : IO Unit := cell.modify (run .bump)

/-- A read in the allowed form. -/
def peek : IO Nat := return (← cell.get).view.gen

/-- The second reference set back to a forged empty cell. -/
unsafe def rollback : IO Unit := other.set (coerce (β := Cell) ({} : Fake))

/-- Looks like nothing; compiled, it sets the cell back. -/
@[implemented_by rollback]
def settle : IO Unit := pure ()

end ProofsPlanted.TaggedHolder
