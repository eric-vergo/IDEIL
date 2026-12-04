/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilProofs.Gui.Caches

/-!
# A theorem about one state

Planted for the proofs check's self-test: the theorem named for `State.forgetK` mentions it and
the view, but is about the empty state only, not about every state. The check must refuse its
form.
-/

namespace IdeilGui.CacheState

/-- A state made from `s` with an operation. -/
def State.forgetK (s : State) : State := s.touch false ""

end IdeilGui.CacheState

namespace IdeilProofs.Gui.Caches

open IdeilGui.CacheState

/-- `(State.forgetK {}).view = ({} : State).view`. -/
theorem forgetK_view : (State.forgetK {}).view = ({} : State).view := rfl

end IdeilProofs.Gui.Caches
