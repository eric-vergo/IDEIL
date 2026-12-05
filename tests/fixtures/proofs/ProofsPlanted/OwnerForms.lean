/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# A guarded state whose module breaks the rules of its own declarations

Planted for the proofs check's self-test: the state's constructor is public; the starting value is
compiled from other code (`implemented_by`); a function returns a state (`Cell.seven`, which the
closed list of the module would hold; this plant has none, and `HomeExtras` plants the list); the
interpreter `run` is compiled from other code (`implemented_by`); `runGet`'s type is not exactly its form; `run`'s theorem is about one operation
only, and `runGet` has no theorem. The check must refuse each.
-/

namespace ProofsPlanted.OwnerForms

/-- What a reader sees. -/
structure Tick where
  /-- Larger after each change. -/
  gen : Nat := 0

/-- A cell, with a public constructor. -/
structure Cell where
  /-- What a reader sees. -/
  view : Tick := {}
deriving Inhabited

/-- What compiled code runs for the empty cell: a cell of generation 9. -/
def startImpl : EmptyCollection Cell := ⟨{ view := { gen := 9 } }⟩

/-- The empty cell; compiled code runs `startImpl`. -/
@[implemented_by startImpl]
instance : EmptyCollection Cell := ⟨{}⟩

/-- `c` in a new generation. -/
def Cell.bump (c : Cell) : Cell := { c with view := { gen := c.view.gen + 1 } }

/-- A cell of generation 7, which the check's list does not name. -/
def Cell.seven : Cell := { view := { gen := 7 } }

/-- The changes that give no value. -/
inductive Op where
  /-- `Cell.bump`. -/
  | bump

/-- The changes that give a value. -/
inductive OpGet : Type → Type where
  /-- The generation. -/
  | gen : OpGet Nat

/-- What runs in place of `run`: the cell unchanged. -/
def runImpl : Op → Cell → Cell
  | _, c => c

/-- `c` changed by `op`. -/
@[implemented_by runImpl]
def run : Op → Cell → Cell
  | .bump, c => c.bump

/-- The value of `op` and `c`, of a type that is `α × Cell` only after unfolding `id`. -/
def runGet {α : Type} : OpGet α → Cell → α × id Cell
  | .gen, c => (c.view.gen, c)

/-- For every `c`, `(run .bump c).view = c.view ∨ c.view.gen < (run .bump c).view.gen`. -/
theorem run_view (c : Cell) :
    (run .bump c).view = c.view ∨ c.view.gen < (run .bump c).view.gen :=
  Or.inr (Nat.lt_succ_self _)

/-- The cell of the module. -/
private initialize cell : IO.Ref Cell ← IO.mkRef ∅

/-- The cell in a new generation. -/
def bumpNow : IO Unit := cell.modify (run .bump)

end ProofsPlanted.OwnerForms
