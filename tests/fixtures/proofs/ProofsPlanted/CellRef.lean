/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.Cell

/-!
# The reference of a guarded state, used only in the allowed forms

Planted for the proofs check's self-test, in the form of `IdeilGui.Caches`: the reference `cell`
starts as `IO.mkRef ∅`, and every use of it is a read bound to a name that only `Cell.view` and
`Cell.hits` take, `cell.modify (run op)` or `cell.modifyGet (runGet op)`, also inside an `if`,
a loop and the initializer of a hook. The check must pass it.
-/

namespace ProofsPlanted.CellRef

open ProofsPlanted.Cell

/-- The cell of the module. -/
private initialize cell : IO.Ref Cell ← IO.mkRef ∅

/-- The generation of the cell. -/
def peek : IO Nat := return (← cell.get).view.gen

/-- The generation and the hits of the cell, from one read. -/
def peekBoth : IO (Nat × Nat) := do
  let c ← cell.get
  return (c.view.gen, c.hits)

/-- The cell in a new generation. -/
def bumpNow : IO Unit := cell.modify (run .bump)

/-- The hits `ks` added. -/
def hitAll (ks : Array Nat) : IO Unit := cell.modify (run (.hitAll ks))

/-- The hits taken. -/
def takeNow : IO Nat := cell.modifyGet (runGet .take)

/-- The cell in a new generation when `b`, then each hit of `ks` while the generation is small. -/
def mixed (b : Bool) (ks : List Nat) : IO Unit := do
  if b then cell.modify (run .bump)
  for k in ks do
    if (← cell.get).view.gen < 10 then cell.modify (run (.hit k))

/-- `peek` applied through a function is `peek`: a theorem about the module's code that names no
part of the state. -/
theorem peek_app : (fun _ : Unit => peek) () = peek := rfl

/-- A callback that bumps the cell: still a write by `run`. -/
initialize bumper : IO.Ref (IO Unit) ← IO.mkRef (cell.modify (run .bump))

end ProofsPlanted.CellRef
