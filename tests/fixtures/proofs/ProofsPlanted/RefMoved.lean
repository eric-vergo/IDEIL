/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean
import ProofsPlanted.Cell

/-!
# A constant with the private name of another module's reference

Planted for the proofs check's self-test: a metaprogram declares, in this module, a constant
whose name is the private name that the reference `cell` would have in `ProofsPlanted.Cell`. The
check is told that the reference belongs to `ProofsPlanted.Cell`, so it must refuse a reference
with that exact name declared in another module.
-/

open Lean Elab Command

/-- Declares `_private.ProofsPlanted.Cell.0.ProofsPlanted.Cell.cell : IO.Ref Cell` here. -/
elab "declare_moved_ref" : command => liftCoreM do
  let n := mkPrivateNameCore `ProofsPlanted.Cell `ProofsPlanted.Cell.cell
  let type := mkApp (mkConst ``IO.Ref) (mkConst ``ProofsPlanted.Cell.Cell)
  addDecl (.axiomDecl { name := n, levelParams := [], type, isUnsafe := false })

declare_moved_ref
