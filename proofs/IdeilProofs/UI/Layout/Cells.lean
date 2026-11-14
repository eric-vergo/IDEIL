/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Layout.Cells

/-!
# The split of the editor in cells

Properties of `Ideil.UI.Layout.place`, which places every rectangle of the terminal's grid once the
pane sizes are decided, for the editor split into two groups: the left group, the border column
and the right group tile the editor's columns from left to right, with no column shared; in each
group the gutter and the text area tile the group's columns; and no cell is in both groups' text
areas, or in a text area and the border.

The sizes `place` is given (the right group's width `rw`, from `cellGroups`) are taken as
hypotheses: at least the border column and at most the editor's width.

## Main statements

* `IdeilProofs.UI.Layout.Cells.place_split_columns`: the groups' tab bars and the border tile the
  editor's columns.
* `IdeilProofs.UI.Layout.Cells.place_split_gutter`: in each group the gutter and the text area
  tile the group.
* `IdeilProofs.UI.Layout.Cells.place_split_text_disjoint`: no cell is in both text areas, or in a
  text area and the border.
-/

namespace IdeilProofs.UI.Layout.Cells

open Ideil.UI Ideil.UI.Layout

/-- With the editor split (`split = some (rw, activeRight)`), the left group's tab bar starts at
the editor's left edge (after the side bar) and ends where the one-column border starts, and the
right group's starts after the border and ends at the editor's right edge (before the infoview).
The active group is `tabBar`, the other `tabBar2`, so which is left depends on `activeRight`. -/
theorem place_split_columns (cols rows sideW infoW rw tabH bcH panelH findH gc gc2 : Nat)
    (ar : Bool) (h1 : 1 ≤ rw) (h2 : rw ≤ cols - sideW - infoW) :
    let l := place cols rows sideW infoW (some (rw, ar)) tabH bcH panelH findH gc gc2
    let left := if ar then l.tabBar2 else l.tabBar
    let right := if ar then l.tabBar else l.tabBar2
    left.x = sideW ∧ left.x + left.w = l.splitBorder.x ∧ l.splitBorder.w = 1 ∧
      right.x = l.splitBorder.x + 1 ∧ right.x + right.w = sideW + (cols - sideW - infoW) := by
  cases ar <;> simp [place] <;> omega

/-- In each group of the split editor, the gutter starts at the group's left edge, the text area
starts where the gutter ends, and when the gutter fits in the group the text area ends at the
group's right edge; both start on the row under the tab bar and the breadcrumbs. -/
theorem place_split_gutter (cols rows sideW infoW rw tabH bcH panelH findH gc gc2 : Nat)
    (ar : Bool) :
    let l := place cols rows sideW infoW (some (rw, ar)) tabH bcH panelH findH gc gc2
    l.gutter.x = l.tabBar.x ∧ l.gutter.x + l.gutter.w = l.text.x ∧
      (l.gutter.w ≤ l.tabBar.w → l.text.x + l.text.w = l.tabBar.x + l.tabBar.w) ∧
      l.gutter2.x = l.tabBar2.x ∧ l.gutter2.x + l.gutter2.w = l.text2.x ∧
      (l.gutter2.w ≤ l.tabBar2.w → l.text2.x + l.text2.w = l.tabBar2.x + l.tabBar2.w) ∧
      l.gutter.y = tabH + bcH ∧ l.text.y = tabH + bcH ∧ l.gutter2.y = tabH + bcH ∧
      l.text2.y = tabH + bcH := by
  cases ar <;> simp [place] <;> omega

/-- No cell is in both groups' text areas, and no cell of a text area is on the border column:
a press in a text area is in one group only. -/
theorem place_split_text_disjoint (cols rows sideW infoW rw tabH bcH panelH findH gc gc2 : Nat)
    (ar : Bool) (h1 : 1 ≤ rw) (h2 : rw ≤ cols - sideW - infoW) (col row : Nat) :
    let l := place cols rows sideW infoW (some (rw, ar)) tabH bcH panelH findH gc gc2
    l.text.contains col row = true →
      l.text2.contains col row = false ∧ l.splitBorder.contains col row = false := by
  cases ar <;> simp [place, Rect.contains] <;> omega

-- The statements are not vacuous: a 120-column grid with a 20-column side bar, split with a
-- right group of 41 columns, has the border at column 79 (evaluated).
#guard
  let l := place 120 40 20 0 (some (41, false)) 1 1 0 0 6 6
  l.tabBar.x == 20 && l.tabBar.w == 59 && l.splitBorder.x == 79 && l.tabBar2.x == 80 &&
    l.tabBar2.w == 40 && l.text.x == 26 && l.text2.x == 86

end IdeilProofs.UI.Layout.Cells
