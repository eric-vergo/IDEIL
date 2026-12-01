/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Layout.Cells

/-!
# The split of the editor in cells

These are properties of `Ideil.UI.Layout.place`. This function places each rectangle of the grid
of the terminal after the pane sizes are decided. The properties are for the editor split into two
groups:

* The left group, the border column and the right group tile the columns of the editor from left
  to right. No column is shared.
* In each group, the gutter and the text area tile the columns of the group, when the gutter fits
  in the group.
* No cell is in the text areas of the two groups. No cell of the text area `text` is on the
  border.

The sizes that `place` gets are hypotheses. The width `rw` of the right group (from `cellGroups`)
is at least the border column and at most the width of the editor.

## Main statements

* `IdeilProofs.UI.Layout.Cells.place_split_columns`: the tab bars of the groups and the border
  tile the columns of the editor.
* `IdeilProofs.UI.Layout.Cells.place_split_gutter`: in each group, the gutter and the text area
  tile the group, when the gutter fits.
* `IdeilProofs.UI.Layout.Cells.place_split_text_disjoint`: no cell is in the two text areas, and
  no cell of `text` is on the border.
-/

namespace IdeilProofs.UI.Layout.Cells

open Ideil.UI Ideil.UI.Layout

/-- Take the split editor (`split = some (rw, activeRight)`), with `1 ≤ rw` and `rw` at most the
width of the editor. The tab bar of the left group starts at the left edge of the editor (after
the side bar). It stops where the one-column border starts. The tab bar of the right group starts
after the border, and it stops at the right edge of the editor (before the infoview). The active
group is `tabBar`, and the other group is `tabBar2`. Thus `activeRight` sets which one is on the
left. -/
theorem place_split_columns (cols rows sideW infoW rw tabH bcH panelH findH gc gc2 : Nat)
    (ar : Bool) (h1 : 1 ≤ rw) (h2 : rw ≤ cols - sideW - infoW) :
    let l := place cols rows sideW infoW (some (rw, ar)) tabH bcH panelH findH gc gc2
    let left := if ar then l.tabBar2 else l.tabBar
    let right := if ar then l.tabBar else l.tabBar2
    left.x = sideW ∧ left.x + left.w = l.splitBorder.x ∧ l.splitBorder.w = 1 ∧
      right.x = l.splitBorder.x + 1 ∧ right.x + right.w = sideW + (cols - sideW - infoW) := by
  cases ar <;> simp [place] <;> omega

/-- In each group of the split editor, the gutter starts at the left edge of the group. The text
area starts where the gutter stops. When the gutter fits in the group, the text area stops at the
right edge of the group. The gutter and the text area start on the row below the tab bar and the
breadcrumbs. -/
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

/-- Take the split editor, with `1 ≤ rw` and `rw` at most the width of the editor. Then no cell of
the text area of `text` is in `text2` or on the border column. Thus a press in that text area is
in one group only. -/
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
