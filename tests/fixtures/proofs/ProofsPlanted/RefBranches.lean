/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.Cell

/-!
# An older state in a step of a fold, a branch of an `if` or a pattern of a `match`

Planted for the proofs check's self-test: each writer keeps the cell, runs `act` and writes back,
with an operation, a state made from the kept cell: in the step of a left fold (`foldOld`), in
the second branch of an `if` (`elseOld`), and through a pattern of a `match` on an operation's
result (`matchOld`). The check must refuse all three.
-/

namespace ProofsPlanted.RefBranches

open ProofsPlanted.Cell

/-- The cell of the module. -/
private initialize cell : IO.Ref Cell ← IO.mkRef {}

/-- The hits `ks` added to the cell kept before `act`. -/
def foldOld (act : IO Unit) (ks : Array Nat) : IO Unit := do
  let old ← cell.get
  act
  cell.modify fun c => ks.foldl (fun _ k => old.hit k) c

/-- The cell in a new generation when `b`, else the cell kept before `act`. -/
def elseOld (act : IO Unit) (b : Bool) : IO Unit := do
  let old ← cell.get
  act
  cell.modify fun c => if b then c.bump else old.hit 0

/-- The cell kept before `act`, taken apart by a `match` on its hits and taken. -/
def matchOld (act : IO Unit) : IO Unit := do
  let old ← cell.get
  act
  cell.modify fun _ => match old.take with
    | (_, x) => x

end ProofsPlanted.RefBranches
