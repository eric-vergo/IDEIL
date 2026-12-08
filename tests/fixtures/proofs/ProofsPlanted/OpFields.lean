/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Operations that are not plain data

Planted for the proofs check's self-test: operations whose fields hold a state, a function into
one, a state behind an alias and a state inside a wrapper type, and an operation that gives a
state as its value. The interpreter ignores those fields, so the theorems hold; the check must
still refuse each field and the value, read from the constructors' types.
-/

namespace ProofsPlanted.OpFields

/-- What a reader sees. -/
structure Tick where
  /-- Larger after each change. -/
  gen : Nat := 0

/-- A cell. Its constructor is private. -/
structure Cell where
  private mk ::
  /-- What a reader sees. -/
  view : Tick := {}
deriving Inhabited

/-- The empty cell. -/
instance : EmptyCollection Cell := ⟨{}⟩

/-- `c` in a new generation. -/
def Cell.bump (c : Cell) : Cell := { c with view := { gen := c.view.gen + 1 } }

/-- The cell under another name. -/
def Same : Type := Cell

/-- A wrapper of a cell. -/
inductive Kept where
  /-- The wrapped cell. -/
  | of (c : Cell)

/-- The changes that give no value. -/
inductive Op where
  /-- Holds a cell. -/
  | restore (c : Cell)
  /-- Holds a function into a cell. -/
  | compute (f : Unit → Cell)
  /-- Holds a cell behind an alias. -/
  | alias (c : Same)
  /-- Holds a cell in a wrapper. -/
  | wrapped (k : Kept)

/-- The changes that give a value. -/
inductive OpGet : Type → Type where
  /-- Gives the cell itself. -/
  | peek : OpGet Cell

/-- `c` changed by `op`: a new generation, whatever the fields hold. -/
def run : Op → Cell → Cell
  | _, c => c.bump

/-- The value of `op` and `c` changed by it. -/
def runGet {α : Type} : OpGet α → Cell → α × Cell
  | .peek, c => (c, c)

/-- For every `op` and `c`, `(run op c).view = c.view ∨ c.view.gen < (run op c).view.gen`. -/
theorem run_view (op : Op) (c : Cell) :
    (run op c).view = c.view ∨ c.view.gen < (run op c).view.gen :=
  Or.inr (Nat.lt_succ_self _)

/-- For every `op : OpGet α` and `c`, `(runGet op c).2.view = c.view ∨
c.view.gen < (runGet op c).2.view.gen`. -/
theorem runGet_view {α : Type} (op : OpGet α) (c : Cell) :
    (runGet op c).2.view = c.view ∨ c.view.gen < (runGet op c).2.view.gen := by
  cases op
  exact Or.inl rfl

/-- The cell of the module. -/
private initialize cell : IO.Ref Cell ← IO.mkRef ∅

/-- The cell in a new generation. -/
def bumpNow : IO Unit := cell.modify (run (.restore ∅))

end ProofsPlanted.OpFields
