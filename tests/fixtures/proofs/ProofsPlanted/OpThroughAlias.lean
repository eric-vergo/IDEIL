/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilProofs.Gui.Caches

/-!
# An operation of the caches typed through an alias

Planted for the proofs check's self-test: `State.forgetAll` makes a state of the caches, but its
type names only the alias `Op`, not the state. No theorem is about it. The check must name it.
-/

namespace IdeilGui.CacheState

/-- A change of the caches' state. -/
abbrev Op := State → State

/-- A state made from each state with an operation, and no theorem about it. -/
def State.forgetAll : Op := fun s => s.touch false ""

end IdeilGui.CacheState
