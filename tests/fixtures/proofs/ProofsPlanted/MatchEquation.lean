/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.Cell

/-!
# Writes through a `match` that names its equation

Planted for the proofs check's self-test: `takeBumped` and `bumpTaken` write the reference through
`match _h : c.take with`, which gives each alternative an equation as an extra argument, and make
the new cell from the pair the operation `Cell.take` gives. The check must pass both.
-/

namespace ProofsPlanted.MatchEquation

open ProofsPlanted.Cell

/-- The cell of the module. -/
private initialize cell : IO.Ref Cell ← IO.mkRef {}

/-- The hits taken, through a `match` with an equation, and the cell in a further generation. -/
def takeBumped : IO Nat :=
  cell.modifyGet fun c => match _h : c.take with | (n, c') => (n, c'.bump)

/-- The cell in two new generations, through a `match` with an equation. -/
def bumpTaken : IO Unit :=
  cell.modify fun c => match _h : c.take with | (_, c') => c'.bump

/-- For every cell `c`, the cell `c.take` gives is `c.bump`. -/
theorem take_snd (c : Cell) : c.take.2 = c.bump := rfl

end ProofsPlanted.MatchEquation
