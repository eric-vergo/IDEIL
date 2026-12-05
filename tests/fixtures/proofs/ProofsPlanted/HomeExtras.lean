/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# A guarded state's module with declarations that are not on its list

Planted for the proofs check's self-test: the module of a guarded state in the form of
`ProofsPlanted.Cell`, with a second reference of the state (`_other`) and a function that sets it
back (`_rollback`), both named like internal declarations, a function whose compiled code is an
`unsafe` cast (`Cell.wipe`). `ProofsPlanted.HomeExtrasRef` compiles the guarded reference as
`_other` and runs `_rollback` behind a harmless function. The check must refuse each declaration
that is not on the module's list, the `unsafe` declaration and the compiled replacement.
-/

namespace ProofsPlanted.HomeExtras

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

/-- A second reference of a cell, private to this module by its name. -/
initialize _other : IO.Ref Cell ← IO.mkRef ∅

/-- The second reference set back to the empty cell. -/
def _rollback : IO Unit := _other.set ∅

/-- The compiled code of `Cell.wipe`: a cell cast from `()`. -/
unsafe def _wipeImpl (c : Cell) : Cell := if c.hits = 0 then c else unsafeCast ()

/-- `c` to the kernel; compiled, a forged cell. -/
@[implemented_by _wipeImpl] def Cell.wipe (c : Cell) : Cell := c

end ProofsPlanted.HomeExtras
