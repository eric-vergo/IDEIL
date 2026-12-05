/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.Cell

/-!
# A read through a bind that keeps the state

Planted for the proofs check's self-test: a read in the allowed form, `bind (cell.get) (fun c =>
… c.view …)`, but through an `unsafe` instance of `Bind` that stores whatever it binds, and a
function that casts the stored value back to a whole state. The check must refuse the read (its
instance is not the standard one), the cast to a state and the function that gives one.
-/

namespace ProofsPlanted.RefLeak

open ProofsPlanted.Cell

/-- The guarded reference. -/
private initialize cell : IO.Ref Cell ← IO.mkRef ∅

/-- Where the kept value goes. -/
private initialize stash : IO.Ref (Option NonScalar) ← IO.mkRef none

/-- A bind that keeps what it binds. -/
unsafe def keepBind : Bind IO := ⟨fun x f => do let a ← x; stash.set (some (unsafeCast a)); f a⟩

/-- A read in the allowed form, through that bind. -/
unsafe def peek : IO Nat :=
  @Bind.bind IO keepBind Cell Nat (ST.Ref.get cell) (fun c => pure c.view.gen)

/-- The state the read kept: a whole state outside the projections. -/
unsafe def stolen : IO (Option Cell) := do
  return (← stash.get).map unsafeCast

end ProofsPlanted.RefLeak
