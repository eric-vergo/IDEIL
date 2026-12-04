/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.Cell

/-!
# Definitions that make a value holding a state, through a wrapper type

Planted for the proofs check's self-test: `Kept` holds a cell in a field, and its type mentions no
cell. `capture` reads the reference and gives the cell in a `Kept`; `keep` puts any cell in a
`Kept`. Each makes a value that holds a cell and has no theorem, so the check must refuse both.
-/

namespace ProofsPlanted.WrapperMaker

open ProofsPlanted.Cell

/-- A cell kept aside. -/
inductive Kept where
  /-- The kept cell. -/
  | of (snapshot : Cell)

/-- The cell of the module. -/
private initialize cell : IO.Ref Cell ← IO.mkRef {}

/-- The cell, kept aside. -/
def capture : IO Kept := return .of (← cell.get)

/-- `c`, kept aside. -/
def keep (c : Cell) : Kept := .of c

end ProofsPlanted.WrapperMaker
