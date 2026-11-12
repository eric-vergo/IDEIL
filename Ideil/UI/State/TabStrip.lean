/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.State.Groups

/-!
# Tab strip metrics

The tab bar's labels and widths in both units: the cell label (`EditorDoc.tabLabel`,
`tabLabelMax`), the pixel strip's metrics (`pxTab*`, `EditorDoc.pxTabName`, `pxTabWidth`,
`pxTabRoom`, `pxTabScroll`, `fitCells`) and `tabBarItems`, which tabs a strip of a given width
shows and where. Read by the cell tab bar, the pixel tabs (`Ideil.UI.PxTabs`) and the tab
reducer.
-/

namespace Ideil.UI

open Ideil.Core

namespace State

/-- Most cells a tab label takes (F1b, QA4-02). -/
def tabLabelMax : Nat := 24

/-- Tab bar label of a document: ` name ` or ` name* ` when dirty; a long name is cut with `…`
so the label takes at most `tabLabelMax` cells (F1b, QA4-02). -/
def _root_.Ideil.UI.EditorDoc.tabLabel (d : EditorDoc) (close : Bool := false) : String :=
  let star := if d.doc.dirty then "*" else ""
  -- WP3-U8: ` name × ` with the close button (`prefs.chrome.tabClose`)
  let x := if close then "× " else ""
  -- WP3-U7: a diff tab (`A.lean ⇄ B.lean`) may take up to 40 cells
  let mx := if d.kind.isDiff then 40 else Ideil.UI.State.tabLabelMax
  " " ++ ellipsize d.tabName (mx - 2 - star.length - x.length) ++ star ++ " " ++ x

-- round 5 V3 begin: the pixel tab strip's widths (`Ideil/UI/PxTabs.lean` draws it)
/-- VS Code's tab (connected tabs, `sizing-fit`, measured on the reference capture): padding 8, the
file icon 16 and 6, the label (13 points, at most `pxTabLabelMax`), the actions slot 28. -/
def pxTabPadL : Nat := 8
def pxTabIcon : Nat := 16
def pxTabIconGap : Nat := 6
def pxTabActions : Nat := 28
def pxTabLabelMax : Nat := 220
def pxTabMin : Nat := 80
/-- The group actions (split, more) at the right of each strip: 2 × 26 points and 4. -/
def pxGroupActionsW : Nat := 56

/-- A document's tab label in the pixel strip: its name (a diff tab's `A ⇄ B`). -/
def _root_.Ideil.UI.EditorDoc.pxTabName (d : EditorDoc) : String := d.tabName

/-- The natural width in points of a document's pixel tab. -/
def pxTabWidth (m : UiMetrics) (d : EditorDoc) : Nat :=
  max pxTabMin (pxTabPadL + pxTabIcon + pxTabIconGap + min pxTabLabelMax (m.widthPt 13 400 d.pxTabName) + pxTabActions)

/-- The cells a pixel tab takes (its width rounded up to whole cells). -/
def pxTabCells (m : UiMetrics) (g : PxGeom) (d : EditorDoc) : Nat :=
  (pxTabWidth m d * 100 + g.cellW - 1) / max g.cellW 1

/-- The cells the group actions take. -/
def pxActionCells (g : PxGeom) : Nat := (pxGroupActionsW * 100 + g.cellW - 1) / max g.cellW 1

/-- `l` padded with blanks or cut (with `…`) to exactly `n` cells, its last two cells `× ` when it
had them (the close button's cells). -/
def fitCells (l : String) (n : Nat) : String :=
  let w := Ideil.Term.listWidth l.toList
  if w == n then l else if w < n then
    (if l.endsWith "× " then (l.dropEnd 2).toString ++ String.ofList (List.replicate (n - w) ' ') ++ "× "
     else l ++ String.ofList (List.replicate (n - w) ' '))
  else if l.endsWith "× " && n ≥ 3 then ellipsize (l.dropEnd 2).toString (n - 2) ++ "× " else ellipsize l n
-- round 5 V3 end

/-- Round 5 V5: the pixel strip's room for tabs in a strip of `w` cells (points): the strip less the
group actions pinned at its right (the tabs are clipped under them). -/
def pxTabRoom (g : PxGeom) (w : Nat) : Nat := w * g.cellW / 100 - min (w * g.cellW / 100) pxGroupActionsW

/-- Round 5 V5: the pixel strip's scroll (points) in a room `room` wide: the stored offset while
the active tab is the one it was set for (the user scrolled; the active tab may be out of view),
else the least change of it that shows the active tab whole (VS Code reveals the active tab);
clamped to the strip's overflow. -/
def pxTabScroll (s : State) (room : Nat) : Nat := Id.run do
  let ws := s.docs.map (pxTabWidth s.uiMetrics)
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

/-- F1b (QA4-02): what the tab bar shows in `w` cells: whether tabs are hidden on the left
(`‹`) and on the right (`›`), and the visible tabs as (index, x offset, label). The bar scrolls
so the active tab is always on it; each marker takes one cell. -/
def tabBarItems (s : State) (w : Nat) : Bool × Bool × Array (Nat × Nat × String) := Id.run do
  let labels := s.docs.map (·.tabLabel s.prefs.chrome.tabClose)
  -- round 5 V3: with pixel chrome each tab takes the cells its pixel tab needs (`pxTabCells`), its
  -- label padded / cut to them, and the group actions keep their cells at the right
  -- round 5 V5: the pixel strip scrolls by points (`pxTabScroll`): the tabs from the first one in
  -- view (a cell per point's worth, rounded down, so every tab in view has its cells), no `‹ ›`
  if let some g := s.pxGeom then
    let ws := s.docs.map (pxTabWidth s.uiMetrics)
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
  let (labels, w) := match s.pxGeom with
    | none => (labels, w)
    | some g => ((s.docs.zip labels).map fun (d, l) => fitCells l (pxTabCells s.uiMetrics g d), w - min w (pxActionCells g))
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
    -- round 4 M2: the wheel / `‹ ›` scrolled the strip (while the active tab is the one it was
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
