/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.Cell

/-!
# A write in the allowed form through a lift of the code's own

Planted for the proofs check's self-test: `cell.modify (run op)` and `cell.modifyGet (runGet op)`,
each with an instance of `MonadLiftT (ST IO.RealWorld) IO` of the module's own, which runs the
write twice. The check must refuse both writes: their instance is not the standard one of `IO`.
-/

namespace ProofsPlanted.WriteLift

open ProofsPlanted.Cell

/-- The guarded reference. -/
private initialize cell : IO.Ref Cell ← IO.mkRef ∅

/-- A lift of `ST` into `IO` that runs each action twice. -/
def twiceLift : MonadLiftT (ST IO.RealWorld) IO :=
  ⟨fun x => (liftM x : IO _) *> liftM x⟩

/-- A write in the allowed form, through that lift: the cell bumped twice. -/
def bumpTwice : IO Unit := @ST.Ref.modify IO.RealWorld IO twiceLift Cell cell (run .bump)

/-- A write that gives a value, through that lift. -/
def takeTwice : IO Nat := @ST.Ref.modifyGet IO.RealWorld IO twiceLift Cell Nat cell (runGet .take)

end ProofsPlanted.WriteLift
