/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Invisible
import Ideil.Term.Width

/-!
# Cell grid

A `Screen` is a grid of styled cells. `Screen.diff` computes the runs of cells that differ between
two frames; `Ideil.Term.Ansi` turns them into escape sequences. A wide glyph (`charWidth = 2`)
takes its cell and a `cont` cell to its right; zero-width characters are dropped (see
`docs/decisions/WP2-D-wide-chars.md`).

The GUI-only parts of a `Screen` (`Deco`, `ImageDraw`, `WebDraw`, `ChromeOp`, `tiles`,
`cursorPt`) are drawing hints the GUI replays over the cell canvas; the terminal renderer and
`Screen.diff` ignore them.

## References

* `docs/decisions/WP3-U1-decorations.md`: the decorations.
* `docs/decisions/WP5-V1-pixel-chrome.md`: the pixel chrome.
* `docs/decisions/WP6-M2-renderer.md`: the in-memory formula images.
-/

namespace Ideil.Term

/-- The 8 standard ANSI colours, optionally bright, the terminal default, an xterm
256-colour index, or 24-bit RGB. `Ansi` quantises `idx`/`rgb` for terminals with fewer
colours (`Ansi.Caps`). -/
inductive Color where
  /-- The terminal's default foreground or background. -/
  | default
  /-- One of the 8 standard ANSI colours, `n` in `0..7`. -/
  | std (n : Nat)
  /-- One of the 8 bright ANSI colours, `n` in `0..7`. -/
  | bright (n : Nat)
  /-- xterm 256-colour index. -/
  | idx (n : Nat)
  /-- A 24-bit colour. -/
  | rgb (r g b : UInt8)
deriving Repr, BEq, Inhabited

namespace Color
/-- ANSI colour 0. -/
def black : Color := .std 0
/-- ANSI colour 1. -/
def red : Color := .std 1
/-- ANSI colour 2. -/
def green : Color := .std 2
/-- ANSI colour 3. -/
def yellow : Color := .std 3
/-- ANSI colour 4. -/
def blue : Color := .std 4
/-- ANSI colour 5. -/
def magenta : Color := .std 5
/-- ANSI colour 6. -/
def cyan : Color := .std 6
/-- ANSI colour 7. -/
def white : Color := .std 7
/-- Bright black, the usual dim grey. -/
def gray : Color := .bright 0
end Color

/-- The text attributes of a cell. -/
structure Style where
  /-- The foreground colour. -/
  fg : Color := .default
  /-- The background colour. -/
  bg : Color := .default
  /-- Bold. -/
  bold : Bool := false
  /-- Underlined. -/
  underline : Bool := false
  /-- Foreground and background swapped. -/
  reverse : Bool := false
  /-- Italic. -/
  italic : Bool := false
deriving Repr, BEq, Inhabited

/-- One cell of the grid: a character and its style. -/
structure Cell where
  /-- The character shown in the cell. -/
  ch : Char := ' '
  /-- The cell's text attributes. -/
  style : Style := {}
  /-- Continuation: the right half of the wide glyph in the cell to the left. Renderers emit
  nothing for it (the terminal already advanced two columns). -/
  cont : Bool := false
deriving Repr, BEq, Inhabited

/-- A space with the default style. -/
def Cell.blank : Cell := {}

/-- Which edge of a cell a decoration line sits on. -/
inductive Edge
  /-- The top edge. -/
  | top
  /-- The bottom edge. -/
  | bottom
  /-- The left edge. -/
  | left
  /-- The right edge. -/
  | right
deriving Repr, BEq, Inhabited

/-- Rounded corners of a `Deco.box`: all four, or only the top two (a lifted tab). -/
inductive Corners
  /-- All four corners rounded. -/
  | all
  /-- Only the top two corners rounded. -/
  | top
deriving Repr, BEq, Inhabited

/-- GUI-only drawing hints in cell units; the terminal ignores them. Lines are 1 pt thick (2 when
`thick`). The GUI draws them in window points on top of the cell canvas. -/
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

/-- Where an image's pixels come from: a file, or the GUI's in-memory store by key (a rendered
formula). -/
inductive ImageSrc where
  /-- The image file at `path`. -/
  | file (path : String)
  /-- The in-memory image stored under `key`. -/
  | mem (key : String)
deriving Repr, BEq, Inhabited

/-- GUI-only: the image `src` drawn over the cell canvas inside the cell rectangle `x y w h`,
centred; `scalePct` 0 = fit with the aspect kept, else percent of its pixel size. The terminal
ignores it. -/
structure ImageDraw where
  /-- Where the pixels come from. -/
  src : ImageSrc
  /-- The rectangle's left edge (cells, or window points when `pt`). -/
  x : Nat
  /-- The rectangle's top edge (cells, or window points when `pt`). -/
  y : Nat
  /-- The rectangle's width (cells, or window points when `pt`). -/
  w : Nat
  /-- The rectangle's height (cells, or window points when `pt`). -/
  h : Nat
  /-- 0: fit the rectangle with the aspect kept; otherwise the percentage of the pixel size. -/
  scalePct : Nat := 0
  /-- `x y w h` are window points (the composed layout), not cells. -/
  pt : Bool := false
  /-- For `mem` images, drawn at their own pixel size: `1` inline math (centred in its cells, on
  the row's text baseline; `5` / `9`: flush right / left in its cells), `2` a display block (at
  the left, centred vertically). -/
  place : Nat := 0
  /-- The rectangle the drawing is clipped to (the units of `x y w h`); `none`: its own. -/
  clip : Option (Nat × Nat × Nat × Nat) := none
deriving Repr, BEq, Inhabited

/-- The file of a `file` image (`""` for a `mem` one). -/
def ImageDraw.path (d : ImageDraw) : String := match d.src with
  | .file p => p
  | .mem _ => ""

/-- GUI-only: web tab `id`'s native page covers the cell rectangle `x y w h` this frame (the shell
turns it into window points); `url` is what a new view loads. The terminal ignores it. -/
structure WebDraw where
  /-- The web tab's id. -/
  id : Nat
  /-- The address a new view loads. -/
  url : String
  /-- The rectangle's left column. -/
  x : Nat
  /-- The rectangle's top row. -/
  y : Nat
  /-- The rectangle's width in cells. -/
  w : Nat
  /-- The rectangle's height in cells. -/
  h : Nat
deriving Repr, BEq, Inhabited

/-- GUI-only: a drawing op of the pixel chrome, in window points (top-left origin; HiDPI scaling
is the backend's). Colours carry an `alpha` (255 opaque). The GUI replays the ops after the cells,
decorations and images; the terminal ignores them. -/
inductive ChromeOp where
  /-- A filled rectangle, corners rounded by `radius` points. -/
  | rect (x y w h : Nat) (color : Color) (radius : Nat := 0) (alpha : Nat := 255)
  /-- A rectangle's outline `thick` points wide (inside the rect), corners rounded by `radius`. -/
  | stroke (x y w h : Nat) (color : Color) (thick : Nat := 1) (radius : Nat := 0)
      (alpha : Nat := 255)
  /-- A line from (x0, y0) to (x1, y1), `thick` points wide (centred on the line). -/
  | line (x0 y0 x1 y1 : Nat) (color : Color) (thick : Nat := 1) (alpha : Nat := 255)
  /-- `text` in the UI font at em `size` points, its line box's top-left at (x, y) (box height:
  `UiMetrics.lineBox size`); `weight` ≥ 600 is bold. -/
  | text (x y : Nat) (text : String) (size : Nat) (color : Color) (weight : Nat := 400)
      (alpha : Nat := 255)
  /-- Codicon `cp` (`Ideil.UI.Codicon`), `size` points square, its top-left at (x, y). -/
  | icon (cp x y size : Nat) (color : Color) (alpha : Nat := 255)
  /-- Clip the following ops to this rectangle (intersected with the clip in force) until
  `unclip`. -/
  | clip (x y w h : Nat)
  /-- End the clip started by the matching `clip`. -/
  | unclip
  /-- The cell tiles (`Screen.tiles`) are drawn here: the ops before it go under them (the cards'
  backgrounds), the ops after it over them. Without it every op is over the cells. -/
  | tiles
  /-- A soft shadow of the rounded rectangle (x, y, w, h, corner `radius`): CSS's
  `box-shadow: 0 0 blur color` (`blur` points: the Gaussian's 2σ), drawn around and under it. -/
  | shadow (x y w h : Nat) (color : Color) (radius blur : Nat) (alpha : Nat := 255)
  /-- The PNG file `path` stretched into the rectangle (x, y, w, h), mipmapped so a picture of 2ⁿ
  times the size stays sharp (the Welcome page's logo mark); nothing when it does not load. Unlike
  `Screen.images` (an image tab's picture, under the chrome) it is drawn in op order. -/
  | image (path : String) (x y w h : Nat)
deriving Repr, BEq, Inhabited

/-- A frame: a grid of cells, the cursor, and the GUI-only drawing hints. -/
structure Screen where
  /-- The width in cells. -/
  cols : Nat
  /-- The height in cells. -/
  rows : Nat
  /-- The cells, row by row (`rows` arrays of `cols` cells). -/
  cells : Array (Array Cell)
  /-- Cursor as (row, col), or `none` to hide it. -/
  cursor : Option (Nat × Nat) := none
  /-- GUI decorations; `Screen.diff` and `Ansi` ignore them. -/
  decos : Array Deco := #[]
  /-- GUI images, drawn over the cells after the decorations. -/
  images : Array ImageDraw := #[]
  /-- The web tabs shown this frame (native views over the cells). -/
  webs : Array WebDraw := #[]
  /-- The pixel chrome (GUI), drawn over everything but the cursor. -/
  chrome : Array ChromeOp := #[]
  /-- (GUI) The canvas drawn tile by tile, 6 numbers each: the source cells (col, row, cols, rows)
  and the window point of their top-left corner; empty: the whole canvas at the origin. -/
  tiles : Array Nat := #[]
  /-- (GUI) The cursor at a window point (top-left), replacing `cursor`'s cell. -/
  cursorPt : Option (Nat × Nat) := none
deriving Inhabited

namespace Screen

/-- An empty frame of `cols` × `rows` blank cells. -/
def blank (cols rows : Nat) : Screen :=
  { cols, rows, cells := Array.replicate rows (Array.replicate cols Cell.blank) }

/-- The cell at row `r`, column `c` (0-based); a blank outside the grid. -/
def get (s : Screen) (r c : Nat) : Cell := (s.cells.getD r #[]).getD c Cell.blank

/-- Set one cell; out-of-range writes are ignored. Overwriting half of a wide glyph with
something else blanks the other half (keeping its style), so the grid never holds a
glyph without its continuation or a stray continuation. -/
def set (s : Screen) (r c : Nat) (cell : Cell) : Screen := Id.run do
  let some row := s.cells[r]? | return s
  if c ≥ row.size then return s
  let old := row[c]!
  -- The row is taken out of the grid (and the grid out of `s`) first, so that both are unshared
  -- and the writes below happen in place: a shared row was copied on every write.
  let mut cells := s.cells
  let s := { s with cells := #[] }
  cells := cells.set! r #[]
  let mut row := row
  if !cell.cont && old.cont && c > 0 then
    row := row.set! (c - 1) { ch := ' ', style := row[c - 1]!.style }
  if !old.cont && charWidth old.ch == 2 && !(charWidth cell.ch == 2 && !cell.cont) &&
      c + 1 < row.size && row[c + 1]!.cont then
    row := row.set! (c + 1) { ch := ' ', style := row[c + 1]!.style }
  return { s with cells := cells.set! r (row.set! c cell) }

/-- The character a cell shows for `ch`: a C0 control or DEL as a space, a C1 control
(U+0080–U+009F) as U+FFFD, a bidirectional or invisible character as its marker
(`Ideil.Core.Invisible.markerOf`), anything else as itself. No character it returns is a control
or changes the direction of the text. -/
def safeChar (ch : Char) : Char :=
  if ch.toNat < 0x20 || ch.toNat == 0x7f then ' '
  else if 0x80 ≤ ch.toNat && ch.toNat < 0xa0 then '\uFFFD'
  else Ideil.Core.Invisible.markerOf ch

/-- Write `text` at (r, c) with `style`, clipped to `maxCols` cells and the screen edge.
Characters go through `safeChar` (controls are shown as spaces or U+FFFD). Each character
advances by `charWidth`: a wide glyph is followed by a continuation cell, zero-width characters
are dropped, and a wide glyph that would not fit before the limit is written as a space. -/
def putStr (s : Screen) (r c : Nat) (text : String) (style : Style := {})
    (maxCols : Nat := 100000) : Screen := Id.run do
  let mut s := s
  let mut col := c
  let limit := min (c + maxCols) s.cols
  for ch in text.toList do
    if col ≥ limit then break
    let ch := safeChar ch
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
