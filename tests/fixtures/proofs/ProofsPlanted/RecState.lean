/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# A state that holds its predecessor, taken apart by a writer

Planted for the proofs check's self-test: `Hist` keeps the state it came from, and its module
writes the predecessor back with a `match` on the private constructor. Its interpreters and
theorems are as required; the writer is not `run op`, so the check must refuse it.
-/

namespace ProofsPlanted.RecState

/-- What a reader sees. -/
structure Tick where
  /-- Larger after each change. -/
  gen : Nat := 0

/-- A state with its predecessor. -/
inductive Hist where
  /-- The constructor, private. -/
  | private mk (v : Tick) (prev : Option Hist)

/-- The view. -/
def Hist.view : Hist → Tick
  | .mk v _ => v

/-- The starting state. -/
instance : Inhabited Hist := ⟨.mk {} none⟩

/-- The empty state. -/
instance : EmptyCollection Hist := ⟨.mk {} none⟩

/-- A new generation, remembering `h`. -/
def Hist.bump (h : Hist) : Hist := .mk { gen := h.view.gen + 1 } (some h)

/-- The changes that give no value. -/
inductive Op where
  /-- `Hist.bump`. -/
  | bump

/-- The changes that give a value. -/
inductive OpGet : Type → Type where
  /-- The generation, nothing changed. -/
  | gen : OpGet Nat

/-- `h` changed by `op`. -/
def run : Op → Hist → Hist
  | .bump, h => h.bump

/-- The value of `op` and `h` changed by it. -/
def runGet {α : Type} : OpGet α → Hist → α × Hist
  | .gen, h => (h.view.gen, h)

/-- For every `op` and `h`, `(run op h).view = h.view ∨ h.view.gen < (run op h).view.gen`. -/
theorem run_view (op : Op) (h : Hist) :
    (run op h).view = h.view ∨ h.view.gen < (run op h).view.gen := by
  cases op
  exact Or.inr (Nat.lt_succ_self _)

/-- For every `op : OpGet α` and `h`, `(runGet op h).2.view = h.view ∨
h.view.gen < (runGet op h).2.view.gen`. -/
theorem runGet_view {α : Type} (op : OpGet α) (h : Hist) :
    (runGet op h).2.view = h.view ∨ h.view.gen < (runGet op h).2.view.gen := by
  cases op
  exact Or.inl rfl

/-- The state of the module. -/
private initialize hist : IO.Ref Hist ← IO.mkRef ∅

/-- A new generation. -/
def bumpNow : IO Unit := hist.modify (run .bump)

/-- Back to the previous state: the generation goes down. -/
def undo : IO Unit := hist.modify fun h => match h with
  | .mk _ (some p) => p
  | h => h

end ProofsPlanted.RecState
