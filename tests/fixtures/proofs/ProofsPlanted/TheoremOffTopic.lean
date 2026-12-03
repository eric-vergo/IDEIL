/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilProofs.Gui.Caches

/-!
# A theorem of the right name about something else

Planted for the proofs check's self-test: `State.reset` makes a state of the caches, and the
theorem named for it, `IdeilProofs.Gui.Caches.reset_view`, does not mention it or the view. The
check must refuse the theorem.
-/

namespace IdeilGui.CacheState

/-- A state made from `s` with an operation. -/
def State.reset (s : State) : State := s.setIcons false

end IdeilGui.CacheState

namespace IdeilProofs.Gui.Caches

/-- `True`: a statement that is not about `State.reset`. -/
theorem reset_view : True := trivial

end IdeilProofs.Gui.Caches
