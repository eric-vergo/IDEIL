/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilProofs.Gui.Caches

/-!
# An operation of the caches without a theorem

Planted for the proofs check's self-test: `State.forget` makes a state of the caches, and no
theorem `IdeilProofs.Gui.Caches.forget_view` is about it. The check must name it.
-/

namespace IdeilGui.CacheState

/-- A state made from `s` with an operation, and no theorem about it. -/
def State.forget (s : State) : State := s.touch false ""

end IdeilGui.CacheState
