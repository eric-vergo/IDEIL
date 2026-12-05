/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.Cell

/-!
# An initializer that hands the fresh reference out

Planted for the proofs check's self-test: the reference's initializer is a `do` block that keeps a
closure resetting the fresh reference in a hook, and passes the reference to a function that keeps
a rollback; neither later call names the reference. The check must refuse the initializer, which
is not exactly `IO.mkRef ∅`.
-/

namespace ProofsPlanted.RefInit

open ProofsPlanted.Cell

/-- A callback. -/
initialize hook : IO.Ref (IO Unit) ← IO.mkRef (pure ())

/-- A second callback. -/
initialize hook2 : IO.Ref (IO Unit) ← IO.mkRef (pure ())

/-- Keeps a closure that puts back what `r` holds now. -/
def register (r : IO.Ref Cell) : IO Unit := do
  let old ← r.get
  hook2.set (r.set old)

/-- The cell of the module. -/
private initialize cell : IO.Ref Cell ← do
  let r ← IO.mkRef ∅
  hook.set (r.set ∅)
  register r
  return r

/-- The cell in a new generation. -/
def bumpNow : IO Unit := cell.modify (run .bump)

/-- Back to the empty cell, without naming the reference. -/
def resetAll : IO Unit := do (← hook.get)

end ProofsPlanted.RefInit
