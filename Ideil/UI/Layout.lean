import Ideil.UI.BuildPanel
import Ideil.Term.Width

/-!
# Layout

Where every pane goes, as rectangles in screen cells. `Layout.compute` is pure geometry over
the preferences, the window size, the number of open documents and the build panel;
`Ideil.UI.layout (s : State)` (in `State.lean`, which imports this file) feeds it the state.

```
| sidebar | tab bar (only with 2+ documents)            | infoview |
|         | gutter(6) | text ...                        |          |
|         |-- build panel (header + output) ---------------------- |
| message line                                                     |
| status bar                                                       |
```

At 80x24 with one document and the sidebar and infoview off this is today's geometry:
`text = ⟨6, 0, 74, 22⟩`, message row 22, status row 23 (`docs/decisions/WP2-B-layout.md`).
When space runs out the panes collapse in the order panel (fewer than 12 rows), sidebar
(fewer than 100 columns), infoview (fewer than `infoWidth + 17` columns).
-/

namespace Ideil.UI

-- F1b (QA4-02, QA5-03, QA5-12): one truncation rule for labels, rows and names
/-- `t` cut to at most `w` cells; a cut text ends in `…` (which takes the last cell). -/
def ellipsize (t : String) (w : Nat) : String := Id.run do
  if Ideil.Term.listWidth t.toList ≤ w then return t
  if w == 0 then return ""
  let mut out : List Char := []
  let mut used := 0
  for c in t.toList do
    let cw := Ideil.Term.charWidth c
    if used + cw > w - 1 then break
    out := c :: out
    used := used + cw
  return String.ofList out.reverse ++ "…"

structure Rect where
  x : Nat := 0
  y : Nat := 0
  w : Nat := 0
  h : Nat := 0
deriving Repr, BEq, Inhabited

def Rect.isEmpty (r : Rect) : Bool := r.w == 0 || r.h == 0
def Rect.contains (r : Rect) (col row : Nat) : Bool :=
  r.x ≤ col && col < r.x + r.w && r.y ≤ row && row < r.y + r.h

inductive Focus | editor | sidebar | infoview | panel deriving Repr, BEq, Inhabited

/-- WP3-U8: the VS Code chrome, each part on its own (all off: today's look; `IdeilGui.run` turns
them on, `IDEIL_CHROME=on|off` forces both shells, `UIConfig.chrome` overrides the shell's
default). The declaration marks in the gutter are not gated. -/
structure ChromePrefs where
  breadcrumbs : Bool := false
  tabClose : Bool := false
  indentGuides : Bool := false
  statusItems : Bool := false
  outlineSection : Bool := false
  infoButtons : Bool := false
  panelButtons : Bool := false
  /-- Round 4 M2: the GUI scrollbars (a 1-cell track at the right edge of the editor, the tree,
  the infoview and the panel; `Ideil/UI/Scrollbar.lean`). The terminal draws none. -/
  scrollbars : Bool := false
deriving Repr, BEq, Inhabited

/-- WP3-U8: every part on (or off). -/
def ChromePrefs.all (b : Bool) : ChromePrefs :=
  { breadcrumbs := b, tabClose := b, indentGuides := b, statusItems := b, outlineSection := b,
    infoButtons := b, panelButtons := b, scrollbars := b }

structure LayoutPrefs where
  sidebar : Bool := false
  /-- Includes the sidebar's right border column. -/
  sidebarWidth : Nat := 28
  /-- The goals pane / infoview (was `State.showGoals`). -/
  infoview : Bool := false
  /-- Includes the left border column. -/
  infoWidth : Nat := 40
  /-- `none`: the build panel's own rule (a third of the rows, at most 10). -/
  panelRows : Option Nat := none
  /-- WP3-U9: the command bar on the top row (GUI on; the terminal with `IDEIL_CHROME=on`). -/
  commandBar : Bool := false
  /-- WP3-U9: the bar is dropped in windows narrower than this (the terminal's 100). -/
  commandBarMinCols : Nat := 0
  /-- WP3-U8: the VS Code chrome (all off by default). -/
  chrome : ChromePrefs := {}
  /-- Round 4 C4: the split editor's right group width including its border column (0: half). -/
  splitWidth : Nat := 0
  /-- Round 5 V3: the tab strip is shown with one document too (the GUI's pixel chrome, VS Code). -/
  tabsAlways : Bool := false
  /-- Round 5 V5 (VIS-046, the GUI's pixel chrome): the pane sizes in points, the truth the cell
  sizes above follow (`State.syncPanePts`: a zoom changes the cells, not the points; a change of
  the cells by the reducer's rules sets the points); 0: not known yet. `panelPt` is the panel
  card's height (its border, the 35 point header and the body). -/
  sidebarPt : Nat := 0
  infoPt : Nat := 0
  panelPt : Nat := 0
  splitPt : Nat := 0
deriving Repr, BEq, Inhabited

-- round 5 V1 begin: pixel layout (docs/decisions/WP5-V1-pixel-chrome.md)
-- round 5 V3: the composed layout (docs/decisions/WP5-V3-chrome.md)

/-- A rectangle in window points (top-left origin). -/
structure PxRect where
  x : Nat := 0
  y : Nat := 0
  w : Nat := 0
  h : Nat := 0
deriving Repr, BEq, Inhabited

def PxRect.isEmpty (r : PxRect) : Bool := r.w == 0 || r.h == 0
def PxRect.contains (r : PxRect) (x y : Nat) : Bool := r.x ≤ x && x < r.x + r.w && r.y ≤ y && y < r.y + r.h
/-- The centre of a rectangle. -/
def PxRect.centre (r : PxRect) : Nat × Nat := (r.x + r.w / 2, r.y + r.h / 2)

/-- What the GUI shell measures each frame: the window in points, the editor cell in hundredths of
a point (Menlo 12: about 722 × 1800), the DPI scale (percent). `statusH`: V1's status band (kept for
the shell's window sizing; V3's status area is `VsM.statusAreaH`). -/
structure PxGeom where
  winW : Nat
  winH : Nat
  cellW : Nat
  cellH : Nat
  dpi : Nat := 100
  statusH : Nat := 22
  /-- Round 5 V4: the traffic lights' inset at the title row's left (unified title bar; 0: none). -/
  titleInset : Nat := 0
  /-- Round 5 V4: the window is the key window. -/
  focused : Bool := true
  /-- Round 5 V5: the editor font's em in points (Menlo 12; zoom changes it): the pixel popups'
  code is drawn in it (`ChromeOp.text` with `PxHover.mono`). -/
  fontPt : Nat := 12
deriving Repr, BEq, Inhabited

/-! Round 5 V3: VS Code 1.145.2's floating-panels ("modern UI") metrics in points, measured on the
reference capture of this Mac's VS Code (Dark 2026) and read from its workbench CSS / JS
(`docs/decisions/WP5-V3-chrome.md` has the source of each). -/
namespace VsM
/-- The title bar (IDEIL: the command bar row). -/
def titleH : Nat := 32
/-- The floating card margin (`--modern-ui-floating-card-margin`, `spacing.size40`). -/
def gap : Nat := 4
/-- The activity bar card: from x 4, 44 wide (`FLOATING_ACTIVITYBAR_WIDTH` 36 + the 8 lane). -/
def actX : Nat := 4
def actW : Nat := 44
/-- One activity bar action (the measured pitch). -/
def actItemH : Nat := 44
/-- Editor tabs (`EDITOR_TAB_HEIGHT.modernUI`), its bottom border included. -/
def tabH : Nat := 32
/-- Breadcrumbs (`BreadcrumbsControl.HEIGHT`). -/
def bcH : Nat := 22
/-- Pane composite title / header (`TITLE_HEIGHT`, `HEADER_HEIGHT`): the side bar title, the panel header. -/
def paneTitleH : Nat := 35
/-- List and tree rows (`ITEM_HEIGHT`), section headers. -/
def rowH : Nat := 22
/-- Round 5 V6: the panel body's left padding (VS Code's terminal / output views). -/
def panelPad : Nat := 12
/-- The status area at the bottom: 2 top padding, the 22 item band, the floating bottom padding. -/
def statusAreaH : Nat := 28
def statusItemH : Nat := 22
/-- Card corner radius (`cornerRadius.large`) and the small one (`cornerRadius.small`). -/
def radius : Nat := 8
def radiusSmall : Nat := 4
end VsM

namespace PxGeom
/-- Cell columns across the window (V1: the whole width). -/
def cols (g : PxGeom) : Nat := g.winW * 100 / max g.cellW 1
/-- Cell rows above the status band (V1). -/
def gridRows (g : PxGeom) : Nat := (g.winH - min g.winH g.statusH) * 100 / max g.cellH 1
/-- The reducer's rows (V1): the grid rows plus the status row. -/
def rows (g : PxGeom) : Nat := g.gridRows + 1
/-- The window size in points of `cols × gridRows` cells plus the band (V1). -/
def windowFor (g : PxGeom) (cols rows : Nat) : Nat × Nat :=
  ((cols * g.cellW + 99) / 100, ((rows - min rows 1) * g.cellH + 99) / 100 + g.statusH)
/-- Round 5 V3: the most columns the composed layout gives a window `winW` wide (the activity bar,
the gaps and the card borders take `58` points). -/
def composedCols (g : PxGeom) : Nat := (g.winW - min g.winW 58) * 100 / max g.cellW 1
end PxGeom

/-- Round 5 V3: a block of cells of the canvas (the reducer's grid) drawn at a point of the window:
the GUI blits the canvas tile by tile (`c/ideil_gui_tiles.c`). -/
structure PxTile where
  src : Rect
  x : Nat
  y : Nat
  name : String := ""
deriving Repr, BEq, Inhabited

/-- Round 5 V3: every region in window points (`docs/decisions/WP5-V3-chrome.md`, "Layout model").
The reducer's grid stays a uniform cell grid (the canvas); the window is composed of VS Code's
cards: the title bar (the command bar row), the activity bar, the side bar, the editor card (tab
strips, breadcrumbs, the text, the infoview), the panel card, the status area. `rowY` gives every
row of the grid its band in the editor column (`(y, h)`; the find and message rows have none:
they are overlays), `colX` every column its x. The cell regions are `tiles`. -/
structure PxLayout where
  geom : PxGeom
  window : PxRect
  title : PxRect := {}
  activity : PxRect := {}
  sidebar : PxRect := {}
  editor : PxRect := {}
  panel : PxRect := {}
  /-- The status area (VS Code's status bar with its floating paddings). -/
  status : PxRect := {}
  /-- The 22 point band of the status items. -/
  statusItems : PxRect := {}
  sideW : Nat := 0
  edX : Nat := 0
  textTop : Nat := 0
  rowY : Array (Nat × Nat) := #[]
  tiles : Array PxTile := #[]
  /-- Round 5 V3: the grid did not fit; the tiles were cut to their cards. -/
  overflow : Bool := false
  /-- Round 5 V7: a point-exact split: the border column (`0`: none, or placed by cells), its x,
  the two groups' room and the right group's width (its border column included) in points. -/
  splitCol : Nat := 0
  splitX : Nat := 0
  splitRoom : Nat := 0
  splitRightPt : Nat := 0
  /-- Round 5 V7: the column after the right group (the infoview's, else the grid's width). -/
  splitEnd : Nat := 0
deriving Repr, BEq, Inhabited

namespace PxLayout

/-- The x of grid column `c` (the side bar's columns from the activity bar's right edge, the
editor area's from the editor card's inner left edge). -/
def colX (p : PxLayout) (c : Nat) : Nat :=
  let cw := p.geom.cellW
  if c < p.sideW then VsM.actX + VsM.actW + c * cw / 100
  -- round 5 V7: the right group's columns from the split's point
  -- (the border column is the 1 point border: the right group's cells start right after it)
  else if p.splitCol > 0 && c ≥ p.splitCol then (if c == p.splitCol then p.splitX else p.splitX + 1 + (c - p.splitCol - 1) * cw / 100)
  else p.edX + (c - p.sideW) * cw / 100

/-- Round 5 V7: the right group's cells (its border column included) in `pt` points: the border
is one point, the columns after it whole cells. -/
def _root_.Ideil.UI.Layout.splitCellsOf (pt cw : Nat) : Nat := 1 + (pt - min pt 1) * 100 / max cw 1
/-- Round 5 V7: the points `splitCellsOf` gives back `w` cells for (rounded up). -/
def _root_.Ideil.UI.Layout.splitPtOf (w cw : Nat) : Nat := 1 + ((w - min w 1) * cw + 99) / 100

/-- Round 5 V7: the width in points of `w` columns from `c`; a left group's (ending at the split's
border column) reaches the split's point. -/
def spanW (p : PxLayout) (c w : Nat) : Nat :=
  if p.splitCol > 0 && c < p.splitCol && c + w == p.splitCol then p.splitX - min p.splitX (p.colX c)
  else if p.splitCol > 0 && c > p.splitCol && c + w == p.splitEnd then p.splitX + p.splitRightPt - min (p.splitX + p.splitRightPt) (p.colX c)
  else w * p.geom.cellW / 100

/-- The band of row `r` (`(0, 0)` past the grid). -/
def rowBand (p : PxLayout) (r : Nat) : Nat × Nat := p.rowY.getD r (0, 0)

/-- The points of a cell rectangle by the column and row bands (cell edges rounded down, so
neighbours meet). -/
def ofCells (p : PxLayout) (r : Rect) : PxRect :=
  let x0 := p.colX r.x
  let x1 := p.colX (r.x + r.w)
  let (y0, _) := p.rowBand r.y
  let (yl, hl) := p.rowBand (r.y + r.h - min (r.y + r.h) 1)
  ⟨x0, y0, x1 - min x1 x0, yl + hl - min (yl + hl) y0⟩

/-- A tile's rectangle in points. -/
def tileRect (p : PxLayout) (t : PxTile) : PxRect :=
  ⟨t.x, t.y, t.src.w * p.geom.cellW / 100, t.src.h * p.geom.cellH / 100⟩

/-- The point of a cell's top-left corner inside tile `t`. -/
def tilePt (p : PxLayout) (t : PxTile) (col row : Nat) : Nat × Nat :=
  (t.x + (col - min col t.src.x) * p.geom.cellW / 100, t.y + (row - min row t.src.y) * p.geom.cellH / 100)

/-- The last tile of `ts` holding cell (col, row). -/
def tileOf? (ts : Array PxTile) (col row : Nat) : Option PxTile :=
  ts.reverse.find? (·.src.contains col row)

/-- The top-left point of a cell: by its tile, else by the bands. -/
def cellPt (p : PxLayout) (ts : Array PxTile) (col row : Nat) : Nat × Nat :=
  match tileOf? ts col row with
  | some t => p.tilePt t col row
  | none => (p.colX col, (p.rowBand row).1)

/-- The cell under a point by the bands: the column whose x range holds `x` (clamped), the row
whose band holds `y` (the nearest band). -/
def bandCell (p : PxLayout) (x y : Nat) : Nat × Nat := Id.run do
  let cw := max p.geom.cellW 1
  let edgeS := VsM.actX + VsM.actW
  let col := if p.sideW > 0 && x < p.edX - min p.edX VsM.gap then min (p.sideW - 1) ((x - min x edgeS) * 100 / cw)
    else if p.splitCol > 0 && x ≥ p.splitX then (if x == p.splitX then p.splitCol else p.splitCol + 1 + (x - p.splitX - 1) * 100 / cw)  -- round 5 V7
    else p.sideW + (x - min x p.edX) * 100 / cw
  let mut row := 0
  let mut best := 1000000
  for i in [0:p.rowY.size] do
    let (y0, h) := p.rowY[i]!
    if h == 0 then continue
    if y0 ≤ y && y < y0 + h then return (col, i)
    let d := if y < y0 then y0 - y else y - (y0 + h - 1)
    if d < best then best := d; row := i
  return (col, row)

/-- The cell under a point: the topmost tile holding it, else (`strict = false`) by the bands. -/
def cellAt? (p : PxLayout) (ts : Array PxTile) (x y : Nat) (strict : Bool := false) : Option (Nat × Nat) :=
  match ts.reverse.find? (fun t => (p.tileRect t).contains x y) with
  | some t => some (t.src.x + (x - t.x) * 100 / max p.geom.cellW 1, t.src.y + (y - t.y) * 100 / max p.geom.cellH 1)
  | none => if strict then none else some (p.bandCell x y)

/-- Round 5 V1 name: the cell under a point (strict: tiles only). -/
def cellAt (p : PxLayout) (x y : Nat) : Option (Nat × Nat) := p.cellAt? p.tiles x y true

end PxLayout

-- round 5 V1 end

structure Layout where
  tooSmall : Bool := false
  /-- WP3-U9: the command bar (row 0, full width; `h = 0` when off). Every other pane is one
  row lower when it is shown. -/
  commandBar : Rect := {}
  /-- `w = 0` when hidden; includes its right border column. -/
  sidebar : Rect := {}
  /-- `h = 0` when hidden (one document). -/
  tabBar : Rect := {}
  /-- WP3-U8: the breadcrumbs row under the tab bar (`h = 0` when off). -/
  breadcrumbs : Rect := {}
  /-- Line numbers + marker column. -/
  gutter : Rect := {}
  text : Rect := {}
  /-- `w = 0` when hidden; `x` is the border column. -/
  infoview : Rect := {}
  /-- `h = 0` when hidden; the first row is the header. -/
  panel : Rect := {}
  /-- P4: the find bar, right above the message line (`h = 0` when closed). -/
  find : Rect := {}
  /-- One row; long messages still wrap upward over `text` (WP-08). -/
  message : Rect := {}
  status : Rect := {}
  /-- Round 4 C4: the split editor's other (not focused) group; the focused group's rectangles
  are `gutter`/`text`/`tabBar`/`breadcrumbs` whichever side it is on. Empty without a split
  (or when the editor is narrower than `splitMinCols`). -/
  gutter2 : Rect := {}
  text2 : Rect := {}
  tabBar2 : Rect := {}
  breadcrumbs2 : Rect := {}
  /-- The column between the groups (`x`), the editor's rows. -/
  splitBorder : Rect := {}
  /-- Round 5 V1: the regions in window points (GUI with pixel chrome; `none` in the terminal). -/
  px : Option PxLayout := none
  /-- Round 5 V5: the side bar card's width and the panel card's height in points when they are the
  preference's (`LayoutPrefs.sidebarPt` / `panelPt`; 0: from the cells), for `compose`. -/
  sidePt : Nat := 0
  panelPt : Nat := 0
  /-- Round 5 V6: the infoview's width in points (its border column included) when it is the
  preference's (`LayoutPrefs.infoPt`; 0: from the cells): `compose` puts its tile that far from
  the editor card's right edge, the cells inside take what fits. -/
  infoPt : Nat := 0
  /-- Round 5 V7: the split's right group in points (its border column included) when its cells are
  the preference's (`LayoutPrefs.splitPt`), or `splitEven` (no preference: half the groups' room):
  `compose` puts the border at that point. Both unset: by cells. -/
  splitPt : Nat := 0
  splitEven : Bool := false
deriving Repr, BEq, Inhabited

inductive Region
  | sidebar | sidebarBorder | tabBar | gutter | text | infoBorder | infoview
  | panelHeader | panel | message | status
  /-- P4: the find bar. -/
  | findBar
  /-- WP3-U9: the command bar. -/
  | commandBar
  /-- WP3-U8: the breadcrumbs row. -/
  | breadcrumbs
  /-- Round 4 C4: the other editor group's parts and the border between the groups. -/
  | gutter2 | text2 | tabBar2 | breadcrumbs2 | splitBorder
deriving Repr, BEq, Inhabited

namespace Layout

/-- Line-number gutter (number + space) for files under 1000 lines. -/
def gutterWidth : Nat := 5
/-- Gutter plus the 1-column diagnostic marker. -/
def gutterCols : Nat := gutterWidth + 1

-- F1b (QA5-14): the gutter grows with the line count so 4-digit numbers keep a blank column
-- on their left; under 1000 lines it is today's 5 (+1 marker), so the pty geometry is unchanged
/-- Number cells + 1 space: the digits of `lineCount` plus one leading blank, at least 5. -/
def gutterWidthFor (lineCount : Nat) : Nat := max gutterWidth ((toString lineCount).length + 2)
def gutterColsFor (lineCount : Nat) : Nat := gutterWidthFor lineCount + 1
/-- The sidebar is hidden in narrower windows. -/
def sidebarMinCols : Nat := 100
/-- Text columns the editor keeps next to the infoview (today's 57-column rule for width 40). -/
def infoReserve : Nat := gutterCols + 11
def minSidebarWidth : Nat := 16

/-- Round 5 F-3 (FINDINGS-3 V-7): the side bar's minimum in the GUI, VS Code's 170 points. -/
def minSidebarPt : Nat := 170

/-- The cells of `minSidebarPt` at a cell `cw` hundredths of a point wide (at least `minSidebarWidth`). -/
def minSidebarCellsFor (cw : Nat) : Nat := max minSidebarWidth ((minSidebarPt * 100 + max cw 1 - 1) / max cw 1)
/-- P6: the sidebar width actually used: `prefs.sidebarWidth` clamped to `[16, cols / 2]`. -/
def sidebarWidthFor (p : LayoutPrefs) (cols : Nat) : Nat :=
  max minSidebarWidth (min p.sidebarWidth (cols / 2))
def minInfoWidth : Nat := 20
/-- Round 4 C4: the split editor needs this many editor columns (without sidebar and infoview). -/
def splitMinCols : Nat := 80
/-- Round 4 C4: each group keeps at least this many columns. -/
def splitMinGroup : Nat := 30

/-- Round 4 C4: the right group's width (border column included) in an editor `ew` wide for the
preference `want` (0: half), clamped to `[30, ew - 30]`. -/
def splitRightWidth (want ew : Nat) : Nat :=
  if want == 0 then ew / 2 else max splitMinGroup (min want (ew - min ew splitMinGroup))

/-- Whether the infoview fits next to the editor in `cols` columns. -/
def infoFits (p : LayoutPrefs) (cols : Nat) : Bool := cols ≥ p.infoWidth + infoReserve

/-- F1b (QA5-09): the infoview opens by itself only when the editor next to it keeps at least
this many columns (gutter included); F9 still shows it whenever `infoFits`. -/
def autoInfoMinEditor : Nat := 60

def infoAutoFits (p : LayoutPrefs) (cols : Nat) : Bool :=
  infoFits p cols && cols ≥ p.infoWidth + autoInfoMinEditor +
    (if p.sidebar && sidebarMinCols ≤ cols then sidebarWidthFor p cols else 0)

/-- F-1 (QA7-114): the infoview width an auto-show uses in `cols` columns: the preference when
`infoAutoFits`, else the widest narrower one (down to the default 40) that fits; `none`: none fits. -/
def autoInfoWidth (p : LayoutPrefs) (cols : Nat) : Option Nat :=
  let lo := min p.infoWidth ({} : LayoutPrefs).infoWidth
  ((List.range (p.infoWidth + 1 - lo)).map (p.infoWidth - ·)).find? fun w => infoAutoFits { p with infoWidth := w } cols

/-- Whether the sidebar fits, given the infoview's width. -/
def sidebarFits (p : LayoutPrefs) (cols infoW : Nat) : Bool :=
  cols ≥ sidebarMinCols && cols ≥ sidebarWidthFor p cols + infoW + gutterCols + 20

/-- F-4 (QA6-404): the widest infoview a drag or Ctrl-Alt-Left gives in `cols` columns next to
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

/-- `findRows` (P4): rows of the find bar (0 closed, 1, or 2 with the replace row); it takes
the rows right above the message line, and is dropped when the editor would keep fewer than
2 rows. -/
def computeBase (p : LayoutPrefs) (cols rows docCount : Nat) (b : BuildPanel) (findRows : Nat := 0)
    (lineCount : Nat := 0) (split : Option (Nat × Bool) := none) (lineCount2 : Nat := 0) : Layout :=
  let gutterCols := gutterColsFor lineCount  -- F1b (QA5-14)
  if rows < 3 || cols < gutterCols + 2 then { tooSmall := true } else
  -- F-2 (QA6-221): the infoview yields width (down to `minInfoWidth`) before the editor gets
  -- fewer than 30 columns
  let infoW := if p.infoview && infoFits p cols then max minInfoWidth (min p.infoWidth (cols - min cols 30)) else 0
  let sideW := if p.sidebar && sidebarFits p cols infoW then sidebarWidthFor p cols else 0
  -- round 4 C4: a split shows both tab bars (dropped below `splitMinCols` editor columns)
  let split := split.filter fun _ => cols - sideW - infoW ≥ splitMinCols
  let tabH := if docCount > 1 || split.isSome || p.tabsAlways then 1 else 0
  let panelH0 := panelHeight p b rows
  let findH := if rows ≥ 2 + panelH0 + findRows + tabH + 2 then findRows else 0
  -- F-2 (QA6-203): a panel taller than the room left (the tab bar and 3 editor rows; `⤢` with
  -- 2+ tabs) is cut to that room instead of hidden; hidden only when under 2 rows remain
  let room := rows - min rows (2 + findH + tabH + 3)
  let panelH := if panelH0 > 0 && room < 2 then 0 else min panelH0 room
  let paneH := rows - 2 - findH - panelH
  let ex := sideW
  let ew := cols - sideW - infoW
  -- WP3-U8: the breadcrumbs row under the tab bar, when the editor keeps 3 rows
  let bcH := if p.chrome.breadcrumbs && paneH ≥ tabH + 4 then 1 else 0
  let edRows := paneH - tabH - bcH
  let base : Layout := {
    sidebar := if sideW == 0 then {} else ⟨0, 0, sideW, paneH⟩
    tabBar := ⟨ex, 0, ew, tabH⟩
    breadcrumbs := if bcH == 0 then {} else ⟨ex, tabH, ew, 1⟩
    gutter := ⟨ex, tabH + bcH, gutterCols, edRows⟩
    text := ⟨ex + gutterCols, tabH + bcH, ew - gutterCols, edRows⟩
    infoview := if infoW == 0 then {} else ⟨cols - infoW, 0, infoW, paneH⟩
    panel := if panelH == 0 then {} else ⟨ex, rows - 2 - findH - panelH, cols - ex, panelH⟩
    find := if findH == 0 then {} else ⟨0, rows - 2 - findH, cols, findH⟩
    message := ⟨0, rows - 2, cols, 1⟩
    status := ⟨0, rows - 1, cols, 1⟩ }
  match split with
  | none => base
  | some (want, activeRight) =>
    -- round 4 C4: left group | border column | right group
    let rw := splitRightWidth want ew
    let bx := ex + ew - rw
    let side (x w gc : Nat) : Rect × Rect × Rect × Rect :=
      (⟨x, 0, w, tabH⟩, (if bcH == 0 then {} else ⟨x, tabH, w, 1⟩),
       ⟨x, tabH + bcH, gc, edRows⟩, ⟨x + gc, tabH + bcH, w - gc, edRows⟩)
    let gc2 := gutterColsFor lineCount2
    let ((t1, b1, g1, x1), (t2, b2, g2, x2)) :=
      if activeRight then (side (bx + 1) (rw - 1) gutterCols, side ex (ew - rw) gc2)
      else (side ex (ew - rw) gutterCols, side (bx + 1) (rw - 1) gc2)
    { base with tabBar := t1, breadcrumbs := b1, gutter := g1, text := x1,
                tabBar2 := t2, breadcrumbs2 := b2, gutter2 := g2, text2 := x2,
                splitBorder := ⟨bx, 0, 1, paneH⟩ }

/-- WP3-U9: `r` one row lower. -/
def _root_.Ideil.UI.Rect.down (r : Rect) : Rect := { r with y := r.y + 1 }

/-- WP3-U9: whether the command bar is shown (it needs 8 rows and `commandBarMinCols`). -/
def barShown (p : LayoutPrefs) (cols rows : Nat) : Bool :=
  p.commandBar && cols ≥ p.commandBarMinCols && rows ≥ 8

/-- `computeBase`, and (WP3-U9) with the command bar shown: the bar on row 0 and every other
rectangle of the `rows - 1` layout one row lower. -/
def compute (p : LayoutPrefs) (cols rows docCount : Nat) (b : BuildPanel) (findRows : Nat := 0)
    (lineCount : Nat := 0) (split : Option (Nat × Bool) := none) (lineCount2 : Nat := 0) : Layout :=
  if !barShown p cols rows then computeBase p cols rows docCount b findRows lineCount split lineCount2 else
  let l := computeBase p cols (rows - 1) docCount b findRows lineCount split lineCount2
  if l.tooSmall then l else
  { l with
    commandBar := ⟨0, 0, cols, 1⟩
    sidebar := Rect.down l.sidebar
    tabBar := Rect.down l.tabBar
    breadcrumbs := if l.breadcrumbs.isEmpty then {} else Rect.down l.breadcrumbs
    gutter := Rect.down l.gutter
    text := Rect.down l.text
    infoview := Rect.down l.infoview
    panel := Rect.down l.panel
    find := Rect.down l.find
    message := Rect.down l.message
    status := Rect.down l.status
    -- round 4 C4
    gutter2 := if l.gutter2.isEmpty then {} else Rect.down l.gutter2
    text2 := if l.text2.isEmpty then {} else Rect.down l.text2
    tabBar2 := if l.tabBar2.isEmpty then {} else Rect.down l.tabBar2
    breadcrumbs2 := if l.breadcrumbs2.isEmpty then {} else Rect.down l.breadcrumbs2
    splitBorder := if l.splitBorder.isEmpty then {} else Rect.down l.splitBorder }

/-- WP3-U9: the GUI's wide border hits: the sidebar's border from two cells left of it to one
cell right, the infoview's from one cell left to one right (rows of the pane only). -/
def wideBorder? (l : Layout) (col row : Nat) : Option Region :=
  let s := l.sidebar
  let i := l.infoview
  if !s.isEmpty && s.y ≤ row && row < s.y + s.h && s.x + s.w ≤ col + 2 && col ≤ s.x + s.w then
    some .sidebarBorder
  else if !i.isEmpty && i.y ≤ row && row < i.y + i.h && i.x ≤ col + 1 && col ≤ i.x + 1 then
    some .infoBorder
  else
    -- round 4 C4: the split border ±1
    let b := l.splitBorder
    if !b.isEmpty && b.y ≤ row && row < b.y + b.h && b.x ≤ col + 1 && col ≤ b.x + 1 then some .splitBorder
    else none

/-- The region under a screen cell. Borders are the sidebar's last column, the infoview's first
column and the panel's first row; with `wide` (the GUI's pointer and presses, WP3-U9) the
borders take ±1 cell more (`wideBorder?`). -/
def hit (l : Layout) (col row : Nat) (wide : Bool := false) : Option Region :=
  if l.tooSmall then none
  else if l.commandBar.contains col row then some .commandBar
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
  else if l.splitBorder.contains col row then some .splitBorder  -- round 4 C4
  else if l.tabBar.contains col row then some .tabBar
  else if l.breadcrumbs.contains col row then some .breadcrumbs
  else if l.gutter.contains col row then some .gutter
  else if l.text.contains col row then some .text
  else if l.tabBar2.contains col row then some .tabBar2  -- round 4 C4
  else if l.breadcrumbs2.contains col row then some .breadcrumbs2
  else if l.gutter2.contains col row then some .gutter2
  else if l.text2.contains col row then some .text2
  else none

/-- Round 5 V3: the composed layout of `l` in the window `g` (`PxLayout`; the module doc of
`docs/decisions/WP5-V3-chrome.md`). -/
def compose (l : Layout) (g : PxGeom) : PxLayout := Id.run do
  let cw := g.cellW
  let ch := g.cellH
  let W := g.winW
  let H := g.winH
  let cmd := !l.commandBar.isEmpty
  -- round 5 V4: under a unified title bar the row is always there (the traffic lights are on it)
  let top := if cmd || g.titleInset > 0 then VsM.titleH else VsM.gap
  let statusTop := H - min H VsM.statusAreaH
  let bottom := statusTop - min statusTop VsM.gap
  let sideW := l.sidebar.w
  -- round 5 V5: the card's width in points when it is the preference's (zoom keeps it)
  let sw := if sideW > 0 && l.sidePt > 0 then l.sidePt else sideW * cw / 100
  let actRight := VsM.actX + VsM.actW
  let ex := actRight + (if sideW > 0 then sw + VsM.gap else VsM.gap)
  let edX := ex + 1
  let right := W - min W VsM.gap
  let rows := l.status.y + 1
  let mut rowY : Array (Nat × Nat) := Array.replicate rows (0, 0)
  if cmd then rowY := rowY.set! l.commandBar.y (0, VsM.titleH)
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
  -- the panel card from the bottom: its border, the 35 point header, the body rows
  let pH := l.panel.h
  -- round 5 V5: the card's height in points when it is the preference's (its rows fit in it)
  let pTop := if pH > 0 then bottom - min bottom (if l.panelPt > 0 then max l.panelPt (2 + VsM.paneTitleH + (pH - 1) * ch / 100) else 2 + VsM.paneTitleH + (pH - 1) * ch / 100) else bottom
  if pH > 0 then
    rowY := rowY.set! l.panel.y (pTop + 1, VsM.paneTitleH)
    let bTop := pTop + 1 + VsM.paneTitleH
    for i in [0:pH - 1] do
      let y0 := bTop + i * ch / 100
      rowY := rowY.set! (l.panel.y + 1 + i) (y0, bTop + (i + 1) * ch / 100 - y0)
  let edBottom := if pH > 0 then pTop - min pTop VsM.gap else bottom
  -- the find and message rows are overlays (no band); the status row is the status area
  for i in [0:l.find.h] do rowY := rowY.set! (l.find.y + i) (edBottom, 0)
  if !l.message.isEmpty then rowY := rowY.set! l.message.y (statusTop, 0)
  if !l.status.isEmpty then rowY := rowY.set! l.status.y (statusTop, H - statusTop)
  let p00 : PxLayout := { geom := g, window := ⟨0, 0, W, H⟩, sideW, edX, textTop, rowY }
  let inf := l.infoview
  -- round 5 V6: point-exact (`infoPt`): the tile `infoPt` from the card's right edge (the editor's
  -- columns end before it; the slack is the editor's right padding)
  let ix := if l.infoPt > 0 && l.infoPt + ex < right then max (p00.colX inf.x) (right - l.infoPt) else p00.colX inf.x
  -- round 5 V7: a point-exact split: the right group `splitPt` (or half the room) from the groups'
  -- right edge (the infoview's tile, else the card's inner edge)
  let p0 := if l.splitBorder.isEmpty || (l.splitPt == 0 && !l.splitEven) then p00 else
    let gr := if inf.isEmpty then right - min right 1 else ix
    let room := gr - min gr edX
    let rp := if l.splitEven then room / 2 else min l.splitPt room
    { p00 with splitCol := l.splitBorder.x, splitX := gr - rp, splitRoom := room, splitRightPt := rp,
               splitEnd := if inf.isEmpty then l.status.w else inf.x }
  let x (c : Nat) := p0.colX c
  let mut tiles : Array PxTile := #[]
  -- the side bar (cells, 22 point rows come with its pixel drawing)
  -- the side bar: pixels (`PxSide`)
  -- each editor group: gutter and text together
  let grp (gut txt : Rect) (n : String) : Option PxTile :=
    if gut.isEmpty && txt.isEmpty then none else
    some { src := ⟨gut.x, gut.y, gut.w + txt.w, max gut.h txt.h⟩, x := x gut.x, y := textTop, name := n }
  if let some t := grp l.gutter l.text "editor" then tiles := tiles.push t
  if let some t := grp l.gutter2 l.text2 "editor2" then tiles := tiles.push t
  -- the infoview: its title row in the tab band, the body under it
  if !inf.isEmpty then
    if inf.h > 1 then tiles := tiles.push { src := ⟨inf.x, inf.y + 1, inf.w, inf.h - 1⟩, x := ix, y := tabTop + VsM.tabH, name := "infoview" }
  -- the chrome rows still drawn in cells, centred in their bands
  -- the tab strips and the breadcrumbs: pixels (`PxTabs`, `PxCrumbs`)
  -- the title bar: pixels (`PxTitle`)
  if pH > 0 then
    let pr := l.panel
    -- round 5 V6: the body's text 12 points in from the card's edge (VS Code's terminal and output
    -- views are padded; the panel's cells take what fits, the last column's slack at the right)
    if pH > 1 then tiles := tiles.push { src := ⟨pr.x, pr.y + 1, pr.w, pH - 1⟩, x := x pr.x + VsM.panelPad, y := pTop + 1 + VsM.paneTitleH, name := "panel" }
  -- a grid that does not fit (a script's fixed grid with a panel opened later): the tiles are cut
  -- to their cards (the rows under the card's edge are not drawn)
  let cut (t : PxTile) : PxTile :=
    let bot := if t.name.startsWith "panel" then bottom - min bottom 1 else edBottom - min edBottom 1
    let room := (bot - min bot t.y) * 100 / max ch 1
    if t.src.h ≤ room then t else { t with src := { t.src with h := room } }
  let cutAny := tiles.any fun t => cut t != t
  tiles := tiles.map cut
  return { p0 with
    overflow := cutAny
    title := if cmd then ⟨0, 0, W, VsM.titleH⟩ else {}
    activity := ⟨VsM.actX, top, VsM.actW, bottom - min bottom top⟩
    sidebar := if sideW > 0 then ⟨actRight, top, sw, bottom - min bottom top⟩ else {}
    editor := ⟨ex, top, right - min right ex, edBottom - min edBottom top⟩
    panel := if pH > 0 then ⟨ex, pTop, right - min right ex, bottom - min bottom pTop⟩ else {}
    status := ⟨0, statusTop, W, H - statusTop⟩
    statusItems := ⟨0, statusTop + 2, W, VsM.statusItemH⟩
    tiles }

/-- Round 5 V3: whether the composed layout fits its window: every tile inside its card and the
columns inside the editor card. -/
def _root_.Ideil.UI.PxLayout.fits (p : PxLayout) : Bool :=
  let inside (t : PxTile) : Bool :=
    let r := p.tileRect t
    let card := if t.name == "sidebar" then p.sidebar else if t.name.startsWith "panel" then p.panel
      else if t.name == "title" then p.title else p.editor
    r.y + r.h ≤ card.y + card.h
  !p.overflow && p.tiles.all inside && p.editor.h > 0 && p.colX (p.rowY.size) ≤ p.window.w

/-- Round 5 V1: the region under a window point (the GUI's pixel chrome): the status area is the
status row, a cell of a tile its region (`hit`), elsewhere the nearest band's cell; `none` without
`px`. -/
def hitPt (l : Layout) (x y : Nat) (wide : Bool := true) : Option Region :=
  match l.px with
  | none => none
  | some p =>
    if p.status.contains x y then (if l.status.isEmpty then none else some .status)
    else match p.cellAt? p.tiles x y with
      | some (c, r) => l.hit c r wide
      | none => none

/-- Round 5 V3: the side bar's rows in the composed layout: under its 35 point title, as many 22
point rows (VS Code's list rows) as its card holds; the reducer's sidebar rectangle is cut to them. -/
def sidebarRowsPx (l : Layout) (g : PxGeom) : Nat :=
  let top := if l.commandBar.isEmpty && g.titleInset == 0 then VsM.gap else VsM.titleH
  let bottom := g.winH - min g.winH (VsM.statusAreaH + VsM.gap)
  -- round 5 V4: room for two 28 point section headers (the folder's, OUTLINE's; `PxSide.headerH`)
  (bottom - min bottom (top + 2 + VsM.paneTitleH + 12)) / VsM.rowH

def pxSidebar (l : Layout) (g? : Option PxGeom) : Layout :=
  match g? with
  | some g =>
    if l.sidebar.isEmpty then l else
    -- F-3 (QA8-311): the panel spans the editor area only (VS Code's `workbench.panel.alignment`
    -- = center; its cells start right of the side bar), so the side bar's rows run down to the
    -- find / message rows beside it, at any panel height, instead of stopping at the editor's
    let full := (if l.find.isEmpty then l.message.y else l.find.y) - min l.sidebar.y (if l.find.isEmpty then l.message.y else l.find.y)
    { l with sidebar := { l.sidebar with h := min (max l.sidebar.h full) (sidebarRowsPx l g) } }
  | none => l

/-- Round 5 V1: `l` with its pixel regions for the window geometry `g?` (V3: composed). -/
def withPx (l : Layout) (g? : Option PxGeom) : Layout :=
  match g? with
  | some g => if l.tooSmall then l else { l with px := some (compose l g) }
  | none => l

/-- Round 5 V1: a region's rectangle in window points (the status row is the status area). -/
def pxOf (l : Layout) (r : Rect) : Option PxRect :=
  l.px.map fun p => if r == l.status && !r.isEmpty then p.status else
    match PxLayout.tileOf? p.tiles r.x r.y with
    | some t => if t.src.contains (r.x + r.w - min (r.x + r.w) 1) (r.y + r.h - min (r.y + r.h) 1) then
        let (x0, y0) := p.tilePt t r.x r.y
        ⟨x0, y0, r.w * p.geom.cellW / 100, r.h * p.geom.cellH / 100⟩ else p.ofCells r
    | none => p.ofCells r

/-! WP3-U9: the command bar's parts. Row 0: ` ◀ ▶` on the left, the centre box (width
`min 60 (cols / 2)`, centred), the layout glyphs `▯ ▭ ▯` (sidebar, panel, infoview) at
`cols - 6`, `cols - 4`, `cols - 2`. -/

inductive BarHit | back | forward | centre | sidebar | panel | infoview
  /-- Round 4 M3: the `≡` button (the menu tree as a two-level context menu). -/
  | menu
deriving Repr, BEq, Inhabited

/-- Round 4 M3: the column of the bar's `≡` button (after ` ◀ ▶`; its hit takes 5..7). -/
def barMenuCol : Nat := 6

/-- The centre box of the command bar (empty when the bar is off). -/
def barBox (l : Layout) : Rect :=
  let r := l.commandBar
  if r.isEmpty then {} else
  let w := min 60 (r.w / 2)
  ⟨r.x + (r.w - w) / 2, r.y, w, 1⟩

/-- WP4-P1 (moved from `View.barAnchor`): the command bar's centre box `(x, y, w)` as the quick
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
  else if col ≤ barMenuCol + 1 && col + 1 ≥ barMenuCol && col < l.barBox.x then some .menu  -- round 4 M3
  else if l.barBox.contains col row then some .centre
  else if cs ≤ col + 1 && col ≤ cs then some .sidebar
  else if cp ≤ col + 1 && col ≤ cp then some .panel
  else if ci ≤ col + 1 then some .infoview
  else none

/-! Round 4 M2: the scrollbar tracks (`Ideil/UI/Scrollbar.lean` does the thumb geometry). -/

/-- The panes that have a scrollbar (the terminal shares the panel's track). F-3 (QA7-311
follow-up, M2 deviation 5): `editor2` is the split's other (unfocused) group. -/
inductive ScrollPane | editor | tree | infoview | panel | editor2
deriving Repr, BEq, Inhabited

/-- The 1-cell tracks at the right edge of the editor's text, the tree (the column left of the
sidebar's border), the infoview's body and the panel's body; the empty panes are left out.
`State.scrollTracks` trims the tree's track above the OUTLINE section and the panel's under its
button row. -/
def scrollbars (l : Layout) : Array (ScrollPane × Rect) := Id.run do
  let mut out := #[]
  if !l.text.isEmpty && l.text.w ≥ 2 then out := out.push (ScrollPane.editor, (⟨l.text.x + l.text.w - 1, l.text.y, 1, l.text.h⟩ : Rect))
  -- F-3: the other group's text too (round 4 C4 `text2`)
  if !l.text2.isEmpty && l.text2.w ≥ 2 then out := out.push (ScrollPane.editor2, (⟨l.text2.x + l.text2.w - 1, l.text2.y, 1, l.text2.h⟩ : Rect))
  if !l.sidebar.isEmpty && l.sidebar.w ≥ 3 then out := out.push (.tree, ⟨l.sidebar.x + l.sidebar.w - 2, l.sidebar.y, 1, l.sidebar.h⟩)
  if !l.infoview.isEmpty && l.infoview.w ≥ 3 && l.infoview.h ≥ 2 then
    out := out.push (.infoview, ⟨l.infoview.x + l.infoview.w - 1, l.infoview.y + 1, 1, l.infoview.h - 1⟩)
  if !l.panel.isEmpty && l.panel.w ≥ 2 && l.panel.h ≥ 2 then
    out := out.push (.panel, ⟨l.panel.x + l.panel.w - 1, l.panel.y + 1, 1, l.panel.h - 1⟩)
  return out

end Layout

end Ideil.UI
