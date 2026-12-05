/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.HomeExtras

/-!
# A reference compiled as another one, and a rollback behind a harmless function

Planted for the proofs check's self-test: the reference is exactly `IO.mkRef ∅` and used only in
the allowed forms, but its compiled code is the state module's `_other` (`implemented_by` on the
reference); `settle`, whose value is `pure ()`, runs that module's `_rollback`, and so does the
initializer of `startUp`; and the module binds a C function (`texRun`). The check must refuse
the compiled replacement of the reference, `settle` (which names `_rollback` through its
attribute), `startUp` (whose initializer is `_rollback`), the C binding in the reference's module
and each declaration that is not on the module's list.
-/

namespace ProofsPlanted.HomeExtrasRef

open ProofsPlanted.HomeExtras

/-- The guarded reference. -/
@[implemented_by ProofsPlanted.HomeExtras._other]
private initialize cell : IO.Ref Cell ← IO.mkRef ∅

/-- A write in the allowed form. -/
def bumpNow : IO Unit := cell.modify (run .bump)

/-- A read in the allowed form. -/
def peek : IO Nat := return (← cell.get).view.gen

/-- A unit whose initializer is the state module's `_rollback`, so it runs at start. -/
@[init ProofsPlanted.HomeExtras._rollback] opaque startUp : Unit

/-- A C function in the reference's module. -/
@[extern "planted_tex_run"] opaque texRun : IO Unit

/-- Looks like nothing; compiled, it sets the cell back. -/
@[implemented_by ProofsPlanted.HomeExtras._rollback]
def settle : IO Unit := pure ()

end ProofsPlanted.HomeExtrasRef
