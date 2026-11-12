/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.Width

/-!
# Cell grid

A `Screen` is a grid of styled cells. `Screen.diff` computes the runs of
cells that differ between two frames; `Ideil.Term.Ansi` turns them into
escape sequences. A wide glyph (`charWidth = 2`) takes its cell and a `cont`
cell to its right; zero-width characters are dropped
(see `docs/decisions/WP2-D-wide-chars.md`).
-/

namespace Ideil.Term

/-- The 8 standard ANSI colours, optionally bright, the terminal default, an xterm
256-colour index, or 24-bit RGB. `Ansi` quantises `idx`/`rgb` for terminals with fewer
colours (`Ansi.Caps`). -/
inductive Color where
  | default
  | std (n : Nat)
  | bright (n : Nat)
  /-- xterm 256-colour index. -/
  | idx (n : Nat)
  | rgb (r g b : UInt8)
deriving Repr, BEq, Inhabited

namespace Color
def black : Color := .std 0
def red : Color := .std 1
def green : Color := .std 2
def yellow : Color := .std 3
def blue : Color := .std 4
def magenta : Color := .std 5
def cyan : Color := .std 6
def white : Color := .std 7
def gray : Color := .bright 0
end Color

structure Style where
  fg : Color := .default
  bg : Color := .default
  bold : Bool := false
  underline : Bool := false
  reverse : Bool := false
  italic : Bool := false
deriving Repr, BEq, Inhabited

structure Cell where
  ch : Char := ' '
  style : Style := {}
  /-- Continuation: the right half of the wide glyph in the cell to the left. Renderers emit
  nothing for it (the terminal already advanced two columns). -/
  cont : Bool := false
deriving Repr, BEq, Inhabited

def Cell.blank : Cell := {}

/-- Which edge of a cell a decoration line sits on (WP3-U1). -/
inductive Edge | top | bottom | left | right
deriving Repr, BEq, Inhabited

/-- Rounded corners of a `Deco.box`: all four, or only the top two (a lifted tab). -/
inductive Corners | all | top
deriving Repr, BEq, Inhabited

/-- GUI-only drawing hints in cell units (WP3-U1); the terminal ignores them. Lines are 1 pt
thick (2 when `thick`). The GUI draws them in window points on top of the cell canvas
(`docs/decisions/WP3-U1-decorations.md`). -/
inductive Deco where
  /-- `len` cells of row `row` from column `col`, on the cells' `edge` (`top`/`bottom`). -/
  | hline (row col len : Nat) (edge : Edge) (color : Color) (thick : Bool := false)
  /-- `len` cells of column `col` from row `row`, on the cells' `edge` (`left`/`right`). -/
  | vline (col row len : Nat) (edge : Edge) (color : Color) (thick : Bool := false)
  /-- The outline of the `w × h` cells at (x, y); `radius` in points. -/
  | box (x y w h : Nat) (color : Color) (radius : Nat := 0) (corners : Corners := .all)
  /-- A filled rounded rectangle: repaints the corner notches so corners look rounded. -/
  | boxFill (x y w h : Nat) (color : Color) (radius : Nat := 0)
deriving Repr, BEq, Inhabited

/-- Round 6 M2: where an image's pixels come from: a file, or the GUI's in-memory store by key (a
rendered formula, `docs/decisions/WP6-M2-renderer.md`). -/
inductive ImageSrc where
  | file (path : String)
  | mem (key : String)
deriving Repr, BEq, Inhabited

/-- GUI-only (round 4, C3): the image `src` drawn over the cell canvas inside the cell
rectangle `x y w h`, centred; `scalePct` 0 = fit with the aspect kept, else percent of its pixel
size. The terminal ignores it. -/
structure ImageDraw where
  src : ImageSrc
  x : Nat
  y : Nat
  w : Nat
  h : Nat
  scalePct : Nat := 0
  /-- Round 5 V3: `x y w h` are window points (the composed layout), not cells. -/
  pt : Bool := false
  /-- Round 6 M2 (`mem` images, drawn at their own pixel size): `1` inline math (centred in its
  cells, on the row's text baseline; `5` / `9`: flush right / left in its cells), `2` a display
  block (at the left, centred vertically). -/
  place : Nat := 0
  /-- Round 6 M2: the rectangle the drawing is clipped to (the units of `x y w h`); `none`: its own. -/
  clip : Option (Nat × Nat × Nat × Nat) := none
deriving Repr, BEq, Inhabited

/-- The file of a `file` image (`""` for a `mem` one). -/
def ImageDraw.path (d : ImageDraw) : String := match d.src with
  | .file p => p
  | .mem _ => ""

/-- GUI-only (round 5 B8): web tab `id`'s native page covers the cell rectangle `x y w h` this
frame (the shell turns it into window points); `url` is what a new view loads. The terminal
ignores it. -/
structure WebDraw where
  id : Nat
  url : String
  x : Nat
  y : Nat
  w : Nat
  h : Nat
deriving Repr, BEq, Inhabited

/-- GUI-only (round 5 V1, `docs/decisions/WP5-V1-pixel-chrome.md`): a drawing op of the pixel
chrome, in window points (top-left origin; HiDPI scaling is the backend's). Colours carry an
`alpha` (255 opaque). The GUI replays the ops after the cells, decorations and images; the terminal
ignores them. -/
inductive ChromeOp where
  /-- A filled rectangle, corners rounded by `radius` points. -/
  | rect (x y w h : Nat) (color : Color) (radius : Nat := 0) (alpha : Nat := 255)
  /-- A rectangle's outline `thick` points wide (inside the rect), corners rounded by `radius`. -/
  | stroke (x y w h : Nat) (color : Color) (thick : Nat := 1) (radius : Nat := 0) (alpha : Nat := 255)
  /-- A line from (x0, y0) to (x1, y1), `thick` points wide (centred on the line). -/
  | line (x0 y0 x1 y1 : Nat) (color : Color) (thick : Nat := 1) (alpha : Nat := 255)
  /-- `text` in the UI font at em `size` points, its line box's top-left at (x, y) (box height:
  `UiMetrics.lineBox size`); `weight` ≥ 600 is bold. -/
  | text (x y : Nat) (text : String) (size : Nat) (color : Color) (weight : Nat := 400) (alpha : Nat := 255)
  /-- Codicon `cp` (`Ideil.UI.Codicon`), `size` points square, its top-left at (x, y). -/
  | icon (cp x y size : Nat) (color : Color) (alpha : Nat := 255)
  /-- Clip the following ops to this rectangle (intersected with the clip in force) until `unclip`. -/
  | clip (x y w h : Nat)
  | unclip
  /-- Round 5 V3: the cell tiles (`Screen.tiles`) are drawn here: the ops before it go under them
  (the cards' backgrounds), the ops after it over them. Without it every op is over the cells. -/
  | tiles
  /-- Round 5 V4: a soft shadow of the rounded rectangle (x, y, w, h, corner `radius`): CSS's
  `box-shadow: 0 0 blur color` (`blur` points: the Gaussian's 2σ), drawn around and under it. -/
  | shadow (x y w h : Nat) (color : Color) (radius blur : Nat) (alpha : Nat := 255)
  /-- Round 6 A1b: the PNG file `path` stretched into the rectangle (x, y, w, h), mipmapped so a
  picture of 2ⁿ times the size stays sharp (the Welcome page's logo mark); nothing when it does not
  load. Unlike `Screen.images` (an image tab's picture, under the chrome) it is drawn in op order. -/
  | image (path : String) (x y w h : Nat)
deriving Repr, BEq, Inhabited

structure Screen where
  cols : Nat
  rows : Nat
  cells : Array (Array Cell)
  /-- Cursor as (row, col), or `none` to hide it. -/
  cursor : Option (Nat × Nat) := none
  /-- WP3-U1: GUI decorations; `Screen.diff` and `Ansi` ignore them. -/
  decos : Array Deco := #[]
  /-- Round 4 C3: GUI images, drawn over the cells after the decorations. -/
  images : Array ImageDraw := #[]
  /-- Round 5 B8: the web tabs shown this frame (native views over the cells). -/
  webs : Array WebDraw := #[]
  /-- Round 5 V1: the pixel chrome (GUI), drawn over everything but the cursor. -/
  chrome : Array ChromeOp := #[]
  /-- Round 5 V3 (GUI): the canvas drawn tile by tile, 6 numbers each: the source cells (col, row,
  cols, rows) and the window point of their top-left corner; empty: the whole canvas at the origin. -/
  tiles : Array Nat := #[]
  /-- Round 5 V3 (GUI): the cursor at a window point (top-left), replacing `cursor`'s cell. -/
  cursorPt : Option (Nat × Nat) := none
deriving Inhabited

namespace Screen

def blank (cols rows : Nat) : Screen :=
  { cols, rows, cells := Array.replicate rows (Array.replicate cols Cell.blank) }

def get (s : Screen) (r c : Nat) : Cell := (s.cells.getD r #[]).getD c Cell.blank

/-- Set one cell; out-of-range writes are ignored. Overwriting half of a wide glyph with
something else blanks the other half (keeping its style), so the grid never holds a
glyph without its continuation or a stray continuation. -/
def set (s : Screen) (r c : Nat) (cell : Cell) : Screen := Id.run do
  let some row := s.cells[r]? | return s
  if c ≥ row.size then return s
  let old := row[c]!
  let mut row := row
  if !cell.cont && old.cont && c > 0 then
    row := row.set! (c - 1) { ch := ' ', style := row[c - 1]!.style }
  if !old.cont && charWidth old.ch == 2 && !(charWidth cell.ch == 2 && !cell.cont) &&
      c + 1 < row.size && row[c + 1]!.cont then
    row := row.set! (c + 1) { ch := ' ', style := row[c + 1]!.style }
  return { s with cells := s.cells.set! r (row.set! c cell) }

/-- Write `text` at (r, c) with `style`, clipped to `maxCols` cells and the screen edge.
Control characters are shown as spaces. Each character advances by `charWidth`: a wide
glyph is followed by a continuation cell, zero-width characters are dropped, and a wide
glyph that would not fit before the limit is written as a space. -/
def putStr (s : Screen) (r c : Nat) (text : String) (style : Style := {})
    (maxCols : Nat := 100000) : Screen := Id.run do
  let mut s := s
  let mut col := c
  let limit := min (c + maxCols) s.cols
  for ch in text.toList do
    if col ≥ limit then break
    let ch := if ch.toNat < 0x20 || ch.toNat == 0x7f then ' ' else ch
    let w := charWidth ch
    if w == 0 then continue
    if w == 2 then
      if col + 2 > limit then
        s := s.set r col { ch := ' ', style }
        break
      s := s.set r col { ch, style }
      s := s.set r (col + 1) { ch := ' ', style, cont := true }
    else
      s := s.set r col { ch, style }
    col := col + w
  return s

/-- Fill `n` cells of row `r` starting at `c`. -/
def fill (s : Screen) (r c n : Nat) (cell : Cell) : Screen := Id.run do
  let mut s := s
  for i in [0:n] do s := s.set r (c + i) cell
  return s

/-- Restyle a cell in place (keeps its character). -/
def modifyStyle (s : Screen) (r c : Nat) (f : Style → Style) : Screen :=
  let cell := s.get r c
  s.set r c { cell with style := f cell.style }

/-- Plain text of a row (for tests and debugging); continuation cells are skipped, so a
wide glyph appears once. -/
def rowText (s : Screen) (r : Nat) : String :=
  String.ofList (((s.cells.getD r #[]).toList.filter (!·.cont)).map (·.ch))

end Screen

/-- One screen update. -/
inductive Update where
  /-- Write `cells` starting at (row, col). `eol` means: then clear to end of line. -/
  | run (row col : Nat) (cells : Array Cell) (eol : Bool)
deriving Repr, Inhabited

namespace Screen

/-- Changed runs in one row. Runs separated by fewer than 4 equal cells are merged. -/
private def rowDiff (r : Nat) (old new : Array Cell) : Array Update := Id.run do
  let n := new.size
  let mut out : Array Update := #[]
  let mut start : Option Nat := none
  let mut lastChanged := 0
  for c in [0:n] do
    let changed := old.getD c Cell.blank != new.getD c Cell.blank || c ≥ old.size
    if changed then
      match start with
      | none => start := some c
      | some s =>
        if c > lastChanged + 4 then
          out := out.push (.run r s (new.extract s (lastChanged + 1)) false)
          start := some c
      lastChanged := c
  if let some s := start then
    out := out.push (.run r s (new.extract s (lastChanged + 1)) false)
  -- a run never starts on a continuation cell or ends between a wide glyph and its
  -- continuation: the renderers redraw the whole glyph
  return out.map fun
    | .run r s cells eol =>
      let s' := if s > 0 && (new.getD s Cell.blank).cont then s - 1 else s
      let e := s + cells.size
      let e' := if e < n && (new.getD e Cell.blank).cont then e + 1 else e
      if s' == s && e' == e then .run r s cells eol else .run r s' (new.extract s' e') eol

/-- Full repaint of a row: content up to the last non-blank cell, then clear-to-EOL. -/
def rowFull (r : Nat) (row : Array Cell) : Update := Id.run do
  let mut last := 0
  for c in [0:row.size] do
    if row[c]! != Cell.blank then last := c + 1
  -- No EL after a full-width row: at the pending-wrap position EL would erase the last cell.
  return .run r 0 (row.extract 0 last) (last < row.size)

/-- Updates turning `old` into `new`. Dimension changes repaint everything. -/
def diff (old new : Screen) : Array Update :=
  if old.cols != new.cols || old.rows != new.rows then
    (Array.range new.rows).map fun r => rowFull r (new.cells.getD r #[])
  else Id.run do
    let mut out := #[]
    for r in [0:new.rows] do
      out := out ++ rowDiff r (old.cells.getD r #[]) (new.cells.getD r #[])
    return out

/-- Updates repainting every row. -/
def full (new : Screen) : Array Update :=
  (Array.range new.rows).map fun r => rowFull r (new.cells.getD r #[])

end Screen

end Ideil.Term
