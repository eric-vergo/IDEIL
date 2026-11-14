/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeSlot

/-!
# The theme slot table

Properties of `Ideil.UI.ThemeSlot`'s table, checked over every slot: no slot is filed under a
virtual tab of the theme designer (the palette and the Check page hold no slot of their own), and
every slot whose foreground is drawn on other slots' surfaces names a surface, so the designer's
contrast checks always have a background to measure that foreground against.

## Main statements

* `IdeilProofs.UI.ThemeSlot.tab_not_virtual`: every slot is on a real tab.
* `IdeilProofs.UI.ThemeSlot.surface_of_usesFg`: a foreground drawn on other surfaces has one.
-/

namespace IdeilProofs.UI.ThemeSlot

open Ideil.UI

/-- No slot is filed under a virtual tab of the theme designer (the palette, the Check page). -/
theorem tab_not_virtual (sl : ThemeSlot) : sl.tab.isVirtual = false := by
  cases sl <;> rfl

/-- A slot whose foreground is drawn and whose background is not (it paints text or a mark on
other slots' surfaces) names the surface it is drawn on. -/
theorem surface_of_usesFg (sl : ThemeSlot) (h : sl.paints.usesFg = true)
    (hb : sl.paints.usesBg = false) : sl.surface.isSome = true := by
  revert h hb
  cases sl <;> decide

-- The statements are not vacuous: some slots paint a foreground without a background of their
-- own (evaluated).
#guard ThemeSlot.all.any fun sl => sl.paints.usesFg && !sl.paints.usesBg

end IdeilProofs.UI.ThemeSlot
