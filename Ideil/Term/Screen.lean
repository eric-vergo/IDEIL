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
`docs/design/editor-buffer.md`).

The GUI-only parts of a `Screen` (`Deco`, `ImageDraw`, `WebDraw`, `ChromeOp`, `tiles`,
`cursorPt`) are drawing hints the GUI replays over the cell canvas; the terminal renderer and
`Screen.diff` ignore them.

## References

* `docs/design/chrome.md`: the decorations.
* `docs/design/pixel-chrome.md`: the pixel chrome.
* `docs/design/math-renderer.md`: the in-memory formula images.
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

/-- GUI-only: the picture of the image file `path` (the bytes `key` names) drawn over the cell
canvas inside the cell rectangle
`x y w h`, centred; `scalePct` 0 = fit with the aspect kept, else percent of its pixel size. The
terminal ignores it. -/
structure ImageDraw where
  /-- The image file. -/
  path : String
  /-- The picture's key in the GUI's texture cache: the SHA-256 of the bytes the tab's probe
  read and the format's extension (`ImageInfo.textureKey`); the picture is decoded from those
  bytes, never from a second read of `path`. -/
  key : String := ""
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
deriving Repr, BEq, Inhabited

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
decorations and images; the terminal ignores them.

The sub-point ops (`rule`, `glyph`, `tile`, `shift`, `bitmap`) take signed coordinates in
hundredths of a point (the unit of `Ideil.UI.UiMetrics`' advances), so a position may be
fractional or lie left of or above the window; the raylib backend draws them on the nearest device
pixel. -/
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
  /-- A filled rectangle at sub-point coordinates: its top-left (x, y) and its size `w × h`, in
  hundredths of a point (a TeX rule: a fraction bar, a box's border or background). The raylib
  backend puts each edge on the nearest device pixel and draws a rule of non-zero size at least one
  device pixel thick, as browsers draw borders. -/
  | rule (x y : Int) (w h : Nat) (color : Color) (alpha : Nat := 255)
  /-- One character `ch` of glyph face `face` (`ChromeOp.faceUi`, `faceEditor`, `faceIcons`, or a
  font file the backend was given, `Backend.glyphFace`) at an em of `size` hundredths of a point,
  its baseline origin at (x, y) hundredths of a point. `mirror`: reflected in the vertical line
  through the origin, so its advance runs leftwards (TeX's `\reflectbox`). -/
  | glyph (x y : Int) (ch : Char) (face size : Nat) (color : Color) (mirror : Bool := false)
      (alpha : Nat := 255)
  /-- The canvas cells `cols × rows` from (`col`, `row`), their top-left at (x, y) hundredths of a
  point: a tile of `Screen.tiles` at a sub-point origin. Unlike those it is drawn in op order, so
  a `clip` in force cuts it and the ops after it are drawn over it. -/
  | tile (col row cols rows : Nat) (x y : Int)
  /-- `op` drawn moved by (`dx`, `dy`) hundredths of a point, as `ChromeOp.translateSub` moves it:
  a whole-point op at a sub-point or a negative position (`translate` gives it for an op its own
  fields cannot place). -/
  | shift (dx dy : Int) (op : ChromeOp)
  /-- The mask the backend stores under `key` (`Backend.memPut`: white pixels whose alpha is the
  coverage of a rendered formula's path), tinted with `color` and drawn at its own pixel size,
  its top-left at (x, y) hundredths of a point on the nearest device pixel; `w × h` is its size in
  hundredths of a point. Nothing when the backend does not hold the key. -/
  | bitmap (key : String) (x y : Int) (w h : Nat) (color : Color) (alpha : Nat := 255)
deriving Repr, BEq, Inhabited

namespace ChromeOp

/-- Glyph face 0: the UI font (`text`'s, regular weight). -/
def faceUi : Nat := 0
/-- Glyph face 1: the editor font (the cells'). -/
def faceEditor : Nat := 1
/-- Glyph face 2: the Codicons (`icon`'s). -/
def faceIcons : Nat := 2
/-- The first glyph face a backend loads from a font file (`Backend.glyphFace`); faces up to
`faceLimit - 1` can be given one, and a face without one draws in the UI font. -/
def faceFile : Nat := 3
/-- One more than the highest glyph face. -/
def faceLimit : Nat := 32

/-- `v` hundredths of a point rounded down to whole points. -/
def floorPt (v : Int) : Int := v / 100
/-- `v` hundredths of a point rounded up to whole points. -/
def ceilPt (v : Int) : Int := -((-v) / 100)

/-- The rectangle `(x0, y0, x1, y1)`, in hundredths of a point, that holds everything `op` draws,
or `none` for an op without an extent of its own (`clip`, `unclip`, the `tiles` marker, and a
`tile`, whose size is the backend's cells). It may be larger than the ink, never smaller: a text
run is taken as at most 2 em a character and 2 em high, a glyph as reaching at most 4 em from its
origin in every direction. -/
def bounds : ChromeOp → Option (Int × Int × Int × Int)
  | .rect x y w h .. | .stroke x y w h .. | .image _ x y w h =>
    some (x * 100, y * 100, (x + w) * 100, (y + h) * 100)
  | .line x0 y0 x1 y1 _ t _ =>
    let pad : Int := (t * 50 : Nat) + 100
    some (min x0 x1 * 100 - pad, min y0 y1 * 100 - pad, max x0 x1 * 100 + pad,
      max y0 y1 * 100 + pad)
  | .text x y t size .. =>
    some (x * 100, y * 100, (x + 2 * size * t.length) * 100, (y + 2 * size) * 100)
  | .icon _ x y size .. => some (x * 100, y * 100, (x + size) * 100, (y + size) * 100)
  | .shadow x y w h _ _ blur _ =>
    let m : Int := (blur * 150 : Nat) + 100
    some (x * 100 - m, y * 100 - m, (x + w) * 100 + m, (y + h) * 100 + m)
  | .rule x y w h .. | .bitmap _ x y w h .. => some (x, y, x + w, y + h)
  | .glyph x y _ _ size .. => some (x - 4 * size, y - 4 * size, x + 4 * size, y + 4 * size)
  | .shift dx dy op => (bounds op).map fun (x0, y0, x1, y1) => (x0 + dx, y0 + dy, x1 + dx, y1 + dy)
  | .clip .. | .unclip | .tiles | .tile .. => none

/-- Whether `op` certainly draws nothing inside the window: its `bounds` end at or left of the
window's left edge or at or above its top edge. -/
def outside (op : ChromeOp) : Bool :=
  match op.bounds with
  | some (_, _, x1, y1) => x1 ≤ 0 || y1 ≤ 0
  | none => false

/-- `op`, a whole-point drawing op (`rect`, `stroke`, `line`, `text`, `icon`, `shadow`, `image`),
moved by (`dx`, `dy`) whole points in its own fields; `none` when a coordinate would fall below 0,
and for every other op. -/
def movePt (dx dy : Int) : ChromeOp → Option ChromeOp
  | .rect x y w h c r a => do
    let (x, y) ← pt2 x y; return .rect x y w h c r a
  | .stroke x y w h c t r a => do
    let (x, y) ← pt2 x y; return .stroke x y w h c t r a
  | .line x0 y0 x1 y1 c t a => do
    let (x0, y0) ← pt2 x0 y0; let (x1, y1) ← pt2 x1 y1; return .line x0 y0 x1 y1 c t a
  | .text x y s size c wt a => do
    let (x, y) ← pt2 x y; return .text x y s size c wt a
  | .icon cp x y size c a => do
    let (x, y) ← pt2 x y; return .icon cp x y size c a
  | .shadow x y w h c r b a => do
    let (x, y) ← pt2 x y; return .shadow x y w h c r b a
  | .image p x y w h => do
    let (x, y) ← pt2 x y; return .image p x y w h
  | _ => none
where
  /-- (x + dx, y + dy) when both stay at or above 0. -/
  pt2 (x y : Nat) : Option (Nat × Nat) :=
    let (x', y') := ((x : Int) + dx, (y : Int) + dy)
    if x' < 0 || y' < 0 then none else some (x'.toNat, y'.toNat)

/-- `op` moved by (`dx`, `dy`) hundredths of a point. An op that then certainly draws nothing in
the window (`outside`) is dropped (`none`); one partly outside is kept for the window's edge, or
the `clip` in force, to cut. A `clip` is never dropped (its `unclip` must still match): it is moved
to the whole points that hold the moved rectangle, cut at the window's top and left edges, and is
empty when nothing of it is left. `unclip` and the `tiles` marker stay as they are. A whole-point
op moved by whole points to where its fields can hold it keeps its constructor; otherwise it is
wrapped in `shift` (a `shift`'s offsets add up, and a total of whole points is unwrapped again when
the op's fields can hold it). The sub-point ops move in their own fields. -/
def translateSub (dx dy : Int) : ChromeOp → Option ChromeOp
  | .clip x y w h =>
    let x0 := max 0 (floorPt ((x : Int) * 100 + dx))
    let y0 := max 0 (floorPt ((y : Int) * 100 + dy))
    let x1 := max x0 (ceilPt ((x + w : Nat) * 100 + dx))
    let y1 := max y0 (ceilPt ((y + h : Nat) * 100 + dy))
    some (.clip x0.toNat y0.toNat (x1 - x0).toNat (y1 - y0).toNat)
  | .unclip => some .unclip
  | .tiles => some .tiles
  | .tile c r cs rs x y => some (.tile c r cs rs (x + dx) (y + dy))
  | .rule x y w h c a => keep (.rule (x + dx) (y + dy) w h c a)
  | .glyph x y ch f size c m a => keep (.glyph (x + dx) (y + dy) ch f size c m a)
  | .bitmap k x y w h c a => keep (.bitmap k (x + dx) (y + dy) w h c a)
  | .shift a b op => translateSub (a + dx) (b + dy) op
  | op => place dx dy op
where
  /-- `op` unless it is `outside`. -/
  keep (op : ChromeOp) : Option ChromeOp := if op.outside then none else some op
  /-- `op` drawn moved by (`ox`, `oy`) hundredths of a point: in its own fields when that is whole
  points it can hold, else in a `shift`; `none` when `outside`. -/
  place (ox oy : Int) (op : ChromeOp) : Option ChromeOp :=
    if ox == 0 && oy == 0 then keep op
    else
      let moved := if ox % 100 == 0 && oy % 100 == 0 then movePt (ox / 100) (oy / 100) op else none
      keep (moved.getD (.shift ox oy op))

/-- `op` moved by (`dx`, `dy`) whole points (`translateSub`): an op wholly outside the window is
dropped, one partly outside is kept for the clip to cut. -/
def translate (dx dy : Int) (op : ChromeOp) : Option ChromeOp :=
  translateSub (dx * 100) (dy * 100) op

/-- The op under a chain of `shift`s and their total offset in hundredths of a point (`(0, 0, op)`
for an op that is not a `shift`). -/
def unshift : ChromeOp → Int × Int × ChromeOp
  | .shift dx dy op => let (a, b, o) := unshift op; (a + dx, b + dy, o)
  | op => (0, 0, op)

/-- Whether `op` is a whole-point drawing op, the kind a backend draws moved by a `shift`
(`Backend.shiftPx`); the others are moved in their own fields (`translateSub`). -/
def wholePt : ChromeOp → Bool
  | .rect .. | .stroke .. | .line .. | .text .. | .icon .. | .shadow .. | .image .. => true
  | _ => false

/-- The bound sub-point coordinates are kept within on their way to a back end that stores them as
signed 32-bit words (`fitSub`): 2^30 hundredths of a point, more than ten million points, far
outside any window, and with room under the word's limit for an op's extent past its origin. -/
def subBound : Int := 1073741824

/-- `op` with its sub-point coordinates (a rule, a glyph, a block of cells, a mask, and a `shift`'s
offsets) where a signed 32-bit word holds them: a rule cut to `subBound` on each side (`none` when
nothing of it is left), any other op whose origin, size or offset lies past the bound dropped
(`none`). Such an op draws nothing in any window, and a coordinate past the word's range would wrap
and land inside it (a formula's kern of millions of points from an opened file). Every other op is
kept as it is. Applied to each op before it is handed to the back end, and to a sub-point op again
once a `shift` moved it in its own fields (`IdeilGui.drawChrome`). -/
def fitSub (op : ChromeOp) : Option ChromeOp :=
  let b := subBound
  let inB (v : Int) : Bool := -b ≤ v && v ≤ b
  match op with
  | .rule x y w h c a =>
    let (x0, x1) := (max x (-b), min (x + w) b)
    let (y0, y1) := (max y (-b), min (y + h) b)
    if x1 ≤ x0 || y1 ≤ y0 then none else some (.rule x0 y0 (x1 - x0).toNat (y1 - y0).toNat c a)
  | .glyph x y _ _ size .. => if inB x && inB y && (size : Int) ≤ b then some op else none
  | .tile _ _ _ _ x y => if inB x && inB y then some op else none
  | .bitmap _ x y w h .. =>
    if inB x && inB y && (w : Int) ≤ b && (h : Int) ≤ b then some op else none
  | .shift .. => let (dx, dy, _) := unshift op; if inB dx && inB dy then some op else none
  | _ => some op

/-- The entries `op` takes in the GUI's op store (`IdeilGui.drawChrome`): a whole-point op under a
`shift` two (the move, then the op), any other op one (a sub-point op under a `shift` is moved in
its own fields), a bare `shift` none. -/
def storeEntries (op : ChromeOp) : Nat :=
  match unshift op with
  | (_, _, .shift ..) => 0
  | (0, 0, _) => 1
  | (_, _, o) => if o.wholePt then 2 else 1

end ChromeOp

/-- GUI-only: a path of a rendered formula to fill into a mask before the frame is drawn (the
shell rasterises it, `Ideil.Core.PathFill`, and stores it as `key`, which a `ChromeOp.bitmap`
draws). Lengths are device pixels: the mask is `w × h` pixels, and the path's viewport lies at
(`vx`, `vy`) in it, `vw × vh` pixels. -/
structure MaskSpec where
  /-- The key the mask is stored under (it names every value below). -/
  key : String
  /-- The SVG path data. -/
  data : String
  /-- The `viewBox` (four numbers). -/
  viewBox : String
  /-- The `preserveAspectRatio`. -/
  aspect : String
  /-- The mask's width, in device pixels. -/
  w : Nat
  /-- The mask's height, in device pixels. -/
  h : Nat
  /-- The viewport's left edge in the mask, in device pixels. -/
  vx : Float
  /-- The viewport's top edge in the mask, in device pixels. -/
  vy : Float
  /-- The viewport's width, in device pixels. -/
  vw : Float
  /-- The viewport's height, in device pixels. -/
  vh : Float
  /-- Drawn reflected within the viewport (TeX's `\reflectbox`). -/
  mirror : Bool := false
  /-- The backing scale it is drawn at, in percent. -/
  dpi : Nat := 100
deriving Repr, BEq, Inhabited

/-- GUI-only: a formula laid out by the TeX renderer, drawn in the cell rectangle `x y w h`
(`place` 1 inline on the row's text baseline, centred in its cells, 5 flush right, 9 flush left;
2 a display block at the left, centred vertically) and cut at `clip` (cells). A display block
whose top rows are scrolled out of its pane is drawn with `y` its first shown row and `above` the
rows of its rectangle over `y`: it is placed as in the whole rectangle, rows `y - above` to
`y + h`, and only what `clip` shows of it is drawn. `ops` draw it with its baseline origin at
(0, 0), in hundredths of a point; an op in the colour `Color.default` takes `color`. The GUI places
it (`Ideil.UI.PxFrame`); the terminal ignores it. -/
structure FormulaDraw where
  /-- The rectangle's left column. -/
  x : Nat
  /-- The rectangle's top row. -/
  y : Nat
  /-- The rectangle's width in cells. -/
  w : Nat
  /-- The rectangle's height in cells. -/
  h : Nat
  /-- How the formula sits in the rectangle: 1, 5, 9 inline (centred, flush right, flush left), 2 a
  display block. -/
  place : Nat := 1
  /-- The rectangle the drawing is clipped to, in cells. -/
  clip : Option (Nat × Nat × Nat × Nat) := none
  /-- The advance width, in hundredths of a point. -/
  width : Nat := 0
  /-- The extent above the baseline, in hundredths of a point. -/
  ascent : Nat := 0
  /-- The extent below the baseline, in hundredths of a point. -/
  descent : Nat := 0
  /-- The drawing ops, from the baseline origin. -/
  ops : Array ChromeOp := #[]
  /-- The masks the `bitmap` ops among `ops` draw. -/
  masks : Array MaskSpec := #[]
  /-- The ink: the colour of the ops in `Color.default`. -/
  color : Color := .default
  /-- The characters of its glyphs that their faces do not have and whose advance the shell has
  not measured yet, as (face name, character): the shell measures them in the font that draws
  them (`IdeilGui.Backend.glyphAdvance`) and lays the formula out again before the frame. -/
  wants : Array (String × Char) := #[]
  /-- The rows of the rectangle above `y`, scrolled out of the pane (a display block, `place` 2):
  the rectangle is rows `y - above` to `y + h`. -/
  above : Nat := 0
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
  /-- (GUI) Cells written into the canvas over the grid's own, every frame: `(row, col, cells)`
  from column `col` of canvas row `row`, a row the window does not show from the grid (an editor
  scrolled by part of a row shows the line after its text from there). Not part of the grid:
  `diff`, the terminal and the probe ignore them. -/
  extra : Array (Nat × Nat × Array Cell) := #[]
  /-- (GUI) The formulas the TeX renderer laid out, drawn over the cells where the frame places
  them (`Ideil.UI.PxFrame.screen` turns them into chrome ops, keeping their masks here for the
  shell). The terminal ignores them. -/
  formulas : Array FormulaDraw := #[]
  /-- (GUI) The formulas `Ideil.UI.PxFrame.screen` left out of the composed frame so that it fits
  the GUI's op store with all of its chrome (0 unless a frame holds hundreds of thousands of
  formula ops); the probe's `store` reports it. -/
  formulasCut : Nat := 0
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

/-- The character a cell shows for `ch`: a C0 control or DEL as its control picture (`␇`, `␛`,
`␡`; a tab as a blank: `Ideil.Core.Invisible.controlShown`), a C1 control (U+0080–U+009F) as
U+FFFD, a bidirectional or invisible character as its marker (`Ideil.Core.Invisible.markerOf`),
anything else as itself. No character it returns is a control or changes the direction of the
text, and none of the marked characters shows as a plain blank or as nothing. -/
def safeChar (ch : Char) : Char :=
  if ch.toNat < 0x20 || ch.toNat == 0x7f then Ideil.Core.Invisible.controlShown ch
  else if 0x80 ≤ ch.toNat && ch.toNat < 0xa0 then '\uFFFD'
  else Ideil.Core.Invisible.markerOf ch

/-- The character an editor cell of the GUI shows for `ch`: as `safeChar`, except that a C1 control
other than U+0085 (NEL, a line break elsewhere) is drawn as the font draws it, as VS Code's editor
draws them; U+0085 shows as U+FFFD, as there. Never for a terminal: written to one, a C1 control is
a control sequence, so the terminal UI's cells keep `safeChar`. Bidirectional and invisible
characters are marked as by `safeChar`. -/
def guiCellChar (ch : Char) : Char :=
  if 0x80 ≤ ch.toNat && ch.toNat < 0xa0 && ch.toNat != 0x85 then ch else safeChar ch

/-- The character a text drawn in a proportional font shows for `ch`: as a cell does (`safeChar`),
and a space other than U+0020 (`Ideil.Core.Invisible.isOtherSpace`) as `␣`, where a hair or thin
space would be a point wide and one name would read as another. -/
def safeTextChar (ch : Char) : Char :=
  if Ideil.Core.Invisible.isOtherSpace ch then Ideil.Core.Invisible.spaceMarker else safeChar ch

/-- `text` with every character as `safeTextChar` shows it: what the GUI draws for a text outside
the cells (the pixel chrome's `ChromeOp.text`, the window's title), so a file name or another
untrusted text holding a bidirectional control or an invisible character shows the same marker
there as in the editor and the terminal, and a space other than U+0020 shows as `␣`. A text
without such characters is unchanged. -/
def safeText (text : String) : String := text.map safeTextChar

/-- Write `text` at (r, c) with `style`, clipped to `maxCols` cells and the screen edge.
Characters go through `safeChar` (a C0 control or DEL as its control picture, a tab as a blank, a
C1 control as U+FFFD, a bidirectional or invisible character as its marker). Each character
advances by `charWidth`: a wide glyph is followed by a continuation cell, zero-width characters
are dropped, and a wide glyph that would not fit before the limit is written as a space. Only
the characters written are read (an iterator over the text, not a list of all of it), so a row
that shows the start of a very long text costs what a short one costs. -/
def putStr (s : Screen) (r c : Nat) (text : String) (style : Style := {})
    (maxCols : Nat := 100000) : Screen := Id.run do
  let mut s := s
  let mut col := c
  let limit := min (c + maxCols) s.cols
  for ch in text.toSlice.chars do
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
