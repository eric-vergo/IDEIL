/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Layout.Cells
import Ideil.UI.Layout.SplitView

/-!
# The point-first layout of the GUI

The GUI's panes are laid out in points by `SplitView`, as VS Code's workbench grid lays out its
parts, and the reducer's cell grid is derived from them. Three split views:

* the **root row**, not proportional: the activity bar (fixed), the side bar (Low, at least 170,
  snaps on a sash drag), the gap after it (fixed), the editor part (High, at least its groups'
  minimum), the infoview (Low, at least 170), the window's right margin (fixed);
* the **editor groups**, proportional: the left and the right group (each at least 220) keep the
  ratio they were given at any width;
* the **editor column**, not proportional: the editor card (High, at least 70 high), the gap, the
  panel card (Normal, at least 77).

A window resize goes to the High view first: the editor part takes the whole change while it is
above its minimum, so its left edge, and the text in it, do not move; then the side bar gives way,
then the infoview (Code-OSS visits the Low views in order). Below the sum of the minimums the views
overflow the window and are clipped at its edge, as in VS Code: nothing is hidden by a resize. A
snap (the side bar hidden) happens only on a sash drag far enough below its minimum.

Each split view is rebuilt from the sizes the panes had (`Input`), so the layout is a pure
function of the state's sizes and a window size in points (`panes`), and it can be laid out for
any rectangle. Since the High view is unbounded, rebuilding gives exactly the split view Code-OSS
keeps between layouts: the editor part takes what the others leave, or sits at its minimum with
the content overflowing.

The cells follow (`cells`): a pane's columns are those that fit in its points (the side bar's
rounded: it is drawn in points and has no tile), the remainder is a padding inside the pane; the
rows are those that fit in the editor card and the panel card. `Layout.compose` then places the
cards at the points.

## Main definitions

* `Points.Input`, `Points.Panes`, `Points.Split`: the sizes in, the panes out.
* `Points.row`, `Points.groups`, `Points.column`: the three split views, laid out (`laidOut`).
* `Points.panes`: every pane in points; `Points.cells`: the cell `Layout` of the panes.
* `Points.sideSash`, `Points.infoSash`, `Points.splitSash`: the sash indexes of a drag.

## References

* `Ideil/UI/Layout/SplitView.lean`: the port of Code-OSS `splitview.ts` this module drives, and
  the part table (Code-OSS `layout.ts`, the parts under `src/vs/workbench/browser/parts/`).
* `docs/decisions/WP7-FE8-point-first.md`: points first in the GUI.
* `docs/decisions/WP7-FE9-point-layout.md`: this layout, the overflow rule and the measurements.
-/

namespace Ideil.UI.Layout.Points

open SplitView

/-- The activity bar's view across: from the window's left edge to the bar card's right edge. -/
def actPt : Nat := VsM.actX + VsM.actW

/-- The editor groups as the state has them. -/
inductive Split where
  /-- One group. -/
  | one
  /-- Two groups, half the room each (VS Code's new split). -/
  | even
  /-- Two groups, the right one this many points wide (its border included): a split whose
  proportions are not known yet (a session's, a terminal width), taken at this room. -/
  | right (pt : Nat)
  /-- Two groups with saved proportions `(left, right)`. -/
  | ratio (left right : Nat)
deriving Repr, BEq, Inhabited

/-- What the point layout is laid out from: the window in points, where the cards start and end
vertically, and each pane's size and whether it is shown (a hidden pane's size is the one it
comes back at). -/
structure Input where
  /-- The window's width. -/
  winW : Nat
  /-- The cards' top edge (under the title row, or the margin). -/
  top : Nat
  /-- The cards' bottom edge (over the status area's margin). -/
  bottom : Nat
  /-- The side bar card's width. -/
  side : Nat := 0
  /-- The side bar is shown. -/
  sideShown : Bool := false
  /-- The infoview's width (its border included). -/
  info : Nat := 0
  /-- The infoview is shown. -/
  infoShown : Bool := false
  /-- The editor groups. -/
  split : Split := .one
  /-- The panel card's height. -/
  panel : Nat := 0
  /-- The panel is shown. -/
  panelShown : Bool := false
deriving Repr, BEq, Inhabited

/-- Every pane in points. -/
structure Panes where
  /-- The side bar card's width (0: hidden). -/
  side : Nat := 0
  /-- The editor part: the editor card from its left edge to the infoview (or to its right edge
  without one). -/
  editor : Nat := 0
  /-- The infoview's width, its border included (0: hidden). -/
  info : Nat := 0
  /-- The left group's width (with one group: the whole room). -/
  left : Nat := 0
  /-- The right group's width, its border included (0: one group). -/
  right : Nat := 0
  /-- The editor card's height. -/
  editorH : Nat := 0
  /-- The panel card's height (0: hidden). -/
  panel : Nat := 0
deriving Repr, BEq, Inhabited

/-- The root row's sash after the side bar (a drag resizes the side bar). -/
def sideSash : Nat := 1

/-- The root row's sash after the editor part (a drag resizes the infoview). -/
def infoSash : Nat := 3

/-- The editor groups' sash (between the two groups). -/
def splitSash : Nat := 0

/-- The editor column's sash after the editor card (a drag resizes the panel). -/
def panelSash : Nat := 0

/-- The points of the editor card's borders inside the editor part: its left border, and its
right one when no infoview follows. -/
def borders (infoShown : Bool) : Nat := if infoShown then 1 else 2

/-- The editor part's minimum: its groups' (220 each) and its borders, at least the part's 220. -/
def editorMin (i : Input) : Nat :=
  let groups := if i.split == .one then 1 else 2
  max Part.editorMinW (groups * Part.editorMinW + borders i.infoShown)

/-- A fixed view of `w` points, shown or not (an activity bar, a gap). -/
def fixedItem (w : Nat) (shown : Bool := true) : Item :=
  if shown then { view := Part.activityBar w, size := w }
  else { view := Part.activityBar w, visible := false, cachedSize := some w }

/-- A view of `size` points, or hidden with `size` as the size it comes back at. -/
def item (v : View) (size : Nat) (shown : Bool) : Item :=
  if shown then { view := v, size } else { view := v, visible := false, cachedSize := some size }

/-- The root row as the last layout left it (the editor part takes what the others leave, at
least its minimum), before it is laid out at `i.winW`. -/
def rowOf (i : Input) : SplitView :=
  let sd := if i.sideShown then i.side else 0
  let inf := if i.infoShown then i.info else 0
  let rest := actPt + sd + VsM.gap + inf + VsM.gap
  let edMin := editorMin i
  let ed := max edMin (i.winW - min i.winW rest)
  let items := [fixedItem actPt, item Part.sideBar i.side i.sideShown, fixedItem VsM.gap,
    { view := Part.editorW edMin, size := ed }, item Part.infoview i.info i.infoShown,
    fixedItem VsM.gap]
  { items, size := (items.map (·.size)).sum }

/-- `sv` laid out in a container of `size` (Code-OSS `layout`: no view is hidden; below the
minimums the views overflow). When `sv` is that size already, its views add up to it, each shown
view is within its limits and the saved proportions are the sizes, `SplitView.layout` has nothing
to hand out and clamps nothing, so `sv` is the answer as it stands. That is every layout in which
no pane has to give way, and `layout` is run many times a frame. -/
def laidOut (sv : SplitView) (size : Nat) : SplitView :=
  let within (it : Item) : Bool :=
    !it.visible || (it.view.minimumSize ≤ it.size && it.view.maximumSize.all (it.size ≤ ·))
  let saved := match sv.proportions with
    | none => true
    | some ps => ps == sv.items.map fun it => some it.size
  if sv.size == size && sv.contentSize == size && saved && sv.items.all within then sv
  else sv.layout size

/-- The root row laid out at the window's width. -/
def row (i : Input) : SplitView := laidOut (rowOf i) i.winW

/-- The size of view `k` of `sv`. -/
def sizeAt (sv : SplitView) (k : Nat) : Nat := (itemAt sv.items k).size

/-- The room of the editor groups in an editor part `editor` points wide. -/
def groupRoom (i : Input) (editor : Nat) : Nat := editor - min editor (borders i.infoShown)

/-- The editor groups' split view with saved proportions `(l, r)`, before it is laid out. -/
def groupsOf (l r : Nat) : SplitView :=
  { items := [{ view := Part.editorGroup, size := l }, { view := Part.editorGroup, size := r }],
    size := l + r, proportionalLayout := true, proportions := some [some l, some r] }

/-- The saved proportions of `sp` in a room of `room` points (`none`: one group). -/
def proportionsOf (sp : Split) (room : Nat) : Option (Nat × Nat) :=
  match sp with
  | .one => none
  | .even => some (1, 1)
  | .right pt => let r := max 1 (min pt room); some (max 1 (room - min room r), r)
  | .ratio l r => if l + r == 0 then some (1, 1) else some (l, r)

/-- The editor groups laid out in `room` points (proportional: the saved ratio survives any
size; each group at least 220, overflowing below that). -/
def groups (l r room : Nat) : SplitView := laidOut (groupsOf l r) room

/-- The editor column before it is laid out in `h` points: the editor card takes what the panel
and the gap leave, at least its 70. -/
def columnOf (i : Input) (h : Nat) : SplitView :=
  let rest := if i.panelShown then VsM.gap + i.panel else 0
  let ed := max Part.editorMinH (h - min h rest)
  let items := [{ view := Part.editorH, size := ed }, fixedItem VsM.gap i.panelShown,
    item Part.panel i.panel i.panelShown]
  { items, size := (items.map (·.size)).sum }

/-- The editor column laid out between the cards' top and bottom edges. -/
def column (i : Input) : SplitView :=
  let h := i.bottom - min i.bottom i.top
  laidOut (columnOf i h) h

/-- Every pane in points for the input `i`. -/
def panes (i : Input) : Panes :=
  let r := row i
  let editor := sizeAt r 3
  let room := groupRoom i editor
  let (left, right) := match proportionsOf i.split room with
    | none => (room, 0)
    | some (l, rt) => let g := groups l rt room; (sizeAt g 0, sizeAt g 1)
  let c := column i
  { side := if i.sideShown then sizeAt r 1 else 0, editor, info := if i.infoShown then sizeAt r 4
      else 0, left, right, editorH := sizeAt c 0, panel := if i.panelShown then sizeAt c 2 else 0 }

/-- The cell layout of the panes `pn` (window cell `cw × ch`, hundredths of a point): each pane's
columns are those that fit in its points (the side bar's rounded), the editor's rows those that
fit in its card under the tab strip and the breadcrumbs, the panel's those that fit in its card
under its header; the find bar's rows and the message and status rows are the overlays' and the
status area's. `cmd`: the command bar is on row 0; `ban`: the trust banner is on the row under
it; `split`: two groups, and whether the right one is focused. The sizes in points go with it
for `compose`. -/
def cells (p : LayoutPrefs) (i : Input) (pn : Panes) (cw ch : Nat) (cmd ban : Bool)
    (docCount findRows lineCount : Nat) (split : Option Bool) (lineCount2 : Nat) : Layout :=
  let cw := max cw 1
  let ch := max ch 1
  let sideW := if pn.side > 0 then max 1 ((pn.side * 100 + cw / 2) / cw) else 0
  let infoW := if pn.info > 0 then max 1 (pn.info * 100 / cw) else 0
  let split := split.filter fun _ => pn.right > 0
  let rw := if split.isSome then Layout.splitCellsOf pn.right cw else 0
  let ew := if split.isSome then pn.left * 100 / cw + rw
    else groupRoom i pn.editor * 100 / cw
  let cols := sideW + ew + infoW
  let tabH := if docCount > 1 || split.isSome || p.tabsAlways then 1 else 0
  let edBottom := i.top + pn.editorH
  -- the rows that fit from `y` to the card's bottom edge (its border's point kept)
  let rowsFrom (y : Nat) : Nat := (edBottom - min edBottom (y + 1)) * 100 / ch
  let textTop := i.top + 1 + tabH * VsM.tabH
  let bcH := if p.chrome.breadcrumbs && rowsFrom (textTop + VsM.bcH) ≥ 3 then 1 else 0
  let edRows := rowsFrom (textTop + bcH * VsM.bcH)
  let head := 2 + VsM.paneTitleH
  let panelH := if pn.panel > 0 then 1 + (pn.panel - min pn.panel head) * 100 / ch else 0
  let rows := tabH + bcH + edRows + panelH + findRows + 2
  let l := Layout.place cols rows sideW infoW (split.map fun r => (rw, r)) tabH bcH panelH
    findRows (Layout.gutterColsFor lineCount) (Layout.gutterColsFor lineCount2)
  let l := l.belowTop cols cmd ban
  { l with sidePt := pn.side, infoPt := pn.info, splitPt := if split.isSome then pn.right else 0,
           editorPt := pn.editor, editorHPt := pn.editorH, panelPt := pn.panel }

end Ideil.UI.Layout.Points
