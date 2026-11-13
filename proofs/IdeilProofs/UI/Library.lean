/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Library

/-!
# The Library page

Properties of `Ideil.UI.Library.actions`, the buttons of a Library item: only a downloadable item
ever offers **Get** (the button that fetches from the network after the trust prompt).

## Main statements

* `IdeilProofs.UI.Library.actions_get_only`: an item that is not a `get` item never offers Get.
-/

namespace IdeilProofs.UI.Library

open Ideil.UI Ideil.UI.Library

/-- An item that is not a `get` item (an included book, a link, a waiting entry) never offers
**Get**, in any view. The same statement sits beside the definition in `Ideil.UI.Library`; this
copy puts it under the proofs package's axiom check and in the chapter. -/
theorem actions_get_only (v : LibraryView) (it : LibraryItem) (h : it.kind ≠ .get) :
    Action.get ∉ actions v it := by
  unfold actions
  cases hk : it.kind <;> simp_all <;> split <;> simp

end IdeilProofs.UI.Library
