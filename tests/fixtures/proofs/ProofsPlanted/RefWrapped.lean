/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.Cell

/-!
# An older state brought back through a wrapper type

Planted for the proofs check's self-test: `Archived` is a type of the module that holds a cell in a
constructor's field, and its type mentions no cell. `rollbackWrapped` keeps the cell in an
`Archived`, runs `act`, and writes the kept cell back through a `match` on the wrapper; `restore`
does the same with a wrapper it is given, so the generation goes back. The check must refuse both
writes (the `match` takes apart a value that the operations did not make), and `restore` for
being public and taking a value that holds a cell.
-/

namespace ProofsPlanted.RefWrapped

open ProofsPlanted.Cell

/-- A cell kept aside, or nothing. -/
inductive Archived where
  /-- Nothing kept. -/
  | empty
  /-- A kept cell. -/
  | saved (snapshot : Cell)

/-- The cell of the module. -/
private initialize cell : IO.Ref Cell ← IO.mkRef {}

/-- The cell as it was before `act`, through a wrapper. -/
def rollbackWrapped (act : IO Unit) : IO Unit := do
  let entry := Archived.saved (← cell.get)
  act
  cell.modify fun current =>
    match entry with
    | .empty => current
    | .saved previous => previous

/-- The cell put back to the kept cell of `entry`. -/
def restore (entry : Archived) : IO Unit :=
  cell.modify fun current =>
    match entry with
    | .empty => current
    | .saved previous => previous

end ProofsPlanted.RefWrapped
