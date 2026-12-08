/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# A guarded state, its operations as data and their interpreters

Planted for the proofs check's self-test, in the form of `IdeilGui.CacheState`: `Cell` has a
private constructor; `Op` and `OpGet` are its operations, with plain data fields; `run` and
`runGet` carry them out, each with its theorem of the exact statement. The check must pass it.
`ProofsPlanted.CellRef` holds a reference of it written in the three allowed forms; the planted
modules of the reference rules import it.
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

/-- The changes that give no value. -/
inductive Op where
  /-- `Cell.bump`. -/
  | bump
  /-- `Cell.hit`. -/
  | hit (k : Nat)
  /-- `Cell.hit` for each of `ks`, in order. -/
  | hitAll (ks : Array Nat)

/-- The changes that give a value. -/
inductive OpGet : Type → Type where
  /-- `Cell.take`. -/
  | take : OpGet Nat

/-- `c` changed by `op`. -/
def run : Op → Cell → Cell
  | .bump, c => c.bump
  | .hit k, c => c.hit k
  | .hitAll ks, c => ks.foldl (fun c k => c.hit k) c

/-- The value of `op` and `c` changed by it. -/
def runGet {α : Type} : OpGet α → Cell → α × Cell
  | .take, c => c.take

/-- For every `op` and `c`, `(run op c).view = c.view ∨ c.view.gen < (run op c).view.gen`. -/
theorem run_view (op : Op) (c : Cell) :
    (run op c).view = c.view ∨ c.view.gen < (run op c).view.gen := by
  cases op with
  | bump => exact Or.inr (Nat.lt_succ_self _)
  | hit k => exact Or.inl rfl
  | hitAll ks =>
    refine Or.inl ?_
    show (ks.foldl (fun c k => c.hit k) c).view = c.view
    rw [← Array.foldl_toList]
    induction ks.toList generalizing c with
    | nil => rfl
    | cons k ks ih => exact ih (c.hit k)

/-- For every `op : OpGet α` and `c`, `(runGet op c).2.view = c.view ∨
c.view.gen < (runGet op c).2.view.gen`. -/
theorem runGet_view {α : Type} (op : OpGet α) (c : Cell) :
    (runGet op c).2.view = c.view ∨ c.view.gen < (runGet op c).2.view.gen := by
  cases op with
  | take => exact Or.inr (Nat.lt_succ_self _)

end ProofsPlanted.Cell
