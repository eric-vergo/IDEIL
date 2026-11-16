/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Layout.Cells
import LeanTests.Support.Check

/-!
# The terminal's layout on the split views, in cells

Run from `LeanTests/Gui.lean`'s `main`, beside the split view's own tests
(`docs/decisions/WP7-FE10-terminal-sessions.md`).

1. The three split views in cells give the terminal's rules, over every width and height in a
   range: the infoview gives way (down to 20 columns) before the editor goes under 30, and below
   that the editor has what is left (`Layout.cellRow`); the right editor group is the preference
   clamped to `[30, ew - 30]`, or half the editor (`Layout.cellGroups`); the panel is cut to the
   rows the editor's minimum leaves and hidden under 2 (`Layout.cellColumn`).
2. Through `Layout.compute`: a terminal never lays a pane past its edge (every rectangle inside
   the grid, at every width from 0 to 260 columns, with every pane asked for), and the editor, the
   infoview and the side bar add up to the width.
3. Pinned geometries: the plain 80 × 24 terminal, and the narrow cases a pty test also drives
   (`tests/pty/test_editor.py`, `test_narrow_terminal_panes`).
-/

namespace CellLayoutTests

open Ideil.UI LeanTests.Support

/-- Whether `r` lies inside a `cols × rows` grid (an empty rectangle always does). -/
def inside (r : Rect) (cols rows : Nat) : Bool :=
  r.isEmpty || (r.x + r.w ≤ cols && r.y + r.h ≤ rows)

/-- Every rectangle of `l`. -/
def rects (l : Layout) : List Rect :=
  [l.commandBar, l.banner, l.sidebar, l.tabBar, l.breadcrumbs, l.gutter, l.text, l.infoview,
   l.panel, l.find, l.message, l.status, l.gutter2, l.text2, l.tabBar2, l.breadcrumbs2,
   l.splitBorder]

/-- Part 1: each split view in cells against the rule it stands for. -/
def splitViews (check : Check) : IO Unit := do
  -- the row without a side bar: the infoview `max 20 (min w (cols - 30))`, the editor the rest
  let rowBad := (List.range 200).flatMap fun cols => [20, 23, 40, 55, 90].filterMap fun w =>
    let want := max 20 (min w (cols - min cols 30))
    let (ew, iw) := Layout.cellRow cols 0 Layout.editorMinCols w
    if iw == want && ew == cols - min cols want then none else some (cols, w, ew, iw)
  check "cell layout: the row: the infoview gives way to 20 columns before the editor goes under \
      30; then the editor has what is left" rowBad.isEmpty s!"{rowBad.take 5}"
  -- a side bar that fits is never narrowed, nor the infoview beside it
  let sideBad := (List.range 300).flatMap fun cols => [16, 28, 60].filterMap fun sw =>
    if cols < sw + 40 + 26 then none else
    let (ew, iw) := Layout.cellRow cols sw 26 40
    if iw == 40 && ew == cols - sw - 40 then none else some (cols, sw, ew, iw)
  check "cell layout: the row: beside a side bar that fits, nothing gives way" sideBad.isEmpty
    s!"{sideBad.take 5}"
  -- the groups: the preference clamped to [30, ew - 30], 0 for half
  let grpBad := (List.range' 60 200).flatMap fun ew => [0, 1, 25, 30, 47, 120, 500].filterMap
    fun want =>
      let r := if want == 0 then ew / 2 else max 30 (min want (ew - 30))
      let got := Layout.cellGroups want ew
      if got == r then none else some (ew, want, got)
  check "cell layout: the groups: the right group is the preference within [30, ew - 30], or half"
    grpBad.isEmpty s!"{grpBad.take 5}"
  -- the column: the panel cut to the rows the editor's minimum leaves, hidden under 2
  let colBad := (List.range 60).flatMap fun h => [3, 4].flatMap fun em =>
    [0, 1, 2, 7, 10, 30].filterMap fun ph =>
      let room := h - min h em
      let want := if ph == 0 || room < 2 then 0 else min (max 2 ph) room
      let got := Layout.cellColumn h em ph
      if got == want then none else some (h, em, ph, got)
  check "cell layout: the column: the panel is cut to the room over the editor's minimum, hidden \
      under 2 rows" colBad.isEmpty s!"{colBad.take 5}"

/-- Part 2: whole layouts never run past the grid. -/
def wholeLayouts (check : Check) : IO Unit := do
  let bad := (List.range 261).flatMap fun cols => [3, 12, 24, 40].flatMap fun rows =>
    [none, some (0, false), some (500, true)].flatMap fun sp =>
      [20, 40, 90].filterMap fun iw =>
        let p : LayoutPrefs :=
          { sidebar := true, infoview := true, infoWidth := iw, panelRows := some 30 }
        let l := Layout.compute p cols rows 2 { visible := true } 1 10 sp 10
        let across := l.sidebar.w + l.gutter.w + l.text.w + l.infoview.w +
          (if l.splitBorder.isEmpty then 0 else l.gutter2.w + l.text2.w + 1)
        if l.tooSmall || ((rects l).all (inside · cols rows) && across == cols) then none
        else some (cols, rows, iw, sp)
  check "cell layout: no pane runs past the terminal's edge, and the panes fill its width, at \
      every width from 0 to 260" bad.isEmpty s!"{bad.take 5}"

/-- Part 3: pinned geometries. -/
def pinned (check : Check) : IO Unit := do
  check "cell layout: 80 × 24, one document: text ⟨6, 0, 74, 22⟩, message row 22, status row 23"
    (let l := Layout.compute {} 80 24 1 {}
     l.text == ⟨6, 0, 74, 22⟩ && l.message.y == 22 && l.status.y == 23) ""
  let p : LayoutPrefs := { sidebar := true, infoview := true, sidebarWidth := 28, infoWidth := 40 }
  let w (cols : Nat) : Nat × Nat × Nat :=
    let l := Layout.compute p cols 20 1 {}
    (l.sidebar.w, l.gutter.w + l.text.w, l.infoview.w)
  check "cell layout: side bar 28 and infoview 40 at 120, 99, 60, 57, 56 columns"
    (w 120 == (28, 52, 40) && w 99 == (0, 59, 40) && w 60 == (0, 30, 30) && w 57 == (0, 30, 27) &&
      w 56 == (0, 56, 0)) s!"{[w 120, w 99, w 60, w 57, w 56]}"
  let l45 := Layout.compute { infoview := true, infoWidth := 20 } 45 20 1 {}
  check "cell layout: a 20-column infoview at 45 columns leaves the editor 25 (under its 30)"
    (l45.infoview.w == 20 && l45.gutter.w + l45.text.w == 25) s!"{repr l45.infoview}"

/-- Every check of this module. -/
def run (check : Check) : IO Unit := do
  splitViews check
  wholeLayouts check
  pinned check

end CellLayoutTests
