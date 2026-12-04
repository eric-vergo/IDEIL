/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilProofs.Gui.Caches

/-!
# Theorems about one state of a pair, or about one state given twice

Planted for the proofs check's self-test: `State.forgetP` gives a pair of states, and the theorem
named for it is about the second only, while a write may keep the first; the theorem named for
`State.forgetD` holds for calls that give the same state twice only. The check must refuse both.
-/

namespace IdeilGui.CacheState

/-- A pair of states made from `s` with an operation. -/
def State.forgetP (s : State) : State × State := (s.touch false "", s)

/-- A state made from `s` with an operation, and the view of `t` named. -/
def State.forgetD (t s : State) : State := s.touch false (toString t.view.gen)

end IdeilGui.CacheState

namespace IdeilProofs.Gui.Caches

open IdeilGui.CacheState

/-- For every state `s`, `s.forgetP.2.view = s.view`. -/
theorem forgetP_view (s : State) : s.forgetP.2.view = s.view := rfl

/-- For every state `s`, `(s.forgetD s).view = s.view`. -/
theorem forgetD_view (s : State) : (s.forgetD s).view = s.view := by
  unfold State.forgetD State.touch
  rfl

end IdeilProofs.Gui.Caches
