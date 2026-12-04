/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# A guarded type and its reference, written only with its operations

Planted for the proofs check's self-test: `Cell` changes only through its operations, each with
its theorem in one of the two forms, and the reference `cell` is read, and written only with the
operations: directly, through a projection of a pair, a `match` on an operation's result, an
`if` and left folds (as `IdeilGui.Caches.touchDrawn` folds `State.touch`). The check must
pass it. The other planted modules of the reference check (`RefSet`, `RefRollback`,
`RefDefault`, `RefSetRaw`, `RefUnlisted`, `RefPassed`, `RefStartValue`, `RefBranches`,
`RefWrapped`, `RefWrappedNested`, `WrapperMaker`) import it, and each holds a reference of its
own with faulty uses.
-/

namespace ProofsPlanted.Cell

/-- What a reader sees of a cell. -/
structure Tick where
  /-- Larger after each change. -/
  gen : Nat := 0

/-- A cell. Its constructor is private. -/
structure Cell where
  private mk ::
  /-- What a reader sees. -/
  view : Tick := {}
  /-- A count that the view does not show. -/
  hits : Nat := 0
deriving Inhabited

/-- The empty cell. -/
instance : EmptyCollection Cell := ⟨{}⟩

/-- `c` in a new generation. -/
def Cell.bump (c : Cell) : Cell := { c with view := { gen := c.view.gen + 1 } }

/-- `c` with `k` more hits. The view does not change. -/
def Cell.hit (c : Cell) (k : Nat) : Cell := { c with hits := c.hits + k }

/-- The hits of `c`, and `c` in a new generation. -/
def Cell.take (c : Cell) : Nat × Cell := (c.hits, c.bump)

/-- For every cell `c`, `c.bump.view = c.view` or `c.view.gen < c.bump.view.gen`. -/
theorem bump_cell (c : Cell) : c.bump.view = c.view ∨ c.view.gen < c.bump.view.gen :=
  Or.inr (Nat.lt_succ_self _)

/-- For every cell `c` and count `k`, `(c.hit k).view = c.view`. -/
theorem hit_cell (c : Cell) (k : Nat) : (c.hit k).view = c.view := rfl

/-- For every cell `c`, `c.take.2.view = c.view` or `c.view.gen < c.take.2.view.gen`. -/
theorem take_cell (c : Cell) : c.take.2.view = c.view ∨ c.view.gen < c.take.2.view.gen :=
  Or.inr (Nat.lt_succ_self _)

/-- The cell of the module. -/
private initialize cell : IO.Ref Cell ← IO.mkRef ∅

/-- The generation of the cell. -/
def peek : IO Nat := return (← cell.get).view.gen

/-- The cell in a new generation. -/
def bumpNow : IO Unit := cell.modify (·.bump)

/-- The hits `ks` added, one at a time. -/
def hitAll (ks : Array Nat) : IO Unit := cell.modify fun c => ks.foldl (fun c k => c.hit k) c

/-- The hits of the pairs `ps` added, one at a time, through a pattern. -/
def hitPairs (ps : List (Bool × Nat)) : IO Unit :=
  cell.modify fun c => ps.foldl (fun c (_, k) => c.hit k) c

/-- The hits taken. -/
def takeNow : IO Nat := cell.modifyGet (·.take)

/-- The hits taken, through a `match` on the pair, and the cell in a further generation. -/
def takeMatched : IO Nat := cell.modifyGet fun c => let (n, c) := c.take; (n, c.bump)

/-- The cell in a new generation when `b`. -/
def bumpIf (b : Bool) : IO Unit := cell.modify fun c => if b then c.bump else c

end ProofsPlanted.Cell
