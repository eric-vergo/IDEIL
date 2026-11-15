/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.BuildPanel
import Ideil.Term.Width
import Ideil.Core.Text
import Ideil.UI.Layout.Px
import Ideil.UI.Layout.SplitView

/-!
# Layout

Where every pane goes, as rectangles in screen cells. `Layout.compute` is pure geometry over
the preferences, the window size, the number of open documents and the build panel: the
terminal's layout. `Ideil.UI.layout (s : State)` (in `State/Layout.lean`) feeds it the state.
With pixel chrome the cell layout is derived from the panes' points instead
(`Layout/Points.lean`, on the placement code shared here: `Layout.place`, `Layout.belowTop`), and
`Layout.compose` places the cards and the tiles in window points (`PxLayout`).

```
| sidebar | tab bar (only with 2+ documents)            | infoview |
|         | gutter(6) | text ...                        |          |
|         |-- build panel (header + output) ---------------------- |
| message line                                                     |
| status bar                                                       |
```

At 80x24 with one document and the sidebar and infoview off the geometry is
`text = ⟨6, 0, 74, 22⟩`, message row 22, status row 23, which the terminal tests pin.
When space runs out the panes collapse in the order panel (fewer than 12 rows), sidebar
(fewer than 100 columns), infoview (fewer than `infoWidth + 17` columns). The panes that are shown
are laid out by the same split views as the GUI's, in cells (`cellRow`, `cellGroups`,
`cellColumn`; `Ideil/UI/Layout/SplitView.lean`).

## References

* `docs/decisions/WP2-B-layout.md`: the cell layout.
* `docs/decisions/WP5-V3-chrome.md`: the composed pixel layout ("Layout model").
-/

namespace Ideil.UI

-- one truncation rule for labels, rows and names
/-- `t` cut to at most `w` cells; a cut text ends in `…` (which takes the last cell, so width 1
gives `…` alone; compare `UiMetrics.ellipsize`, `Ideil/Core/Text.lean`). -/
def ellipsize (t : String) (w : Nat) : String := Id.run do
  -- one pass over the text's start, ended by the first character past `w` cells, so a row cut from
  -- a very long text reads only what it shows: `kept` is `takeWithin`'s prefix within `w - 1`
  let mut used := 0
  let mut kept : Array Char := #[]
  let mut full := false
  for ch in t.toSlice.chars do
    let cw := Ideil.Term.charWidth ch
    if used + cw > w then
      return if w == 0 then "" else String.ofList kept.toList ++ "…"
    used := used + cw
    if !full && used ≤ w - 1 then kept := kept.push ch else full := true
  return t

/-- Which pane gets the keys. -/
inductive Focus
  /-- The editor (the focused group's active tab). -/
  | editor
  /-- The side bar (the file tree). -/
  | sidebar
  /-- The infoview. -/
  | infoview
  /-- The bottom panel. -/
  | panel deriving Repr, BEq, Inhabited

/-- The VS Code chrome, each part on its own (all off: the plain terminal look; `IdeilGui.run`
turns them on, `IDEIL_CHROME=on|off` forces both shells, `UIConfig.chrome` overrides the shell's
default). The declaration marks in the gutter are not gated. -/
structure ChromePrefs where
  /-- The breadcrumbs row under the tab bar. -/
  breadcrumbs : Bool := false
  /-- A `×` close button on every tab. -/
  tabClose : Bool := false
  /-- Indent guides in the leading blanks. -/
  indentGuides : Bool := false
  /-- The status bar's VS Code items (`statusChrome`: branch, problems, Spaces, UTF-8, …). -/
  statusItems : Bool := false
  /-- The side bar's OUTLINE section. -/
  outlineSection : Bool := false
  /-- The infoview title's pin and pause buttons. -/
  infoButtons : Bool := false
  /-- The panel header's tabs and buttons (` ⤢ ×`, `[+]`, `[⟳]`). -/
  panelButtons : Bool := false
  /-- The GUI scrollbars (a 1-cell track at the right edge of the editor, the tree,
  the infoview and the panel; `Ideil/UI/Scrollbar.lean`). The terminal draws none. -/
  scrollbars : Bool := false
deriving Repr, BEq, Inhabited

/-- Every part on (or off). -/
def ChromePrefs.all (b : Bool) : ChromePrefs :=
  { breadcrumbs := b, tabClose := b, indentGuides := b, statusItems := b, outlineSection := b,
    infoButtons := b, panelButtons := b, scrollbars := b }

/-- The user's pane layout: what is shown and how big, in cells, and (GUI) in points. The UI
config and the session store it. -/
structure LayoutPrefs where
  /-- The side bar is shown. -/
  sidebar : Bool := false
  /-- Includes the sidebar's right border column. -/
  sidebarWidth : Nat := 28
  /-- The goals pane / infoview is shown (`State.showGoals`). -/
  infoview : Bool := false
  /-- Includes the left border column. -/
  infoWidth : Nat := 40
  /-- `none`: the build panel's own rule (a third of the rows, at most 10). -/
  panelRows : Option Nat := none
  /-- The command bar on the top row (GUI on; the terminal with `IDEIL_CHROME=on`). -/
  commandBar : Bool := false
  /-- The bar is dropped in windows narrower than this (the terminal's 100). -/
  commandBarMinCols : Nat := 0
  /-- The VS Code chrome (all off by default). -/
  chrome : ChromePrefs := {}
  /-- The split editor's right group width including its border column (0: half). -/
  splitWidth : Nat := 0
  /-- The tab strip is shown with one document too (the GUI's pixel chrome, VS Code). -/
  tabsAlways : Bool := false
  /-- The pane sizes in points, the GUI's truth: the point layout (`Layout.Points`) lays the
  window out from them, and the cell sizes above are derived (`State.syncPanePts`: a zoom changes
  the cells, not the points; a change of the cells by the reducer's rules sets the points; the
  sizes a layout gave are kept). 0: not known yet. This is the side bar card's width. -/
  sidebarPt : Nat := 0
  /-- The infoview's width in points (its border column included; 0: not known yet). -/
  infoPt : Nat := 0
  /-- The panel card's height in points (its border, the 35 point header and the body; 0: not
  known yet). -/
  panelPt : Nat := 0
  /-- The workspace-trust banner row is shown (under the command bar; `State.trust`). -/
  banner : Bool := false
  /-- The status bar is shown (the `statusBarVisible` setting, VS Code's
  `workbench.statusBar.visible`). The record's default is on, as the test harnesses keep it; a
  launch without the setting hides it (`State.statusBarAtLaunch`). Hidden, its row goes to the
  panes above (the message line takes the last row). -/
  statusBar : Bool := true
  /-- The side bar's OUTLINE section's height in points, its header included, as its sash was
  dragged (VS Code's pane size; the session stores it); 0: the automatic height (one row per
  symbol, at most half the side bar). Kept while the section is folded. -/
  outlinePt : Nat := 0
  /-- The split's right group width in points (its border column included), as last laid out;
  the session stores it. 0: none (even when `splitWidth` is 0). -/
  splitPt : Nat := 0
  /-- The editor groups' saved proportions, `(left, right)` in points as they were when saved (a
  border drag, a session's split); the groups keep this ratio at any window size. `none`: an
  even split. -/
  splitProp : Option (Nat × Nat) := none
deriving Repr, BEq, Inhabited

/-- Every pane's rectangle in cells for one window size and state (`Layout.compute`). A hidden
pane's rectangle is empty. -/
structure Layout where
  /-- The window is too small for any layout; every rectangle is empty and the view says so. -/
  tooSmall : Bool := false
  /-- The command bar (row 0, full width; `h = 0` when off). Every other pane is one
  row lower when it is shown. -/
  commandBar : Rect := {}
  /-- The workspace-trust banner (the row under the command bar, full width; `h = 0` when off).
  Every pane below it is one row lower when it is shown. -/
  banner : Rect := {}
  /-- `w = 0` when hidden; includes its right border column. -/
  sidebar : Rect := {}
  /-- `h = 0` when hidden (one document). -/
  tabBar : Rect := {}
  /-- The breadcrumbs row under the tab bar (`h = 0` when off). -/
  breadcrumbs : Rect := {}
  /-- Line numbers + marker column. -/
  gutter : Rect := {}
  /-- The text area (the focused group's). -/
  text : Rect := {}
  /-- `w = 0` when hidden; `x` is the border column. -/
  infoview : Rect := {}
  /-- `h = 0` when hidden; the first row is the header. -/
  panel : Rect := {}
  /-- The find bar, right above the message line (`h = 0` when closed). -/
  find : Rect := {}
  /-- One row; long messages still wrap upward over `text`. -/
  message : Rect := {}
  /-- The status bar (the last row). -/
  status : Rect := {}
  /-- The split editor's other (not focused) group; the focused group's rectangles
  are `gutter`/`text`/`tabBar`/`breadcrumbs` whichever side it is on. Empty without a split
  (or when the editor is narrower than `splitMinCols`). This is its gutter. -/
  gutter2 : Rect := {}
  /-- The other group's text area. -/
  text2 : Rect := {}
  /-- The other group's tab bar. -/
  tabBar2 : Rect := {}
  /-- The other group's breadcrumbs row. -/
  breadcrumbs2 : Rect := {}
  /-- The column between the groups (`x`), the editor's rows. -/
  splitBorder : Rect := {}
  /-- The regions in window points (GUI with pixel chrome; `none` in the terminal). -/
  px : Option PxLayout := none
  /-- The side bar card's width in points (the point layout's, `Layout.Points`; 0: hidden, or
  no pixel chrome). -/
  sidePt : Nat := 0
  /-- The panel card's height in points (0: hidden, or no pixel chrome). -/
  panelPt : Nat := 0
  /-- The infoview's width in points, its border column included (0: hidden, or no pixel
  chrome): `compose` puts its tile that far from the editor card's right edge, and the cells
  inside take what fits. -/
  infoPt : Nat := 0
  /-- The split's right group in points, its border column included (0: no split): `compose`
  puts the border that far from the groups' right edge. -/
  splitPt : Nat := 0
  /-- The editor part's width in points: the editor card from its left edge to the infoview's
  tile, or to its right edge without an infoview (0: no pixel chrome). -/
  editorPt : Nat := 0
  /-- The editor card's height in points (0: no pixel chrome). -/
  editorHPt : Nat := 0
deriving Repr, BEq, Inhabited

/-- What a cell belongs to, for the mouse (`Layout.hit`). -/
inductive Region
  /-- The side bar. -/
  | sidebar
  /-- The side bar's border column (a drag resizes it). -/
  | sidebarBorder
  /-- The tab bar. -/
  | tabBar
  /-- The gutter (line numbers and marks). -/
  | gutter
  /-- The text area. -/
  | text
  /-- The infoview's border column (a drag resizes it). -/
  | infoBorder
  /-- The infoview. -/
  | infoview
  /-- The panel's header row (a drag resizes the panel). -/
  | panelHeader
  /-- The panel's body. -/
  | panel
  /-- The message line. -/
  | message
  /-- The status bar. -/
  | status
  /-- The find bar. -/
  | findBar
  /-- The command bar. -/
  | commandBar
  /-- The workspace-trust banner. -/
  | banner
  /-- The breadcrumbs row. -/
  | breadcrumbs
  /-- The other editor group's gutter. -/
  | gutter2
  /-- The other editor group's text area. -/
  | text2
  /-- The other editor group's tab bar. -/
  | tabBar2
  /-- The other editor group's breadcrumbs row. -/
  | breadcrumbs2
  /-- The border between the groups. -/
  | splitBorder
deriving Repr, BEq, Inhabited

namespace Layout

/-- Line-number gutter (number + space) for files under 1000 lines. -/
def gutterWidth : Nat := 5
/-- Gutter plus the 1-column diagnostic marker. -/
def gutterCols : Nat := gutterWidth + 1

-- the gutter grows with the line count so 4-digit numbers keep a blank column on their left;
-- under 1000 lines it is 5 (+1 marker), the geometry the terminal tests pin
/-- Number cells + 1 space: the digits of `lineCount` plus one leading blank, at least 5. -/
def gutterWidthFor (lineCount : Nat) : Nat := max gutterWidth ((toString lineCount).length + 2)
/-- `gutterWidthFor` plus the marker column. -/
def gutterColsFor (lineCount : Nat) : Nat := gutterWidthFor lineCount + 1
/-- The sidebar is hidden in narrower windows. -/
def sidebarMinCols : Nat := 100
/-- Text columns the editor keeps next to the infoview (with the default width 40, the infoview
needs 57 columns). -/
def infoReserve : Nat := gutterCols + 11
/-- The narrowest sidebar, in cells. -/
def minSidebarWidth : Nat := 16

/-- The side bar's minimum in the GUI, VS Code's 170 points. -/
def minSidebarPt : Nat := 170

/-- The cells of `minSidebarPt` at a cell `cw` hundredths of a point wide (at least
`minSidebarWidth`). -/
def minSidebarCellsFor (cw : Nat) : Nat :=
  max minSidebarWidth ((minSidebarPt * 100 + max cw 1 - 1) / max cw 1)
/-- The sidebar width actually used: `prefs.sidebarWidth` clamped to `[16, cols / 2]`. -/
def sidebarWidthFor (p : LayoutPrefs) (cols : Nat) : Nat :=
  max minSidebarWidth (min p.sidebarWidth (cols / 2))
/-- The narrowest infoview, in cells. -/
def minInfoWidth : Nat := 20
/-- The split editor needs this many editor columns (without sidebar and infoview). -/
def splitMinCols : Nat := 80
/-- Each group keeps at least this many columns. -/
def splitMinGroup : Nat := 30

/-- Whether the infoview fits next to the editor in `cols` columns. -/
def infoFits (p : LayoutPrefs) (cols : Nat) : Bool := cols ≥ p.infoWidth + infoReserve

/-- The infoview opens by itself only when the editor next to it keeps at least
this many columns (gutter included); F9 still shows it whenever `infoFits`. -/
def autoInfoMinEditor : Nat := 60

/-- Whether the infoview may open by itself: it fits and the editor (and a shown sidebar) keep
`autoInfoMinEditor` columns. -/
def infoAutoFits (p : LayoutPrefs) (cols : Nat) : Bool :=
  infoFits p cols && cols ≥ p.infoWidth + autoInfoMinEditor +
    (if p.sidebar && sidebarMinCols ≤ cols then sidebarWidthFor p cols else 0)

/-- The infoview width an auto-show uses in `cols` columns: the preference when
`infoAutoFits`, else the widest narrower one (down to the default 40) that fits; `none`: none
fits. -/
def autoInfoWidth (p : LayoutPrefs) (cols : Nat) : Option Nat :=
  let lo := min p.infoWidth ({} : LayoutPrefs).infoWidth
  ((List.range (p.infoWidth + 1 - lo)).map (p.infoWidth - ·)).find? fun w =>
    infoAutoFits { p with infoWidth := w } cols

/-- Whether the sidebar fits, given the infoview's width. -/
def sidebarFits (p : LayoutPrefs) (cols infoW : Nat) : Bool :=
  cols ≥ sidebarMinCols && cols ≥ sidebarWidthFor p cols + infoW + gutterCols + 20

/-- The widest infoview a drag or Ctrl-Alt-Left gives in `cols` columns next to
a shown sidebar of `sideW` columns (0: none): the sidebar keeps fitting (`sidebarFits`), else
the editor keeps `infoReserve` columns. -/
def maxInfoWidth (cols sideW : Nat) : Nat :=
  if sideW > 0 then cols - min cols (sideW + gutterCols + 20) else cols - min cols infoReserve

/-- Panel height: hidden below 12 rows; otherwise `panelRows` (at least 2, leaving the editor 3
rows) or a third of the rows, at most 10. -/
def panelHeight (p : LayoutPrefs) (b : BuildPanel) (rows : Nat) : Nat :=
  if !b.visible || rows < 12 then 0 else
  match p.panelRows with
  | none => b.height rows
  | some n => max 2 (min n (rows - 5))

/-- Every rectangle of a `cols × rows` grid whose pane sizes are decided: the side bar `sideW`
columns (0: hidden), the infoview `infoW`, the split's right group `(rw, activeRight)` (its width
with the border column), the tab bar, breadcrumbs, panel and find rows; the gutters are
`gutterCols` and `gutterCols2` wide; the status bar `statusH` rows (1, or 0 when hidden: the
message line is then the last row and the status rectangle empty). The editor takes the columns
between the side bar and the infoview, and the rows the others leave. -/
def place (cols rows sideW infoW : Nat) (split : Option (Nat × Bool))
    (tabH bcH panelH findH gutterCols gutterCols2 : Nat) (statusH : Nat := 1) : Layout :=
  let bottom := 1 + min statusH 1
  let paneH := rows - bottom - findH - panelH
  let ex := sideW
  let ew := cols - sideW - infoW
  let edRows := paneH - tabH - bcH
  let base : Layout := {
    sidebar := if sideW == 0 then {} else ⟨0, 0, sideW, paneH⟩
    tabBar := ⟨ex, 0, ew, tabH⟩
    breadcrumbs := if bcH == 0 then {} else ⟨ex, tabH, ew, 1⟩
    gutter := ⟨ex, tabH + bcH, gutterCols, edRows⟩
    text := ⟨ex + gutterCols, tabH + bcH, ew - gutterCols, edRows⟩
    infoview := if infoW == 0 then {} else ⟨cols - infoW, 0, infoW, paneH⟩
    panel := if panelH == 0 then {} else ⟨ex, rows - bottom - findH - panelH, cols - ex, panelH⟩
    find := if findH == 0 then {} else ⟨0, rows - bottom - findH, cols, findH⟩
    message := ⟨0, rows - bottom, cols, 1⟩
    status := if statusH == 0 then {} else ⟨0, rows - 1, cols, 1⟩ }
  match split with
  | none => base
  | some (rw, activeRight) =>
    -- left group | border column | right group
    let bx := ex + ew - rw
    let side (x w gc : Nat) : Rect × Rect × Rect × Rect :=
      (⟨x, 0, w, tabH⟩, (if bcH == 0 then {} else ⟨x, tabH, w, 1⟩),
       ⟨x, tabH + bcH, gc, edRows⟩, ⟨x + gc, tabH + bcH, w - gc, edRows⟩)
    let ((t1, b1, g1, x1), (t2, b2, g2, x2)) :=
      if activeRight then (side (bx + 1) (rw - 1) gutterCols, side ex (ew - rw) gutterCols2)
      else (side ex (ew - rw) gutterCols, side (bx + 1) (rw - 1) gutterCols2)
    { base with tabBar := t1, breadcrumbs := b1, gutter := g1, text := x1,
                tabBar2 := t2, breadcrumbs2 := b2, gutter2 := g2, text2 := x2,
                splitBorder := ⟨bx, 0, 1, paneH⟩ }

/-! The terminal's split views. The terminal lays its panes out with the GUI's `SplitView`, in
cells: a row (the side bar, the editor, the infoview), the editor groups (proportional) and a
column (the editor over the panel). What differs is the narrow window: the GUI lets the panes run
past the window's edge, where the window clips them; a terminal has no edge to clip at, so it
decides first which panes it shows (the side bar under 100 columns or beside a too narrow editor,
the infoview under `infoWidth + infoReserve` columns, the split under `splitMinCols` editor
columns and the panel under 12 rows are hidden) and lays out only those, the editor giving up what
the others' minimums leave over. -/

/-- The editor columns the terminal keeps beside the infoview: the infoview gives way (down to
`minInfoWidth`) before the editor gets fewer. -/
def editorMinCols : Nat := 30

/-- The terminal's row in cells laid out in `cols` (`SplitView.laidOut`): the side bar fixed at
`sideW` (0: hidden), the editor (High, at least `edMin`) taking what the others leave, the
infoview (Low, at least `minInfoWidth`) at `infoW` (0: hidden), which gives way first when the
editor is at its minimum. Where even the minimums do not fit, the editor has what is left. The
editor's and the infoview's widths. -/
def cellRow (cols sideW edMin infoW : Nat) : Nat × Nat :=
  let ed := max edMin (cols - min cols (sideW + infoW))
  let items := [SplitView.fixedItem sideW (sideW > 0),
    { view := { minimumSize := edMin, priority := .high }, size := ed },
    SplitView.item { minimumSize := minInfoWidth, priority := .low } infoW (infoW > 0)]
  let sv := SplitView.laidOut { items, size := (items.map (·.size)).sum } cols
  let inf := (SplitView.itemAt sv.items 2).size
  (cols - min cols (sideW + inf), inf)

/-- The terminal's editor column in rows: the editor (High, at least `edMin`) over the panel
(Normal, at least 2) at `panelH` (0: hidden), laid out in `h` rows; the panel's height. The panel
is hidden when fewer than 2 rows are left under the editor's minimum. -/
def cellColumn (h edMin panelH : Nat) : Nat :=
  if panelH == 0 || h - min h edMin < 2 then 0 else
  let ed : SplitView.Item :=
    { view := { minimumSize := edMin, priority := .high }, size := max edMin (h - min h panelH) }
  let items := [ed, { view := { minimumSize := 2 }, size := panelH }]
  (SplitView.itemAt (SplitView.laidOut { items, size := (items.map (·.size)).sum } h).items 1).size

/-- The right editor group's width in cells (its border column included) in an editor `ew` wide,
for the preference `want` (0: half): the groups' proportional split view (each group at least
`splitMinGroup`) with the proportions `(ew - want, want)`, laid out in `ew`. -/
def cellGroups (want ew : Nat) : Nat :=
  let g : SplitView.View := { minimumSize := splitMinGroup }
  let (l, r) := if want == 0 then (1, 1) else
    let r := max 1 (min want ew)
    (max 1 (ew - min ew r), r)
  SplitView.sizes (SplitView.laidOut (SplitView.proportionalOf [(g, l), (g, r)]) ew) |>.getD 1 0

/-- The terminal's layout of a `cols × rows` grid. `findRows`: rows of the find bar (0 closed, 1,
or 2 with the replace row); it takes the rows right above the message line, and is dropped when
the editor would keep fewer than 2 rows. First the panes that fit are chosen (the module's
section on the terminal's split views), then the row, the editor groups and the column are laid
out by their split views (`cellRow`, `cellGroups`, `cellColumn`), then `place`. -/
def computeBase (p : LayoutPrefs) (cols rows docCount : Nat) (b : BuildPanel) (findRows : Nat := 0)
    (lineCount : Nat := 0) (split : Option (Nat × Bool) := none) (lineCount2 : Nat := 0) : Layout :=
  let gutterCols := gutterColsFor lineCount
  if rows < 3 || cols < gutterCols + 2 then { tooSmall := true } else
  -- the panes shown: the infoview where it fits, the side bar where it fits beside the infoview
  -- at its width (the terminal hides the side bar rather than narrow it)
  let info0 := if p.infoview && infoFits p cols then max minInfoWidth p.infoWidth else 0
  let sideW := if p.sidebar && sidebarFits p cols info0 then sidebarWidthFor p cols else 0
  -- with the side bar shown the editor keeps the `Layout.gutterCols + 20` that `sidebarFits` asks
  let edMin := if sideW > 0 then Layout.gutterCols + 20 else editorMinCols
  let (ew, infoW) := cellRow cols sideW edMin info0
  -- a split shows both tab bars (dropped below `splitMinCols` editor columns)
  let split := split.filter fun _ => ew ≥ splitMinCols
  let tabH := if docCount > 1 || split.isSome || p.tabsAlways then 1 else 0
  let bottom := if p.statusBar then 2 else 1
  let panelH0 := panelHeight p b rows
  let findH := if rows ≥ bottom + panelH0 + findRows + tabH + 2 then findRows else 0
  -- a panel taller than the room left (the tab bar and 3 editor rows; `⤢` with 2+ tabs) is cut
  -- to that room instead of hidden; hidden only when under 2 rows remain
  let panelH := cellColumn (rows - min rows (bottom + findH)) (tabH + 3) panelH0
  let paneH := rows - bottom - findH - panelH
  -- the breadcrumbs row under the tab bar, when the editor keeps 3 rows
  let bcH := if p.chrome.breadcrumbs && paneH ≥ tabH + 4 then 1 else 0
  place cols rows sideW infoW (split.map fun (want, r) => (cellGroups want ew, r))
    tabH bcH panelH findH gutterCols (gutterColsFor lineCount2) (if p.statusBar then 1 else 0)

/-- `r` one row lower. -/
def _root_.Ideil.UI.Rect.down (r : Rect) : Rect := { r with y := r.y + 1 }

/-- `r` `n` rows lower. -/
def _root_.Ideil.UI.Rect.downBy (r : Rect) (n : Nat) : Rect := { r with y := r.y + n }

/-- Whether the command bar is shown (it needs 8 rows and `commandBarMinCols`). -/
def barShown (p : LayoutPrefs) (cols rows : Nat) : Bool :=
  p.commandBar && cols ≥ p.commandBarMinCols && rows ≥ 8

/-- Whether the trust banner is shown: asked for, and the window keeps 8 rows for the rest. -/
def bannerShown (p : LayoutPrefs) (rows : Nat) : Bool :=
  p.banner && rows ≥ 8 + (if p.commandBar then 1 else 0)

/-- Every rectangle of `l` `n` rows lower (an empty optional one stays empty). -/
def downBy (l : Layout) (n : Nat) : Layout :=
  let opt (r : Rect) : Rect := if r.isEmpty then {} else r.downBy n
  { l with
    sidebar := l.sidebar.downBy n
    tabBar := l.tabBar.downBy n
    breadcrumbs := opt l.breadcrumbs
    gutter := l.gutter.downBy n
    text := l.text.downBy n
    infoview := l.infoview.downBy n
    panel := l.panel.downBy n
    find := l.find.downBy n
    message := l.message.downBy n
    status := opt l.status
    gutter2 := opt l.gutter2
    text2 := opt l.text2
    tabBar2 := opt l.tabBar2
    breadcrumbs2 := opt l.breadcrumbs2
    splitBorder := opt l.splitBorder }

/-- `l` (a layout of the rows under the top rows) below the command bar (`bar`: row 0) and the
trust banner (`ban`: the row under it), each `cols` wide: every rectangle of `l` that many rows
lower. -/
def belowTop (l : Layout) (cols : Nat) (bar ban : Bool) : Layout :=
  let top := (if bar then 1 else 0) + (if ban then 1 else 0)
  { l.downBy top with
    commandBar := if bar then ⟨0, 0, cols, 1⟩ else {}
    banner := if ban then ⟨0, top - 1, cols, 1⟩ else {} }

/-- `computeBase`, with the command bar and the trust banner when shown: the bar on row 0, the
banner under it, and every other rectangle of the shorter layout that many rows lower. -/
def compute (p : LayoutPrefs) (cols rows docCount : Nat) (b : BuildPanel) (findRows : Nat := 0)
    (lineCount : Nat := 0) (split : Option (Nat × Bool) := none) (lineCount2 : Nat := 0) : Layout :=
  let bar := barShown p cols rows
  let ban := bannerShown { p with commandBar := bar } rows
  let top := (if bar then 1 else 0) + (if ban then 1 else 0)
  if top == 0 then
    computeBase p cols rows docCount b findRows lineCount split lineCount2 else
  let l := computeBase p cols (rows - top) docCount b findRows lineCount split lineCount2
  if l.tooSmall then l else l.belowTop cols bar ban

/-- The GUI's wide border hits: the sidebar's border from two cells left of it to one
cell right, the infoview's from one cell left to one right (rows of the pane only). -/
def wideBorder? (l : Layout) (col row : Nat) : Option Region :=
  let s := l.sidebar
  let i := l.infoview
  if !s.isEmpty && s.y ≤ row && row < s.y + s.h && s.x + s.w ≤ col + 2 && col ≤ s.x + s.w then
    some .sidebarBorder
  else if !i.isEmpty && i.y ≤ row && row < i.y + i.h && i.x ≤ col + 1 && col ≤ i.x + 1 then
    some .infoBorder
  else
    -- the split border ±1
    let b := l.splitBorder
    if !b.isEmpty && b.y ≤ row && row < b.y + b.h && b.x ≤ col + 1 && col ≤ b.x + 1 then
      some .splitBorder
    else none

/-- The region under a screen cell. Borders are the sidebar's last column, the infoview's first
column and the panel's first row; with `wide` (the GUI's pointer and presses) the
borders take ±1 cell more (`wideBorder?`). -/
def hit (l : Layout) (col row : Nat) (wide : Bool := false) : Option Region :=
  if l.tooSmall then none
  else if l.commandBar.contains col row then some .commandBar
  else if l.banner.contains col row then some .banner
  else if let some r := (if wide then l.wideBorder? col row else none) then some r
  else if l.status.contains col row then some .status
  else if l.message.contains col row then some .message
  else if l.find.contains col row then some .findBar
  else if l.panel.contains col row then
    some (if row == l.panel.y then .panelHeader else .panel)
  else if l.sidebar.contains col row then
    some (if col + 1 == l.sidebar.x + l.sidebar.w then .sidebarBorder else .sidebar)
  else if l.infoview.contains col row then
    some (if col == l.infoview.x then .infoBorder else .infoview)
  else if l.splitBorder.contains col row then some .splitBorder
  else if l.tabBar.contains col row then some .tabBar
  else if l.breadcrumbs.contains col row then some .breadcrumbs
  else if l.gutter.contains col row then some .gutter
  else if l.text.contains col row then some .text
  else if l.tabBar2.contains col row then some .tabBar2
  else if l.breadcrumbs2.contains col row then some .breadcrumbs2
  else if l.gutter2.contains col row then some .gutter2
  else if l.text2.contains col row then some .text2
  else none

/-- The cards' top edge in points: under the title row (`titled`: the command bar is shown, or
the unified title bar has the traffic lights on it), else the window's margin; and under the
trust banner when `banner`. -/
def cardsTop (titled banner : Bool) : Nat :=
  (if titled then VsM.titleH else VsM.gap) + (if banner then VsM.bannerH else 0)

/-- The top of the status area in a window `winH` high: `VsM.statusAreaH` over the bottom, or
the bottom itself when the status bar is hidden (`status = false`). -/
def statusTopOf (winH : Nat) (status : Bool := true) : Nat :=
  if status then winH - min winH VsM.statusAreaH else winH

/-- The cards' bottom edge in points in a window `winH` high: the margin over the status area
(over the window's bottom when the status bar is hidden, VS Code's floating card margin). -/
def cardsBottom (winH : Nat) (status : Bool := true) : Nat :=
  let statusTop := statusTopOf winH status
  statusTop - min statusTop VsM.gap

/-- The composed layout of `l` in the window `g` (`PxLayout`; the composition is described in
the module's references). The cards take the sizes in points of `l` (`sidePt`, `editorPt`,
`infoPt`, `splitPt`, `editorHPt`, `panelPt`: the point layout's, `Layout.Points`); where those
add up to more than the window, the cards run past its edges and are clipped there, as in VS
Code. -/
def compose (l : Layout) (g : PxGeom) : PxLayout := Id.run do
  let ch := g.cellH
  let W := g.winW
  let H := g.winH
  let cmd := !l.commandBar.isEmpty
  -- under a unified title bar the row is always there (the traffic lights are on it)
  let titled := cmd || g.titleInset > 0
  -- the trust banner right under the title bar, full width; the cards start below it
  let banY := if titled then VsM.titleH else 0
  let banH := if l.banner.isEmpty then 0 else VsM.bannerH
  let top := cardsTop titled (!l.banner.isEmpty)
  let shown := !l.status.isEmpty
  let statusTop := statusTopOf H shown
  let bottom := cardsBottom H shown
  let sideW := l.sidebar.w
  let sw := if sideW > 0 then l.sidePt else 0
  let actRight := VsM.actX + VsM.actW
  let ex := actRight + (if sideW > 0 then sw + VsM.gap else VsM.gap)
  let edX := ex + 1
  let inf := l.infoview
  -- the editor card: the editor part and the infoview beside it
  let ix := ex + l.editorPt
  let right := ix + (if inf.isEmpty then 0 else l.infoPt)
  let rows := if shown then l.status.y + 1 else l.message.y + 1
  let mut rowY : Array (Nat × Nat) := Array.replicate rows (0, 0)
  if cmd then rowY := rowY.set! l.commandBar.y (0, VsM.titleH)
  if banH > 0 then rowY := rowY.set! l.banner.y (banY, banH)
  let tabTop := top + 1
  let mut y := tabTop
  -- the editor column: the tab strip, the breadcrumbs, the text rows
  if l.tabBar.h > 0 then
    rowY := rowY.set! l.tabBar.y (y, VsM.tabH)
    y := y + VsM.tabH
  if !l.breadcrumbs.isEmpty then
    rowY := rowY.set! l.breadcrumbs.y (y, VsM.bcH)
    y := y + VsM.bcH
  let textTop := y
  for i in [0:l.gutter.h] do
    let y0 := textTop + i * ch / 100
    rowY := rowY.set! (l.gutter.y + i) (y0, textTop + (i + 1) * ch / 100 - y0)
  -- the panel card under the editor card: its border, the 35 point header, the body rows
  let pH := l.panel.h
  let edBottom := top + l.editorHPt
  let pTop := if pH > 0 then edBottom + VsM.gap else edBottom
  if pH > 0 then
    rowY := rowY.set! l.panel.y (pTop + 1, VsM.paneTitleH)
    let bTop := pTop + 1 + VsM.paneTitleH
    for i in [0:pH - 1] do
      let y0 := bTop + i * ch / 100
      rowY := rowY.set! (l.panel.y + 1 + i) (y0, bTop + (i + 1) * ch / 100 - y0)
  -- the find and message rows are overlays (no band); the status row is the status area
  for i in [0:l.find.h] do rowY := rowY.set! (l.find.y + i) (edBottom, 0)
  if !l.message.isEmpty then rowY := rowY.set! l.message.y (statusTop, 0)
  if !l.status.isEmpty then rowY := rowY.set! l.status.y (statusTop, H - statusTop)
  let p00 : PxLayout := { geom := g, window := ⟨0, 0, W, H⟩, sideW, edX, textTop, rowY }
  -- the split: the right group `splitPt` from the groups' right edge (the infoview's tile, else
  -- the card's inner edge)
  let p0 := if l.splitBorder.isEmpty || l.splitPt == 0 then p00 else
    let gr := if inf.isEmpty then right - min right 1 else ix
    let room := gr - min gr edX
    let rp := min l.splitPt room
    { p00 with
      splitCol := l.splitBorder.x, splitX := gr - rp, splitRoom := room, splitRightPt := rp,
      splitEnd := if inf.isEmpty then l.message.w else inf.x }
  let x (c : Nat) := p0.colX c
  let mut tiles : Array PxTile := #[]
  -- the side bar has no tile: it is drawn in pixels (`PxSide`)
  -- each editor group: gutter and text together
  -- the hundredths of a point of the editor card's height under `rows` whole rows from `y0` (its
  -- bottom border's point kept): where the row after the last is drawn in part
  let tailOf (y0 rows : Nat) : Nat :=
    let room := (edBottom - min edBottom (y0 + 1)) * 100
    min (room - min room (rows * ch)) (ch - min ch 1)
  let grp (gut txt : Rect) (n : String) : Option PxTile :=
    if gut.isEmpty && txt.isEmpty then none else
    some { src := ⟨gut.x, gut.y, gut.w + txt.w, max gut.h txt.h⟩, x := x gut.x, y := textTop,
           name := n, tail := tailOf textTop (max gut.h txt.h) }
  if let some t := grp l.gutter l.text "editor" then tiles := tiles.push t
  if let some t := grp l.gutter2 l.text2 "editor2" then tiles := tiles.push t
  -- the infoview: its title row in the tab band, the body under it
  if !inf.isEmpty then
    if inf.h > 1 then
      tiles :=
        tiles.push { src := ⟨inf.x, inf.y + 1, inf.w, inf.h - 1⟩, x := ix, y := tabTop + VsM.tabH,
                     name := "infoview", tail := tailOf (tabTop + VsM.tabH) (inf.h - 1) }
  -- the tab strips, the breadcrumbs (`PxTabs`, `PxCrumbs`) and the title bar (`PxTitle`) are
  -- drawn in pixels too; the panel body is a tile
  if pH > 0 then
    let pr := l.panel
    -- the body's text 12 points in from the card's edge (VS Code's terminal and output
    -- views are padded; the panel's cells take what fits, the last column's slack at the right)
    if pH > 1 then
      tiles :=
        tiles.push { src := ⟨pr.x, pr.y + 1, pr.w, pH - 1⟩, x := x pr.x + VsM.panelPad,
                     y := pTop + 1 + VsM.paneTitleH, name := "panel" }
  return { p0 with
    title := if cmd then ⟨0, 0, W, VsM.titleH⟩ else {}
    banner := if banH > 0 then ⟨0, banY, W, banH⟩ else {}
    activity := ⟨VsM.actX, top, VsM.actW, bottom - min bottom top⟩
    sidebar := if sideW > 0 then ⟨actRight, top, sw, bottom - min bottom top⟩ else {}
    editor := ⟨ex, top, right - min right ex, l.editorHPt⟩
    panel := if pH > 0 then ⟨ex, pTop, right - min right ex, l.panelPt⟩ else {}
    -- a hidden status bar: an empty band at the window's bottom (the toasts stand on it)
    status := ⟨0, statusTop, W, H - statusTop⟩
    statusItems := if shown then ⟨0, statusTop + 2, W, VsM.statusItemH⟩ else ⟨0, H, W, 0⟩
    tiles }

/-- The region under a window point (the GUI's pixel chrome): the status area is the
status row, a cell of a tile its region (`hit`), elsewhere the nearest band's cell; `none`
without `px`. -/
def hitPt (l : Layout) (x y : Nat) (wide : Bool := true) : Option Region :=
  match l.px with
  | none => none
  | some p =>
    if p.status.contains x y then (if l.status.isEmpty then none else some .status)
    else match p.cellAt? p.tiles x y with
      | some (c, r) => l.hit c r wide
      | none => none

/-- The side bar's rows in the composed layout: under its 35 point title, as many 22
point rows (VS Code's list rows) as its card holds; the reducer's sidebar rectangle is cut to
them. -/
def sidebarRowsPx (l : Layout) (g : PxGeom) : Nat :=
  let top := cardsTop (!l.commandBar.isEmpty || g.titleInset > 0) (!l.banner.isEmpty)
  let bottom := cardsBottom g.winH (!l.status.isEmpty)
  -- room for two 28 point section headers (the folder's, OUTLINE's; `PxSide.headerH`)
  (bottom - min bottom (top + 2 + VsM.paneTitleH + 12)) / VsM.rowH

/-- `l` with the sidebar's rows fitted to the composed layout (`sidebarRowsPx`) when there is a
window geometry. -/
def pxSidebar (l : Layout) (g? : Option PxGeom) : Layout :=
  match g? with
  | some g =>
    if l.sidebar.isEmpty then l else
    -- the panel spans the editor area only (VS Code's `workbench.panel.alignment`
    -- = center; its cells start right of the side bar), so the side bar's rows run down to the
    -- find / message rows beside it, at any panel height, instead of stopping at the editor's
    let full := (if l.find.isEmpty then l.message.y else l.find.y) -
      min l.sidebar.y (if l.find.isEmpty then l.message.y else l.find.y)
    { l with sidebar := { l.sidebar with h := min (max l.sidebar.h full) (sidebarRowsPx l g) } }
  | none => l

/-- `l` with its pixel regions for the window geometry `g?` (`compose`). -/
def withPx (l : Layout) (g? : Option PxGeom) : Layout :=
  match g? with
  | some g => if l.tooSmall then l else { l with px := some (compose l g) }
  | none => l

/-! The command bar's parts. Row 0: ` ◀ ▶` on the left, the centre box (width
`min 60 (cols / 2)`, centred), the layout glyphs `▯ ▭ ▯` (sidebar, panel, infoview) at
`cols - 6`, `cols - 4`, `cols - 2`. -/

/-- A part of the command bar under the pointer (`barHit?`). -/
inductive BarHit
  /-- The ` ◀` (back). -/
  | back
  /-- The `▶` (forward). -/
  | forward
  /-- The centre box (opens the quick pick). -/
  | centre
  /-- The sidebar glyph `▯`. -/
  | sidebar
  /-- The panel glyph `▭`. -/
  | panel
  /-- The infoview glyph `▯`. -/
  | infoview
  /-- The `≡` button (the menu tree as a two-level context menu). -/
  | menu
deriving Repr, BEq, Inhabited

/-- The column of the bar's `≡` button (after ` ◀ ▶`; its hit takes 5..7). -/
def barMenuCol : Nat := 6

/-- The centre box of the command bar (empty when the bar is off). -/
def barBox (l : Layout) : Rect :=
  let r := l.commandBar
  if r.isEmpty then {} else
  let w := min 60 (r.w / 2)
  ⟨r.x + (r.w - w) / 2, r.y, w, 1⟩

/-- The command bar's centre box `(x, y, w)` as the quick
pick's anchor; `none` when the bar is off (the pick is centred). -/
def barAnchor? (l : Layout) : Option (Nat × Nat × Nat) :=
  let b := l.barBox
  if b.isEmpty then none else some (b.x, b.y, b.w)

/-- Columns of the bar's glyphs: back, forward, sidebar, panel, infoview. -/
def barCols (l : Layout) : Nat × Nat × Nat × Nat × Nat :=
  let w := l.commandBar.w
  (1, 3, w - min w 6, w - min w 4, w - min w 2)

/-- The bar's part under a cell (the arrows and glyphs take a cell on each side). -/
def barHit? (l : Layout) (col row : Nat) : Option BarHit :=
  if !l.commandBar.contains col row then none else
  let (_, _, cs, cp, ci) := l.barCols
  if col ≤ 2 then some .back
  else if col ≤ 4 then some .forward
  else if col ≤ barMenuCol + 1 && col + 1 ≥ barMenuCol && col < l.barBox.x then some .menu
  else if l.barBox.contains col row then some .centre
  else if cs ≤ col + 1 && col ≤ cs then some .sidebar
  else if cp ≤ col + 1 && col ≤ cp then some .panel
  else if ci ≤ col + 1 then some .infoview
  else none

/-! The scrollbar tracks (`Ideil/UI/Scrollbar.lean` does the thumb geometry). -/

/-- The panes that have a scrollbar (the terminal shares the panel's track). -/
inductive ScrollPane
  /-- The focused group's text. -/
  | editor
  /-- The file tree. -/
  | tree
  /-- The infoview's body. -/
  | infoview
  /-- The panel's body. -/
  | panel
  /-- The split's other (unfocused) group's text. -/
  | editor2
deriving Repr, BEq, Inhabited

/-- The 1-cell tracks at the right edge of the editor's text, the tree (the column left of the
sidebar's border), the infoview's body and the panel's body; the empty panes are left out.
`State.scrollTracks` trims the tree's track above the OUTLINE section and the panel's under its
button row. -/
def scrollbars (l : Layout) : Array (ScrollPane × Rect) := Id.run do
  let mut out := #[]
  if !l.text.isEmpty && l.text.w ≥ 2 then
    out :=
      out.push (ScrollPane.editor, (⟨l.text.x + l.text.w - 1, l.text.y, 1, l.text.h⟩ : Rect))
  -- the other group's text too (`text2`)
  if !l.text2.isEmpty && l.text2.w ≥ 2 then
    out :=
      out.push (ScrollPane.editor2, (⟨l.text2.x + l.text2.w - 1, l.text2.y, 1, l.text2.h⟩ : Rect))
  if !l.sidebar.isEmpty && l.sidebar.w ≥ 3 then
    out :=
      out.push (.tree, ⟨l.sidebar.x + l.sidebar.w - 2, l.sidebar.y, 1, l.sidebar.h⟩)
  if !l.infoview.isEmpty && l.infoview.w ≥ 3 && l.infoview.h ≥ 2 then
    out :=
      out.push (.infoview, ⟨l.infoview.x + l.infoview.w - 1, l.infoview.y + 1, 1, l.infoview.h - 1⟩)
  if !l.panel.isEmpty && l.panel.w ≥ 2 && l.panel.h ≥ 2 then
    out := out.push (.panel, ⟨l.panel.x + l.panel.w - 1, l.panel.y + 1, 1, l.panel.h - 1⟩)
  return out

end Layout

end Ideil.UI
