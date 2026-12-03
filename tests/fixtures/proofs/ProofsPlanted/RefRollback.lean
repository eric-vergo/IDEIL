/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.Cell

/-!
# A reference rolled back to an older state

Planted for the proofs check's self-test: `rollback` keeps the cell, runs `act` and writes the
kept cell back with `ST.Ref.modify`; `rollbackBumped` writes back the kept cell after an
operation. Both ignore the cell that they are given. The check must refuse both.
-/

namespace ProofsPlanted.RefRollback

open ProofsPlanted.Cell

/-- The cell of the module. -/
private initialize cell : IO.Ref Cell ← IO.mkRef {}

/-- The cell as it was before `act`. -/
def rollback (act : IO Unit) : IO Unit := do
  let old ← cell.get
  act
  cell.modify fun _ => old

/-- The cell as it was before `act`, in a new generation. -/
def rollbackBumped (act : IO Unit) : IO Unit := do
  let old ← cell.get
  act
  cell.modify fun _ => old.bump

end ProofsPlanted.RefRollback
