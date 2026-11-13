/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.PxChrome

/-!
# The composed GUI frame

The reducer draws its uniform cell grid (`View.render`); in the
GUI with pixel chrome the window is composed of VS Code's cards (`PxLayout`, `Layout.compose`):
the canvas is blitted tile by tile (`Screen.tiles`), the chrome is drawn in points
(`Screen.chrome`: the cards under the tiles, the pixel elements over them), the decorations, the
images, the web views and the cursor are moved from their cells to the points of the tiles that
show those cells.

This module is the only place that knows how cells and points meet:
- `tiles s`: the layout's tiles (every overlay has its pixel widget, so none is a tile);
- `cellPt`, `rectPt`: a cell (rectangle) of the grid → window points;
- `gridFor s g`: the grid (cols, rows) the point layout derives for the window `g`, and
  `sized s w h`: the state laid out in a window of `w × h` points;
- `screen s scr`: the composed frame of `render`'s `scr`.

The other way, a window point → the grid cell a mouse event there stands for, is the frame's hit
map (`Ideil/UI/VM/Hit.lean`).
-/

namespace Ideil.UI.PxFrame

open Ideil.Term

/-- Every tile of the frame, bottom to top. -/
def tiles (s : State) (l : Layout := layout s) : Array PxTile :=
  match l.px with
  | none => #[]
  | some p => p.tiles

/-- A cell rectangle in points: its top-left by the tile showing that cell, its size in cells. -/
def rectPt (p : PxLayout) (ts : Array PxTile) (r : Rect) : PxRect :=
  let (x, y) := p.cellPt ts r.x r.y
  ⟨x, y, r.w * p.geom.cellW / 100, r.h * p.geom.cellH / 100⟩

/-- The grid (cols, rows) of the state's layout in the window `g`: the cells the point layout
derives from the window's points (`Layout.Points.cells`). -/
def gridFor (s : State) (g : PxGeom) : Nat × Nat :=
  let l := layout { s with pxGeom := some g }
  (l.status.w, l.status.y + 1)

/-- `s` laid out in a window of `w × h` points (its cell size and the rest of its geometry kept;
`s` unchanged without one): the geometry and the grid of that window, so `layout`, `View.render`
and `screen` draw the state into a rectangle of that size, whatever the real window's size. -/
def sized (s : State) (w h : Nat) : State :=
  match s.pxGeom with
  | none => s
  | some g =>
    let g := { g with winW := w, winH := h }
    let (cols, rows) := gridFor s g
    { s with pxGeom := some g, cols, rows }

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
  -- an inactive window's shell is `titleBar.inactiveBackground`: in the dark presets
  -- the editor background (Dark 2026 #121314, Dark Modern #1F1F1F), in the light ones the active
  -- colour
  let dark :=
    match s.theme.editor.bg with | .rgb r g b => r.toNat + g.toNat + b.toNat ≤ 384 | _ => true
  let shell := if !p.geom.focused && dark then
    s.theme.editor.bg else s.theme.bgOr .titleBar s.theme.editor.bg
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

/-- The composed frame of `scr` (`render s`): the tiles, the chrome in three parts (the ops under
the tiles: the cards; the `.tiles` marker, where the canvas's tiles are drawn; the ops over them:
the pixel elements, the decorations in points, the cards' borders, the overlays, the caret), and
the images and the cursor at their points. `scr` unchanged without pixel geometry. -/
def screen (s : State) (scr : Screen) (l : Layout := layout s) : Screen := Id.run do
  let some p := l.px | return scr
  let ts := tiles s l
  let tileNums := ts.foldl (init := #[]) fun a t =>
    a ++ #[t.src.x, t.src.y, t.src.w, t.src.h, t.x, t.y]
  let under := cardOps s p
  let over := PxChrome.ops s l ++ scr.decos.flatMap (decoOps s p ts) ++ borderOps s p ++
    PxChrome.overlayOps s l ++ PxChrome.caretOps s l
  let chrome := under ++ #[ChromeOp.tiles] ++ over
  let images := scr.images.map fun d =>
    let q := rectPt p ts ⟨d.x, d.y, d.w, d.h⟩
    -- a math bitmap's clip rectangle too
    let clip := d.clip.map fun (x, y, w, h) =>
      let c := rectPt p ts ⟨x, y, w, h⟩; (c.x, c.y, c.w, c.h)
    { d with x := q.x, y := q.y, w := q.w, h := q.h, pt := true, clip }
  -- a UI input's caret is a chrome op (1 point, `caretOps`); the editor's the 2 point
  -- cursor
  let cursorPt := if (PxChrome.cursor? s l).isSome then
    none else scr.cursor.map fun (r, c) => p.cellPt ts c r
  -- no text cursor over an open menu's boxes
  let cursorPt := cursorPt.filter fun (x, y) => !(PxMenu.boxes s l).any (·.box.contains x y)
  return { scr with tiles := tileNums, chrome, decos := #[], images, cursorPt }

/-- A web view's rectangle in points (the tile showing its top-left cell). -/
def webRect (s : State) (d : WebDraw) (l : Layout := layout s) : Option (Nat × Nat × Nat × Nat) :=
  l.px.map fun p =>
    let q := rectPt p (tiles s (l := l)) ⟨d.x, d.y, d.w, d.h⟩
    (q.x, q.y, q.w, q.h)

end Ideil.UI.PxFrame
