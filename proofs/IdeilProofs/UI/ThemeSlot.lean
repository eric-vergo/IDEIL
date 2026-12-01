/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeSlot

/-!
# The theme slot table

These are properties of the table of `Ideil.UI.ThemeSlot`, checked over each slot:

* No slot is in a virtual tab of the theme designer. The palette and the Check page hold no slot
  of their own.
* Each slot whose foreground is drawn on the surfaces of other slots names a surface. Thus the
  contrast checks of the designer always have a background to measure that foreground against.

## Main statements

* `IdeilProofs.UI.ThemeSlot.tab_not_virtual`: each slot is on a real tab.
* `IdeilProofs.UI.ThemeSlot.surface_of_usesFg`: a foreground drawn on other surfaces names a
  surface.
-/

namespace IdeilProofs.UI.ThemeSlot

open Ideil.UI

/-- No slot is in a virtual tab of the theme designer (the palette, the Check page). -/
theorem tab_not_virtual (sl : ThemeSlot) : sl.tab.isVirtual = false := by
  cases sl <;> rfl

/-- Take a slot whose foreground is drawn and whose background is not drawn. That is, it paints
text or a mark on the surfaces of other slots. This slot names the surface that it is drawn on. -/
theorem surface_of_usesFg (sl : ThemeSlot) (h : sl.paints.usesFg = true)
    (hb : sl.paints.usesBg = false) : sl.surface.isSome = true := by
  revert h hb
  cases sl <;> decide

-- The statements are not vacuous: some slots paint a foreground without a background of their
-- own (evaluated).
#guard ThemeSlot.all.any fun sl => sl.paints.usesFg && !sl.paints.usesBg

end IdeilProofs.UI.ThemeSlot
