/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean
import ProofsPlanted.CellRef

/-!
# The reference and the state's makers named outside their modules

Planted for the proofs check's self-test: a module that names the private reference of
`ProofsPlanted.CellRef` through a metaprogram and writes it, even in an allowed form; that calls
an operation of the state that is not an interpreter; that names the state's private constructor
the same way; that keeps a second reference to a state of its own, from the empty state; that
names the starting value in a `Prop`-valued instance and in a theorem's proof; and that makes a
state whose compiled code is a cast of `()`. The check must refuse each.
-/

namespace ProofsPlanted.RefElsewhere

open Lean ProofsPlanted.Cell

/-- The private name `n` of module `m`, as Lean forms it. -/
def privateIn (m n : Name) : Name := Name.mkNum (`_private ++ m) 0 ++ n

/-- The private reference of `ProofsPlanted.CellRef`, named past its privacy. -/
elab "cellRef%" : term =>
  return mkConst (privateIn `ProofsPlanted.CellRef `ProofsPlanted.CellRef.cell)

/-- The private constructor of the cell, named past its privacy. -/
elab "cellMk%" : term =>
  return mkConst (privateIn `ProofsPlanted.Cell `ProofsPlanted.Cell.Cell.mk)

/-- The reference of another module, written in an allowed form. -/
def bumpThere : IO Unit := ST.Ref.modify (cellRef% : IO.Ref Cell) (run .bump)

/-- An operation of the state called outside its module. -/
def bumped (c : Cell) : Cell := c.bump

/-- A state made with the private constructor. -/
def made : Cell := cellMk% {} 0

/-- A second reference, from the empty state. -/
initialize second : IO.Ref Cell ← IO.mkRef ∅

/-- A cell exists: a `Prop`-valued instance that names the starting value. -/
instance cellNonempty : Nonempty Cell := ⟨(∅ : Cell)⟩

/-- What compiled code runs for `seed`: a cell forged from nothing. -/
unsafe def seedImpl : Cell := unsafeCast ()

/-- A cell taken from the instance; compiled code runs `seedImpl`. -/
@[implemented_by seedImpl] def seed : Cell := Classical.ofNonempty

/-- A theorem whose proof names the starting value. -/
theorem emptyNamed : True := (fun _ => trivial) (∅ : Cell)

end ProofsPlanted.RefElsewhere
