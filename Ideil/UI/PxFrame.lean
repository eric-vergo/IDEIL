import Ideil.UI.PxChrome

/-!
# The composed GUI frame (round 5 V3)

`docs/decisions/WP5-V3-chrome.md`. The reducer draws its uniform cell grid (`View.render`); in the
GUI with pixel chrome the window is composed of VS Code's cards (`PxLayout`, `Layout.compose`):
the canvas is blitted tile by tile (`Screen.tiles`), the chrome is drawn in points
(`Screen.chrome`: the cards under the tiles, the pixel elements over them), the decorations, the
images, the web views and the cursor are moved from their cells to the points of the tiles that
show those cells.

This module is the only place that knows how cells and points meet:
- `tiles s`: the layout's tiles plus the overlays still drawn in cells (the find bar, the message
  row, the quick pick, menus, dialogs, the key reference), each a tile of its own on top;
- `cellPt`, `rectPt`: a cell (rectangle) of the grid → window points;
- `fitGrid s g`: the grid (cols, rows) the composed layout fits in the window `g`;
- `screen s scr`: the composed frame of `render`'s `scr`.

The other way, a window point → the grid cell a mouse event there stands for, is the frame's hit
map (`Ideil/UI/VM/Hit.lean`).
-/

namespace Ideil.UI.PxFrame

open Ideil.Term

/-- A row of the screen holds something but blanks. -/
def rowInked (scr : Screen) (r : Nat) : Bool :=
  (scr.cells.getD r #[]).any (·.ch != ' ')

/-- The overlays still drawn in cells, each as a tile over the panes (its top-left cell at its
band's point): the key reference. (V3 drew the quick pick, the menus, the dialogs, the find bar and
the message row this way until each got its pixel widget; round 5 V5: the key reference too, none
left.) -/
def overlayTiles (_s : State) (_l : Layout) (p : PxLayout) (_msgInk : Bool := true) : Array PxTile := Id.run do
  let mut out : Array PxTile := #[]
  let over (r : Rect) (n : String) : Array PxTile :=
    if r.isEmpty then #[] else
    let (x, y) := (p.colX r.x, (p.rowBand r.y).1)
    #[{ src := r, x, y, name := n }]
  -- round 5 V5: the key reference is `PxHelp`'s
  let _ := over
  return out

/-- Every tile of the frame, bottom to top. -/
def tiles (s : State) (msgInk : Bool := true) (l : Layout := layout s) : Array PxTile :=
  match l.px with
  | none => #[]
  | some p => p.tiles ++ overlayTiles s l p msgInk

/-- A cell rectangle in points: its top-left by the tile showing that cell, its size in cells. -/
def rectPt (p : PxLayout) (ts : Array PxTile) (r : Rect) : PxRect :=
  let (x, y) := p.cellPt ts r.x r.y
  ⟨x, y, r.w * p.geom.cellW / 100, r.h * p.geom.cellH / 100⟩

/-- The grid (cols, rows) whose composed layout fits the window `g`: the most rows that fit (at
least 3). -/
def fitGrid (s : State) (g : PxGeom) : Nat × Nat := Id.run do
  -- round 5 V5 (VIS-046): a side bar card in points: its cells plus the editor's columns in the rest
  let cols0 := g.composedCols
  let cols := Id.run do
    let l0 := layout { s with cols := cols0, rows := max s.rows 12, pxGeom := some g }
    if l0.sidePt == 0 then return cols0
    let c1 := l0.sidebar.w + (g.winW - min g.winW (58 + l0.sidePt)) * 100 / max g.cellW 1
    let l1 := layout { s with cols := c1, rows := max s.rows 12, pxGeom := some g }
    return if l1.sidebar.w == l0.sidebar.w && l1.sidePt == l0.sidePt then c1 else cols0
  -- round 5 V6: a point-exact infoview: the editor's columns in the room it leaves, then its cells
  let cols := Id.run do
    let l1 := layout { s with cols, rows := max s.rows 12, pxGeom := some g }
    if l1.infoPt == 0 || l1.infoview.w == 0 then return cols
    let side := if l1.sidebar.w > 0 then (if l1.sidePt > 0 then l1.sidePt else l1.sidebar.w * g.cellW / 100) else 0
    let room := g.winW - min g.winW (58 + side + l1.infoPt)
    let c2 := l1.sidebar.w + room * 100 / max g.cellW 1 + l1.infoview.w
    let l2 := layout { s with cols := c2, rows := max s.rows 12, pxGeom := some g }
    return if l2.infoview.w == l1.infoview.w && l2.infoPt == l1.infoPt && l2.sidebar.w == l1.sidebar.w then c2 else cols
  -- round 5 V7: a point-exact split: each group the columns that fit in its points
  let cols := Id.run do
    if s.other?.isNone then return cols
    let l3 := layout { s with cols, rows := max s.rows 12, pxGeom := some g }
    let some p3 := l3.px | return cols
    if p3.splitCol == 0 then return cols
    let cw := max g.cellW 1
    let ew := cols - min cols (l3.sidebar.w + l3.infoview.w)
    let a := (p3.splitRoom - min p3.splitRoom p3.splitRightPt) * 100 / cw
    let b := Layout.splitCellsOf p3.splitRightPt cw
    -- the even split's cells: the right group `ew / 2` (border included), the left the rest
    let want := if l3.splitEven then min (2 * a) (2 * b + 1) else a + b
    let c3 := cols - ew + want
    if c3 == cols then return cols
    let l4 := layout { s with cols := c3, rows := max s.rows 12, pxGeom := some g }
    let ok := l4.px.any fun p4 => p4.splitCol > 0 && p4.splitRightPt == p3.splitRightPt && p4.splitRoom == p3.splitRoom &&
      l4.sidebar.w == l3.sidebar.w && l4.infoview.w == l3.infoview.w
    return if ok then c3 else cols
  let hi := g.winH * 100 / max g.cellH 1 + 1
  for i in [0:hi] do
    let rows := hi - i
    if rows < 3 then break
    let l := layout { s with cols, rows, pxGeom := some g }
    if l.tooSmall then continue
    if l.px.any (·.fits) then return (cols, rows)
  return (cols, 3)

/-- A decoration as chrome ops in points (`rectPt` of its cells). -/
def decoOps (s : State) (p : PxLayout) (ts : Array PxTile) (d : Deco) : Array ChromeOp :=
  let ch := p.geom.cellH / 100
  let dflt := s.theme.borderLine
  let col (c : Color) := match c with | .default => dflt | c => c
  match d with
  | .hline r c n e color thick =>
    let q := rectPt p ts ⟨c, r, n, 1⟩
    let t := if thick then 2 else 1
    let y := if e == .top then q.y else q.y + ch - min ch t
    #[.rect q.x y q.w t (col color)]
  | .vline c r n e color thick =>
    let q := rectPt p ts ⟨c, r, 1, n⟩
    let t := if thick then 2 else 1
    let x := if e == .left then q.x else q.x + q.w - min q.w t
    #[.rect x q.y t q.h (col color)]
  | .box x y w h color rad _ =>
    let q := rectPt p ts ⟨x, y, w, h⟩
    #[.stroke q.x q.y q.w q.h (col color) 1 rad]
  | .boxFill x y w h color rad =>
    let q := rectPt p ts ⟨x, y, w, h⟩
    #[.rect q.x q.y q.w q.h (match color with | .default => s.theme.editor.bg | c => c) rad]

/-- The cards under the tiles: the shell (VS Code's `modernUI.shellBackground` = the title bar's
background), the activity bar, the side bar, the editor and the panel cards. -/
def cardOps (s : State) (p : PxLayout) : Array ChromeOp := Id.run do
  -- round 5 V4: an inactive window's shell is `titleBar.inactiveBackground`: in the dark presets the
  -- editor background (Dark 2026 #121314, Dark Modern #1F1F1F), in the light ones the active colour
  let dark := match s.theme.editor.bg with | .rgb r g b => r.toNat + g.toNat + b.toNat ≤ 384 | _ => true
  let shell := if !p.geom.focused && dark then s.theme.editor.bg else s.theme.bgOr .titleBar s.theme.editor.bg
  let mut out : Array ChromeOp := #[.rect 0 0 p.window.w p.window.h shell]
  let card (r : PxRect) (bg : Color) : Array ChromeOp :=
    if r.isEmpty then #[] else #[.rect r.x r.y r.w r.h bg VsM.radius]
  out := out ++ card p.activity (s.theme.bgOr .activityBar shell)
  out := out ++ card p.sidebar (s.theme.bgOr .sidebar s.theme.sidebarBg)
  out := out ++ card p.editor s.theme.editor.bg
  out := out ++ card p.panel (s.theme.bgOr .panel s.theme.editor.bg)
  return out

/-- The cards' borders over the tiles (1 point, `widget.border` / `activityBar.border`). -/
def borderOps (s : State) (p : PxLayout) : Array ChromeOp := Id.run do
  let line := s.theme.borderLine
  let mut out : Array ChromeOp := #[]
  let st (r : PxRect) (c : Color) : Array ChromeOp :=
    if r.isEmpty then #[] else #[.stroke r.x r.y r.w r.h c 1 VsM.radius]
  out := out ++ st p.activity (s.theme.fgOr .activityBarBorder line)
  out := out ++ st p.sidebar (s.theme.fgOr .activityBarBorder line)
  out := out ++ st p.editor (s.theme.fgOr .editorGroupBorder line)
  out := out ++ st p.panel (s.theme.fgOr .panelBorder line)
  return out

/-- Round 5 V4: the hover's and the completion list's shadows (`--vscode-shadow-lg`: their boxes are
cells of the editor tile, so the shadow is drawn over the tiles, outside the box only). -/
def popupShadows (s : State) (l : Layout) (p : PxLayout) (ts : Array PxTile) : Array ChromeOp := Id.run do
  if s.overlay.isSome then return #[]
  let mut rs : Array Rect := #[]
  if let some h := s.hover? then rs := rs.push (hoverRect s l h)
  if let some c := s.completion? then rs := rs.push (completionRect s l c)
  return rs.filter (!·.isEmpty) |>.map fun r =>
    let q := rectPt p ts r
    .shadow q.x q.y q.w q.h (.rgb 0 0 0) s.theme.radiusPx 12 36

/-- The composed frame of `scr` (`render s`): tiles, chrome (cards, `.tiles`, borders, the pixel
elements, the decorations in points), images and the cursor at their points. `scr` unchanged
without pixel geometry. -/
def screen (s : State) (scr : Screen) (l : Layout := layout s) : Screen := Id.run do
  let some p := l.px | return scr
  let msgInk := !l.message.isEmpty && rowInked scr l.message.y
  let ts := tiles s msgInk l
  let tileNums := ts.foldl (init := #[]) fun a t => a ++ #[t.src.x, t.src.y, t.src.w, t.src.h, t.x, t.y]
  let _ := popupShadows  -- round 5 V5: the popups are `PxHover`'s (their shadows with them)
  let chrome := cardOps s p ++ #[ChromeOp.tiles] ++ PxChrome.ops s l ++
    scr.decos.flatMap (decoOps s p ts) ++ borderOps s p ++ PxChrome.overlayOps s l ++ PxChrome.caretOps s l
  let images := scr.images.map fun d =>
    let q := rectPt p ts ⟨d.x, d.y, d.w, d.h⟩
    -- round 6 M2: a math bitmap's clip rectangle too
    let clip := d.clip.map fun (x, y, w, h) => let c := rectPt p ts ⟨x, y, w, h⟩; (c.x, c.y, c.w, c.h)
    { d with x := q.x, y := q.y, w := q.w, h := q.h, pt := true, clip }
  -- round 5 V5: a UI input's caret is a chrome op (1 point, `caretOps`); the editor's the 2 point cursor
  let cursorPt := if (PxChrome.cursor? s l).isSome then none else scr.cursor.map fun (r, c) => p.cellPt ts c r
  -- no text cursor over an open menu's boxes
  let cursorPt := cursorPt.filter fun (x, y) => !(PxMenu.boxes s l).any (·.box.contains x y)
  return { scr with tiles := tileNums, chrome, decos := #[], images, cursorPt }

/-- A web view's rectangle in points (the tile showing its top-left cell). -/
def webRect (s : State) (d : WebDraw) (l : Layout := layout s) : Option (Nat × Nat × Nat × Nat) :=
  l.px.map fun p =>
    let q := rectPt p (tiles s (l := l)) ⟨d.x, d.y, d.w, d.h⟩
    (q.x, q.y, q.w, q.h)

end Ideil.UI.PxFrame
