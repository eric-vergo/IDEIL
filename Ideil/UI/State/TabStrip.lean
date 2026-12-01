/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.State.TabCheck

/-!
# Tab strip metrics

The labels and widths of the tab bar in the two units:

* the cell label (`EditorDoc.tabLabel`, `tabLabelMax`);
* the metrics of the pixel strip (`pxTab*`, `EditorDoc.pxTabName`, `pxTabWidth`, `pxTabRoom`,
  `pxTabScroll`, `fitCells`);
* `tabBarItems`: which tabs a strip of a given width shows, and where.

The cell tab bar, the pixel tabs (`Ideil.UI.PxTabs`) and the tab reducer read them.

## Implementation notes

The pixel strip is measured in points, and the cell strip in cells. With pixel chrome, `tabBarItems`
gives each tab in view the cells of its part in view (rounded down, at least 3). Thus the cell hit
tests and the pixel painter agree on which tab is where. A `PxGeom` cell size is in points × 100.
-/

namespace Ideil.UI

open Ideil.Core

namespace State

/-- Most cells a tab label takes. -/
def tabLabelMax : Nat := 24

/-- The mark of a tab restored from its recovery copy when it has unsaved changes
(`EditorDoc.restored`): `↺`. -/
def _root_.Ideil.UI.EditorDoc.restoredMark (d : EditorDoc) : String :=
  if d.restored.isSome && d.doc.dirty then "↺" else ""

/-- The tab bar label of a document: ` name `, or ` name* ` when it is dirty (` name*↺ ` when it is
restored from its recovery copy). Then comes the `mark` of its check state when one is given
(` name ⊗2 `). A long name is cut with `…`, so that the label takes at most `tabLabelMax` cells. -/
def _root_.Ideil.UI.EditorDoc.tabLabel (d : EditorDoc) (close : Bool := false)
    (mark : String := "") : String :=
  let star := (if d.doc.dirty then "*" else "") ++ d.restoredMark ++
    (if mark.isEmpty then "" else " " ++ mark)
  -- ` name × ` with the close button (`prefs.chrome.tabClose`)
  let x := if close then "× " else ""
  -- a diff tab (`A.lean ⇄ B.lean`) may take up to 40 cells
  let mx := if d.kind.isDiff then 40 else Ideil.UI.State.tabLabelMax
  " " ++ ellipsize d.tabName (mx - 2 - star.length - x.length) ++ star ++ " " ++ x

/-! ### The pixel tab strip's widths (`Ideil/UI/PxTabs.lean` draws it) -/

/-- The tab of VS Code (connected tabs, `sizing-fit`, measured on the reference capture). It has
padding 8, the file icon 16 and 6, the label (13 points, at most `pxTabLabelMax`), and the actions
slot 28. This is the left padding, in points. -/
def pxTabPadL : Nat := 8
/-- The file icon's width in a pixel tab, in points. -/
def pxTabIcon : Nat := 16
/-- The gap between the file icon and the label, in points. -/
def pxTabIconGap : Nat := 6
/-- The actions slot (the close button) at a pixel tab's right, in points. -/
def pxTabActions : Nat := 28
/-- The widest a pixel tab's label gets, in points. -/
def pxTabLabelMax : Nat := 220
/-- The narrowest pixel tab, in points. -/
def pxTabMin : Nat := 80
/-- The group actions (split, more) at the right of each strip: 2 × 26 points and 4. -/
def pxGroupActionsW : Nat := 56

/-- A document's tab label in the pixel strip: its name (a diff tab's `A ⇄ B`), then ` ↺` when
it was restored from its recovery copy (`restoredMark`). -/
def _root_.Ideil.UI.EditorDoc.pxTabName (d : EditorDoc) : String :=
  if d.restoredMark.isEmpty then d.tabName else d.tabName ++ " " ++ d.restoredMark

/-- The natural width in points of a document's pixel tab. -/
def pxTabWidth (m : UiMetrics) (d : EditorDoc) : Nat :=
  max pxTabMin (pxTabPadL + pxTabIcon + pxTabIconGap +
    min pxTabLabelMax (m.widthPt 13 400 d.pxTabName) + pxTabActions)

/-- The room that a pixel tab keeps for its check state (`TabCheck`) after the label, when tabs show
it. It is 6 points and a 16-point codicon, or a count up to `99+`. -/
def pxTabCheckW : Nat := 26

/-- The width in points of the pixel tab of document `i`. It is `pxTabWidth`, plus `pxTabCheckW` for
a Lean file (or a read-only file) when tabs show their check state (`tabChecksShown`). This is for
any state, so that a tab keeps its width as its check continues. -/
def pxTabW (s : State) (i : Nat) : Nat :=
  let d := s.docs.getD i default
  pxTabWidth s.uiMetrics d +
    (if s.tabChecksShown && d.kind == .text && (d.lang.hasEngine || d.readOnly) then pxTabCheckW
      else 0)

/-- Every document's pixel tab width (`pxTabW`), in tab order. -/
def pxTabWs (s : State) : Array Nat := (List.range s.docs.size).toArray.map s.pxTabW

/-- The cells the group actions take. -/
def pxActionCells (g : PxGeom) : Nat := (pxGroupActionsW * 100 + g.cellW - 1) / max g.cellW 1

/-- `l` padded with blanks or cut (with `…`) to exactly `n` cells, its last two cells `× ` when it
had them (the close button's cells). -/
def fitCells (l : String) (n : Nat) : String :=
  let w := Ideil.Term.listWidth l.toList
  if w == n then l else if w < n then
    (if l.endsWith "× " then
       (l.dropEnd 2).toString ++ String.ofList (List.replicate (n - w) ' ') ++ "× "
     else l ++ String.ofList (List.replicate (n - w) ' '))
  else if l.endsWith "× " && n ≥ 3 then ellipsize (l.dropEnd 2).toString (n - 2) ++ "× "
  else ellipsize l n

/-- The room of the pixel strip for tabs in a strip of `w` cells, in points. It is the strip less
the group actions fixed at its right (the tabs are clipped under them). -/
def pxTabRoom (g : PxGeom) (w : Nat) : Nat :=
  w * g.cellW / 100 - min (w * g.cellW / 100) pxGroupActionsW

/-- The scroll (points) of the pixel strip in a room `room` wide. It is the stored offset when the
active tab is the tab that it was set for. The user scrolled, and it is possible that the active tab
is out of view. Else it is the least change of the offset that shows the full active tab (VS Code
reveals the active tab). It is clamped to the overflow of the strip. -/
def pxTabScroll (s : State) (room : Nat) : Nat := Id.run do
  let ws := s.pxTabWs
  let total := ws.foldl (· + ·) 0
  if total ≤ room then return 0
  let (off, a) := match s.tabScrollPx? with | some (o, a) => (o, some a) | none => (0, none)
  let mut off := min off (total - room)
  if a != some s.active then
    let x := (ws.extract 0 (min s.active ws.size)).foldl (· + ·) 0
    let w := ws.getD s.active 0
    if x < off then off := x
    else if x + w > off + room then off := x + w - min (x + w) room
  return min off (total - room)

/-- What the tab bar shows in `w` cells. It tells if tabs are hidden on the left (`‹`) and on the
right (`›`). It gives the visible tabs as (index, x offset, label). The bar scrolls so that the
active tab is always on it. Each marker takes one cell. -/
def tabBarItems (s : State) (w : Nat) : Bool × Bool × Array (Nat × Nat × String) := Id.run do
  let labels := (List.range s.docs.size).toArray.map fun i =>
    (s.docs.getD i default).tabLabel s.prefs.chrome.tabClose
      (if s.pxGeom.isSome then "" else ((s.tabCheckShown? i).map (·.mark)).getD "")
  -- With pixel chrome the strip scrolls by points (`pxTabScroll`): the tabs from the first one in
  -- view, each taking the cells of its part in view (rounded down, at least 3), its label padded
  -- or cut to them; the group actions keep their cells at the right; no `‹ ›`.
  if let some g := s.pxGeom then
    let ws := s.pxTabWs
    let room := pxTabRoom g w
    let off := s.pxTabScroll room
    let wc := w - min w (pxActionCells g)
    let mut x := 0
    let mut cx := 0
    let mut out : Array (Nat × Nat × String) := #[]
    for i in [0:ws.size] do
      let wi := ws[i]!
      if x + wi > off && x < off + room then
        -- the cells of the part in view (a tab cut by either end of the room has fewer)
        let vis := min (x + wi) (off + room) - max x off
        let n := max 3 (vis * 100 / max g.cellW 1)
        if cx + n > wc && !out.isEmpty then break
        out := out.push (i, cx, fitCells (labels.getD i "") n)
        cx := cx + n
      x := x + wi
    return (false, false, out)
  -- the terminal's strip (the pixel strip returned above)
  let ws := labels.map fun l => Ideil.Term.listWidth l.toList
  let n := labels.size
  let total := ws.foldl (· + ·) 0
  let act := min s.active (n - 1)
  let sumW (a b : Nat) : Nat := Id.run do  -- cells of tabs [a, b)
    let mut t := 0
    for i in [a:b] do t := t + ws.getD i 0
    return t
  let mut first := 0
  if total > w then
    -- the first tab such that it, the tabs up to the active one and the markers fit
    while first < act &&
        (if first > 0 then 1 else 0) + sumW first (act + 1) + (if act + 1 < n then 1 else 0) > w do
      first := first + 1
    -- the wheel / `‹ ›` scrolled the strip (while the active tab is the one it was
    -- scrolled for; the active tab may then be out of view)
    if let some (f, a) := s.tabFirst? then
      if a == s.active then first := min f (n - 1)
  let left := first > 0
  let mut x := if left then 1 else 0
  let mut out : Array (Nat × Nat × String) := #[]
  let mut last := first
  for i in [first:n] do
    let wi := ws.getD i 0
    let more := i + 1 < n
    let room := w - (if total > w && more then 1 else 0)
    -- the active tab is always shown (clipped by the bar when even it does not fit)
    if x + wi > room && i != act then break
    out := out.push (i, x, labels.getD i "")
    x := x + wi
    last := i + 1
  return (left, last < n, out)

end State

end Ideil.UI
