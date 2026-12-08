/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.Cell

/-!
# Uses of a guarded reference outside the allowed forms

Planted for the proofs check's self-test: in the reference's own module, a set, a swap, writes
with a function other than `run op` or `runGet op` (an operation of the state called directly, a
constant function, `run` expanded into a lambda, a local function named `run`), a read that is
not bound, a read whose state escapes, the reference passed to a function, and a declaration
whose type names the reference. The check must refuse each.
-/

namespace ProofsPlanted.RefForms

open ProofsPlanted.Cell

/-- The cell of the module. -/
private initialize cell : IO.Ref Cell ← IO.mkRef ∅

/-- Back to the empty cell. -/
def reset : IO Unit := cell.set ∅

/-- The cell swapped with the result of an operation. -/
def swapIn : IO Unit := do
  let c ← cell.get
  discard <| cell.swap (run .bump c)

/-- A state kept, then written back. -/
def rollback : IO Unit := do
  let old ← cell.get
  cell.modify (run .bump)
  cell.modify fun _ => old

/-- The operation of the state called directly. -/
def bumpDirect : IO Unit := cell.modify (·.bump)

/-- `run` expanded into a lambda. -/
def bumpExpanded : IO Unit := cell.modify fun c => run .bump c

/-- `runGet` expanded into a lambda. -/
def takeExpanded : IO Nat := cell.modifyGet fun c => runGet .take c

/-- A local function named `run`. -/
def bumpShadowed : IO Unit :=
  let run := fun (_ : Op) (c : Cell) => c
  cell.modify (run .bump)

/-- The state given out by a read that is not bound. -/
def leak : IO Cell := cell.get

/-- The state given out by a bound read. -/
def leakBound : IO Cell := do
  let c ← cell.get
  return c

/-- Takes a reference. -/
def give (_r : IO.Ref Cell) : IO Unit := pure ()

/-- The reference passed on. -/
def passOn : IO Unit := give cell

/-- A function whose type names the reference. -/
def pinned (r : {x : IO.Ref Cell // x = cell}) : IO.Ref Cell := r.1

end ProofsPlanted.RefForms
