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
the same way; and that keeps a second reference to a state of its own, from the empty state. The
check must refuse each.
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

end ProofsPlanted.RefElsewhere
