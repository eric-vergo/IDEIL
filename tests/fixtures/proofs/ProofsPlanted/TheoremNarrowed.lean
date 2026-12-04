/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilProofs.Gui.Caches

/-!
# Theorems about some calls of an operation only

Planted for the proofs check's self-test: the theorem named for `State.forgetF` holds for one
value of its second argument only, and the theorem named for `State.forgetH` holds under a
hypothesis. Neither covers every call of its operation. The check must refuse both forms.
-/

namespace IdeilGui.CacheState

/-- A state made from `s` with an operation. -/
def State.forgetF (s : State) (b : Bool) : State := s.touch b ""

/-- A state made from `s` with an operation. -/
def State.forgetH (s : State) : State := s.touch false ""

end IdeilGui.CacheState

namespace IdeilProofs.Gui.Caches

open IdeilGui.CacheState

/-- For every state `s`, `(s.forgetF true).view = s.view`. -/
theorem forgetF_view (s : State) : (s.forgetF true).view = s.view := by
  unfold State.forgetF State.touch
  rfl

/-- For every state `s` whose view has generation 0, `s.forgetH.view = s.view`. -/
theorem forgetH_view (s : State) (_h : s.view.gen = 0) : s.forgetH.view = s.view := by
  unfold State.forgetH State.touch
  rfl

end IdeilProofs.Gui.Caches
