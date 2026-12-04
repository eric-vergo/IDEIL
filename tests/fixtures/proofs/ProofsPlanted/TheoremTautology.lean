/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilProofs.Gui.Caches

/-!
# A theorem that holds for any operation

Planted for the proofs check's self-test: the theorem named for `State.forgetT` mentions it and
the view, but states that the view after it equals itself, which holds for every operation. The
check must refuse its form.
-/

namespace IdeilGui.CacheState

/-- A state made from `s` with an operation. -/
def State.forgetT (s : State) : State := s.touch false ""

end IdeilGui.CacheState

namespace IdeilProofs.Gui.Caches

open IdeilGui.CacheState

/-- For every state `s`, `s.forgetT.view = s.forgetT.view`. -/
theorem forgetT_view (s : State) : s.forgetT.view = s.forgetT.view := rfl

end IdeilProofs.Gui.Caches
