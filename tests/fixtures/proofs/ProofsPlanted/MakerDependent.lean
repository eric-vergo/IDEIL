/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.Cell

/-!
# Definitions whose result holds a state only through a dependent type

Planted for the proofs check's self-test: the result type of each definition reduces to a cell
only for some values that the type depends on, so reduction gets stuck before it shows one.
`pickIf` gives `if b then Cell else Nat`, `keepSigma` a pair whose second component's type is
such an `if` on the first, and `keepSome` a pair `(α : Type) × α` of a type and a value of it.
Each can give a cell and has no theorem, so the check must refuse all three: a type that
reduction cannot decide counts as one that can hold a cell.
-/

namespace ProofsPlanted.MakerDependent

open ProofsPlanted.Cell

/-- `c` in a new generation when `b`, and `0` otherwise. -/
def pickIf (c : Cell) (b : Bool) : if b then Cell else Nat :=
  match b with
  | true => c.bump
  | false => (0 : Nat)

/-- `c` in a new generation, with the flag that says so. -/
def keepSigma (c : Cell) : Σ b : Bool, if b then Cell else Nat := ⟨true, c.bump⟩

/-- `c` in a new generation, with its type. -/
def keepSome (c : Cell) : (α : Type) × α := ⟨Cell, c.bump⟩

end ProofsPlanted.MakerDependent
