import Ideil.UI.Layout.Rect

/-!
# The pixel layout's types

What the GUI shell measures (`PxGeom`), VS Code's metrics in points (`VsM`), and the composed layout in
window points (`PxTile`, `PxLayout`, its point/cell mapping). `Layout.compose`
(`Ideil/UI/Layout/Cells.lean`) builds a `PxLayout` from the cell layout
(`docs/decisions/WP5-V1-pixel-chrome.md`, `docs/decisions/WP5-V3-chrome.md`).
-/

namespace Ideil.UI


-- round 5 V1 begin: pixel layout (docs/decisions/WP5-V1-pixel-chrome.md)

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
/-- The title bar (IDEiL: the command bar row). -/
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

end Ideil.UI
