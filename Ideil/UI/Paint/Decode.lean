/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Paint.Probe
import Ideil.UI.UiText

/-!
# Paint provenance: the decode

A frame and its probe frame are compared element by element (cells and ops, never pixels):

- **elements**, in a fixed order that depends only on the frame's shape (`elemCount`): per cell,
  row by row, the shown background then the shown foreground (swapped under `reverse`; a `cont`
  cell repeats its left neighbour); then every op that carries a colour (`rect`, `stroke`, `line`,
  `text`, `icon`, `shadow`, `rule`, `glyph`, also under a `shift`); then, in a GUI frame without
  pixel chrome, the decorations; then, in a GUI frame that shows the text cursor, the cursor
  (the backend draws it in the palette's cursor colour);
- **the shape gate** (`shapeError?`): both frames have the same size, glyphs, flags, op count, op
  geometry (text, weight and alpha included), decorations and tiles, else `ShapeError`;
- **the value decode** (`decode`): each element of the value probe decodes through the code book
  (after resolving with the probe palette in the GUI) and is accepted only if the slot channel's
  real value, resolved as the backend resolves it, reproduces the real element (substitution);
  otherwise it is `derived` with its known site, or `fixed`;
- **the owner decode** (`decodeOwners`): each element of the owner probe gives its owner, a known
  site or none (`OwnerColumn`), merged into a map with `SlotMap.withOwners`;
- **the reach** (`diffElems`, `diffBoxes`): the elements that differ between two frames.

A frame is a GUI frame when a palette is given (its colours are resolved with it as the raylib
backend does) and a terminal frame when the palette is empty (its colours compared as they are).
The decode builds no strings and keeps lookups in arrays and the code book.

## References

* `docs/decisions/WP7-TH14-provenance.md`: paint provenance.
-/

namespace Ideil.UI.Paint

open Ideil.Term
open Ideil.UI.ThemePalette (wordIn defaultFg defaultBg defaultLine defaultCursor)

/-! ## Frames -/

/-- What places a frame's elements: the UI metrics (text extents) and the cell size in hundredths
of a point (pixel chrome; 0 when cells are the units). -/
structure Frame where
  /-- The UI metrics the frame was drawn with. -/
  ui : UiMetrics := {}
  /-- A cell's width, hundredths of a point. -/
  cellW : Nat := 0
  /-- A cell's height, hundredths of a point. -/
  cellH : Nat := 0
deriving Inhabited

/-- Why two frames do not have the same shape. -/
inductive ShapeError
  /-- The grids differ in size. -/
  | size
  /-- Cell (`row`, `col`) differs in glyph, continuation or a flag. -/
  | cell (row col : Nat)
  /-- The op counts differ. -/
  | opCount (a b : Nat)
  /-- Op `i` differs in geometry, text, weight or alpha. -/
  | op (i : Nat)
  /-- The decorations differ in number or geometry. -/
  | decos
  /-- The tiles differ. -/
  | tiles
  /-- The cursors differ. -/
  | cursor
  /-- An owner column of the wrong length. -/
  | column (want got : Nat)
deriving BEq, Repr, Inhabited

/-- The error as text (test reports, the designer's probe line). -/
def ShapeError.toString : ShapeError → String
  | .size => "grid size differs"
  | .cell r c => s!"cell ({r}, {c}) differs in glyph or flags"
  | .opCount a b => s!"op count {a} vs {b}"
  | .op i => s!"op {i} differs in geometry"
  | .decos => "decorations differ"
  | .tiles => "tiles differ"
  | .cursor => "cursors differ"
  | .column w g => s!"owner column of {g} entries for {w} elements"

instance : ToString ShapeError := ⟨ShapeError.toString⟩

/-- An op without its `shift` wrappers, and the total offset in hundredths of a point. -/
def opBase (op : ChromeOp) : Int × Int × ChromeOp := ChromeOp.unshift op

/-- The colour an op carries, its alpha and the palette default it falls back to; `none` for ops
without one. -/
def opColor (op : ChromeOp) : Option (Color × Nat × Nat) :=
  match (opBase op).2.2 with
  | .rect _ _ _ _ c _ a | .stroke _ _ _ _ c _ _ a | .line _ _ _ _ c _ a | .shadow _ _ _ _ c _ _ a
  | .rule _ _ _ _ c a => some (c, a, defaultBg)
  | .text _ _ _ _ c _ a | .icon _ _ _ _ c a | .glyph _ _ _ _ _ c _ a => some (c, a, defaultFg)
  | _ => none

/-- Whether two ops agree in everything but their colour. -/
def sameOpShape (a b : ChromeOp) : Bool :=
  match a, b with
  | .rect x y w h _ r al, .rect x' y' w' h' _ r' al' =>
    x == x' && y == y' && w == w' && h == h' && r == r' && al == al'
  | .stroke x y w h _ t r al, .stroke x' y' w' h' _ t' r' al' =>
    x == x' && y == y' && w == w' && h == h' && t == t' && r == r' && al == al'
  | .line x0 y0 x1 y1 _ t al, .line x0' y0' x1' y1' _ t' al' =>
    x0 == x0' && y0 == y0' && x1 == x1' && y1 == y1' && t == t' && al == al'
  | .text x y s sz _ wt al, .text x' y' s' sz' _ wt' al' =>
    x == x' && y == y' && s == s' && sz == sz' && wt == wt' && al == al'
  | .icon cp x y sz _ al, .icon cp' x' y' sz' _ al' =>
    cp == cp' && x == x' && y == y' && sz == sz' && al == al'
  | .shadow x y w h _ r bl al, .shadow x' y' w' h' _ r' bl' al' =>
    x == x' && y == y' && w == w' && h == h' && r == r' && bl == bl' && al == al'
  | .rule x y w h _ al, .rule x' y' w' h' _ al' =>
    x == x' && y == y' && w == w' && h == h' && al == al'
  | .glyph x y ch f sz _ m al, .glyph x' y' ch' f' sz' _ m' al' =>
    x == x' && y == y' && ch == ch' && f == f' && sz == sz' && m == m' && al == al'
  | .shift dx dy o, .shift dx' dy' o' => dx == dx' && dy == dy' && sameOpShape o o'
  | o, o' => opColor o == none && o == o'

/-- Whether two decorations agree in everything but their colour. -/
def sameDecoShape (a b : Deco) : Bool :=
  match a, b with
  | .hline r c n e _ t, .hline r' c' n' e' _ t' =>
    r == r' && c == c' && n == n' && e == e' && t == t'
  | .vline c r n e _ t, .vline c' r' n' e' _ t' =>
    r == r' && c == c' && n == n' && e == e' && t == t'
  | .box x y w h _ rad cs, .box x' y' w' h' _ rad' cs' =>
    x == x' && y == y' && w == w' && h == h' && rad == rad' && cs == cs'
  | .boxFill x y w h _ rad, .boxFill x' y' w' h' _ rad' =>
    x == x' && y == y' && w == w' && h == h' && rad == rad'
  | _, _ => false

/-- Whether two cells agree in glyph, continuation and flags. -/
def sameCellShape (a b : Cell) : Bool :=
  a.ch == b.ch && a.cont == b.cont && a.style.bold == b.style.bold &&
    a.style.underline == b.style.underline && a.style.reverse == b.style.reverse &&
    a.style.italic == b.style.italic

/-- Why `a` and `b` differ in shape; `none` when they agree. `gui` compares the decorations too
(the GUI drawn in cells draws them; the terminal ignores them). -/
def shapeError? (a b : Screen) (gui : Bool) : Option ShapeError := Id.run do
  if a.cols != b.cols || a.rows != b.rows || a.cells.size != b.cells.size then return some .size
  for h : r in [0:a.cells.size] do
    let ra := a.cells[r]
    let rb := b.cells[r]!
    if ra.size != rb.size then return some .size
    for h2 : c in [0:ra.size] do
      if !sameCellShape ra[c] rb[c]! then return some (.cell r c)
  if a.chrome.size != b.chrome.size then return some (.opCount a.chrome.size b.chrome.size)
  for h : i in [0:a.chrome.size] do
    if !sameOpShape a.chrome[i] b.chrome[i]! then return some (.op i)
  if gui then
    if a.decos.size != b.decos.size then return some .decos
    for h : i in [0:a.decos.size] do
      if !sameDecoShape a.decos[i] b.decos[i]! then return some .decos
  if a.tiles != b.tiles then return some .tiles
  if a.cursor != b.cursor || a.cursorPt != b.cursorPt then return some .cursor
  return none

/-- A digest of a frame's shape only: its size, glyphs and flags, op count, op geometry, text,
weight and alpha, decorations' geometry and tiles. Equal for a frame and its probe frames. -/
def shapeDigest (scr : Screen) : UInt64 := Id.run do
  let mut h := mixHash (hash scr.cols) (hash scr.rows)
  for row in scr.cells do
    for c in row do
      let st := c.style
      let fl := (if st.bold then 1 else 0) + (if st.underline then 2 else 0) +
        (if st.reverse then 4 else 0) + (if st.italic then 8 else 0) + (if c.cont then 16 else 0)
      h := mixHash h (mixHash (hash c.ch.toNat) (hash fl))
  h := mixHash h (hash scr.chrome.size)
  for op in scr.chrome do
    h := mixHash h (hash (reprStr (match opColor op with
      | some _ => ThemePalette.resolveOp #[] (fun _ => ⟨0, 0, 0⟩) op
      | none => op)))
  for d in scr.decos do
    h := mixHash h (hash (reprStr (ThemePalette.resolveDeco #[] (fun _ => ⟨0, 0, 0⟩) d)))
  return mixHash h (hash scr.tiles)

/-! ## Elements -/

/-- The number of ops of a frame that carry a colour. -/
def colorOps (scr : Screen) : Nat :=
  scr.chrome.foldl (fun n op => if (opColor op).isSome then n + 1 else n) 0

/-- Whether a GUI frame shows the text cursor (drawn by the backend in the palette's cursor
colour). -/
def showsCursor (scr : Screen) : Bool := scr.cursor.isSome || scr.cursorPt.isSome

/-- The number of elements of a frame: two per cell, one per op with a colour and, in a GUI
frame, one per decoration and one for the text cursor. -/
def elemCount (scr : Screen) (gui : Bool) : Nat :=
  2 * scr.cols * scr.rows + colorOps scr +
    (if gui then scr.decos.size + (if showsCursor scr then 1 else 0) else 0)

/-- The palette slot channel behind a palette default: the editor's text or background, or the
decoration line. -/
def defaultSlot (dflt : Nat) : ThemeSlot × Channel :=
  if dflt == defaultFg then (.editor, .fg) else if dflt == defaultLine then (.borderLine, .fg)
  else if dflt == defaultCursor then (.cursor, .fg) else (.editor, .bg)

/-- The palette index of a palette-relative colour (`std`, `bright`, `idx` under 16). -/
def ansiIndex? : Color → Option Nat
  | .std n => some (n % 8)
  | .bright n => some (8 + n % 8)
  | .idx n => if n < 16 then some n else none
  | _ => none

/-- A word's `0xRRGGBB`. -/
@[inline] def rgbPart (w : UInt32) : Nat := (w >>> 8).toNat

/-- The hover mix of `PxTabs.hoverBg`, per channel. -/
def mixHover (f g : Nat) : Nat := (f * 6 + g * 94 + 50) / 100

/-- `PxHover.lighten20`, per channel. -/
def lighten (v : Nat) : Nat := min 255 (v * 6 / 5)

/-- Whether `v` is the hover mix of `e` and some code of `book` (each channel solved for the
code's channel). -/
def hoverMixOfCode (book : CodeBook) (e v : Nat) : Bool := Id.run do
  let (er, eg, eb) := unpack e
  let (r, g, b) := unpack v
  -- the strip's channel values that mix to the given one (at most two each; the editor's share
  -- moves the strip's by at most 17 below `100 t / 94`)
  let cands (ec t : Nat) : Array Nat :=
    (Array.range 19).filterMap fun d =>
      let x := t * 100 / 94 + 1 - min (t * 100 / 94 + 1) d
      if x ≤ 255 && mixHover ec x == t then some x else none
  for x in cands er r do
    for y in cands eg g do
      for z in cands eb b do
        if book.decode.contains (pack x y z) then return true
  return false

/-- Whether `v` is `lighten20` of some code of `book`. -/
def lightenOfCode (book : CodeBook) (v : Nat) : Bool := Id.run do
  let (r, g, b) := unpack v
  let cands (t : Nat) : Array Nat :=
    ((List.range 3).toArray.map fun d => t * 5 / 6 + d).filter fun x => x ≤ 255 && lighten x == t
  for x in cands r do
    for y in cands g do
      for z in cands b do
        if book.decode.contains (pack x y z) then return true
  return false

/-- The probe's editor text code, if it codes it. -/
def editorFgCode (book : CodeBook) : Option Nat := Id.run do
  for (c, (k, ch, _)) in book.decode.toArray do
    if k == .editor && ch == .fg then return some c
  return none

/-- The known site of a computed `.rgb` colour `v` of a probe frame: the tab hover mix of the
editor text's code and another code, a lightened code, or unexplained. -/
def computedSite (book : CodeBook) (edFg? : Option Nat) (v : Nat) : KnownSite :=
  if edFg?.any fun e => hoverMixOfCode book e v then .hoverTint
  else if lightenOfCode book v then .hoverLighten
  else .unexplained

/-- A context for decoding one frame pair. -/
structure Ctx where
  /-- The real frame's palette (empty: a terminal frame). -/
  realPal : Array UInt32
  /-- The probe frame's palette. -/
  probePal : Array UInt32
  /-- The probe's code book. -/
  book : CodeBook
  /-- The probe's editor text code. -/
  edFg? : Option Nat

/-- Whether the frame is a GUI frame (its colours resolved with a palette). -/
@[inline] def Ctx.gui (x : Ctx) : Bool := !x.realPal.isEmpty

/-- Whether a colour is white or black (the two text colours `ThemePalette.controlText` chooses
from). -/
def blackOrWhite : Color → Bool
  | .rgb 255 255 255 | .rgb 0 0 0 => true
  | _ => false

/-- What is drawn at one element: the probe frame's colour `v` and the real frame's `r`, with the
palette default `dflt`, the op's alpha (255 for cells) and whether it is a shadow. -/
def classify (x : Ctx) (v r : Color) (dflt alpha : Nat) (shadow : Bool) : Source :=
  if shadow then .derived .shadow else if alpha < 255 then .derived .alpha else
  if x.gui then
    let wv := rgbPart (wordIn x.probePal v dflt)
    let wr := wordIn x.realPal r dflt
    match x.book.decode.get? wv with
    | some (k, ch, real) =>
      if wordIn x.realPal real dflt == wr then .slot k ch else .derived .branch
    | none =>
      match v with
      | .default =>
        if wordIn x.realPal .default dflt == wr then
          let (k, ch) := defaultSlot dflt
          .viaDefault k ch
        else .derived .branch
      | .rgb .. =>
        if v == r then .fixed r
        -- white or black on a control the theme gives no text colour, chosen against its fill
        -- (`ThemePalette.controlText`): the probe's coded fill can choose the other one
        else if blackOrWhite v && blackOrWhite r then .derived .readable
        else .derived (computedSite x.book x.edFg? wv)
      | .idx n => if n ≥ 16 then .fixed v else
        if wordIn x.realPal v dflt == wr then .ansi n else .derived .branch
      | _ =>
        match ansiIndex? v with
        | some n => if wordIn x.realPal v dflt == wr then .ansi n else .derived .branch
        | none => .fixed v
  else
    match v with
    | .rgb rr gg bb =>
      let pv := pack rr.toNat gg.toNat bb.toNat
      match x.book.decode.get? pv with
      | some (k, ch, real) => if real == r then .slot k ch else .derived .branch
      | none => if v == r then .fixed r else .derived (computedSite x.book x.edFg? pv)
    | .default => if r == .default then .termDefault else .derived .branch
    | .std n => if r == v then .termAnsi (n % 8) else .derived .branch
    | .bright n => if r == v then .termAnsi (8 + n % 8) else .derived .branch
    | .idx n => if r == v then .termAnsi n else .derived .branch

/-- The owner of one element: the probe frame's colour `v`, the real frame's `r`, the palette
default and whether it is a shadow. A colour no code reached is a constant (or, where the program in
the terminal writes, the program's: `decodeOwners`), a computed colour its known site. -/
def classifyOwner (x : Ctx) (v r : Color) (dflt : Nat) (shadow : Bool) : Owner :=
  if shadow then .site .shadow else
  let w := if x.gui then rgbPart (wordIn x.probePal v dflt) else
    match v with | .rgb a b c => pack a.toNat b.toNat c.toNat | _ => 0x1000000
  match x.book.decode.get? w with
  | some (k, ch, _) => .slot k ch
  | none =>
    match v with
    | .rgb .. => if v == r then .site .constant else .site (computedSite x.book x.edFg? w)
    | .default => .none
    | _ => .site .constant

/-! ## Boxes -/

/-- A text op's line box, from the UI metrics. -/
def textBox (m : UiMetrics) (x y size weight : Nat) (t : String) : Box :=
  ⟨x, y, m.widthPt size weight t, m.lineBox size weight⟩

/-- A whole-point coordinate of a hundredths value (negative: 0). -/
private def ptOf (v : Int) : Nat := if v ≤ 0 then 0 else (v / 100).toNat

/-- Where an op paints, in points, before clipping. -/
def opBox (m : UiMetrics) (op : ChromeOp) : Box :=
  let (dx, dy, o) := opBase op
  let b : Box := match o with
    | .rect x y w h .. | .stroke x y w h .. | .shadow x y w h .. => ⟨x, y, w, h⟩
    | .line x0 y0 x1 y1 _ t _ => ⟨min x0 x1, min y0 y1, max x0 x1 - min x0 x1 + t,
        max y0 y1 - min y0 y1 + t⟩
    | .text x y t size _ wt _ => textBox m x y size wt t
    | .icon _ x y size .. => ⟨x, y, size, size⟩
    | .rule x y w h .. => ⟨ptOf x, ptOf y, (w + 99) / 100, (h + 99) / 100⟩
    | .glyph x y _ _ size .. =>
      let e := (size + 99) / 100
      ⟨ptOf (x - 0), ptOf (y - size), e, e⟩
    | _ => ⟨0, 0, 0, 0⟩
  if dx == 0 && dy == 0 then b else
  ⟨ptOf (b.x * 100 + dx), ptOf (b.y * 100 + dy), b.w, b.h⟩

/-- The role of an op's colour. -/
def opRole (op : ChromeOp) : Role :=
  match (opBase op).2.2 with
  | .text _ _ _ size _ wt _ => .text size (wt ≥ 600)
  | .icon .. => .icon
  | .glyph _ _ _ face size .. =>
    if face == ChromeOp.faceIcons then .icon else .text (size / 100) false
  | .line .. | .stroke .. => .line
  | _ => .surface

/-- A decoration's box in cells and its palette default. -/
def decoBox : Deco → Box × Nat
  | .hline r c n .. => (⟨c, r, n, 1⟩, defaultLine)
  | .vline c r n .. => (⟨c, r, 1, n⟩, defaultLine)
  | .box x y w h .. => (⟨x, y, w, h⟩, defaultLine)
  | .boxFill x y w h .. => (⟨x, y, w, h⟩, defaultBg)

/-- A decoration's colour. -/
def decoColor : Deco → Color
  | .hline _ _ _ _ c _ | .vline _ _ _ _ c _ | .box _ _ _ _ c _ _ | .boxFill _ _ _ _ c _ => c

/-- A frame's tiles (6 numbers each): the canvas's (`Screen.tiles`) and the blocks its chrome draws
by `tile` operations (a view that shows a row in part), at their whole point. The one-row
operations are left out: they draw the rows after a view from canvas rows whose grid cells are
another row's (`Screen.extra`), or a fixed row the block already holds. -/
def frameTiles (scr : Screen) : Array Nat :=
  scr.tiles ++ scr.chrome.flatMap fun
    | .tile c r cs rs x y => if rs ≤ 1 then #[] else
      #[c, r, cs, rs, (x / 100).toNat, (y / 100).toNat]
    | _ => #[]

/-- The cells shown: inside a tile of a frame with tiles, every cell otherwise (row by row). -/
def shownCells (scr : Screen) : Array Bool := Id.run do
  if scr.tiles.isEmpty then return Array.replicate (scr.cols * scr.rows) true
  let tiles := frameTiles scr
  let mut out := Array.replicate (scr.cols * scr.rows) false
  for t in [0:tiles.size / 6] do
    let c0 := tiles[6 * t]!
    let r0 := tiles[6 * t + 1]!
    for r in [r0:min scr.rows (r0 + tiles[6 * t + 3]!)] do
      for c in [c0:min scr.cols (c0 + tiles[6 * t + 2]!)] do
        out := out.set! (r * scr.cols + c) true
  return out

/-- Cell (`row`, `col`)'s box in the map's units: points through the tiles, `none` when no tile
shows it; the cell itself when cells are the units. -/
def SlotMap.cellBox? (m : SlotMap) (row col : Nat) : Option Box := Id.run do
  if m.tiles.isEmpty then return some ⟨col, row, 1, 1⟩
  for t in [0:m.tiles.size / 6] do
    let c0 := m.tiles[6 * t]!
    let r0 := m.tiles[6 * t + 1]!
    let cs := m.tiles[6 * t + 2]!
    let rs := m.tiles[6 * t + 3]!
    if c0 ≤ col && col < c0 + cs && r0 ≤ row && row < r0 + rs then
      let x := m.tiles[6 * t + 4]! + (col - c0) * m.cellW / 100
      let y := m.tiles[6 * t + 5]! + (row - r0) * m.cellH / 100
      let x1 := m.tiles[6 * t + 4]! + (col + 1 - c0) * m.cellW / 100
      let y1 := m.tiles[6 * t + 5]! + (row + 1 - r0) * m.cellH / 100
      return some ⟨x, y, x1 - x, y1 - y⟩
  return none

/-- The cell at scene point (`x`, `y`) through the tiles (`col`, `row`); the point itself when
cells are the units. -/
def SlotMap.cellAt? (m : SlotMap) (x y : Nat) : Option (Nat × Nat) := Id.run do
  if m.tiles.isEmpty then return if x < m.cols && y < m.rows then some (x, y) else none
  for t in [0:m.tiles.size / 6] do
    let c0 := m.tiles[6 * t]!
    let r0 := m.tiles[6 * t + 1]!
    let cs := m.tiles[6 * t + 2]!
    let rs := m.tiles[6 * t + 3]!
    let tx := m.tiles[6 * t + 4]!
    let ty := m.tiles[6 * t + 5]!
    if tx ≤ x && ty ≤ y && m.cellW > 0 && m.cellH > 0 then
      let col := c0 + (x - tx) * 100 / m.cellW
      let row := r0 + (y - ty) * 100 / m.cellH
      if col < c0 + cs && row < r0 + rs && col < m.cols && row < m.rows then return some (col, row)
  return none

/-! ## Walking two frames -/

/-- Walk two frames of the same shape element by element, in element order. `f` gets the colour
of `a` and of `b`, the palette default, the alpha (255 for cells), whether the element is a shadow
and whether it is a cell's. A continuation cell repeats its left neighbour's results; under
`reverse` the shown background is the foreground, resolved with the foreground's default. -/
@[specialize] def walk {α : Type} [Inhabited α] (a b : Screen) (gui : Bool)
    (f : Color → Color → Nat → Nat → Bool → Bool → α) : Array α := Id.run do
  let mut out : Array α := Array.mkEmpty (elemCount a gui)
  for h : r in [0:a.cells.size] do
    let ra := a.cells[r]
    let rb := b.cells[r]!
    for h2 : c in [0:ra.size] do
      let x := ra[c]
      if x.cont && c > 0 && out.size ≥ 2 then
        let bg := out[out.size - 2]!
        let fg := out[out.size - 1]!
        out := (out.push bg).push fg
        continue
      let y := rb[c]!
      if x.style.reverse then
        out := out.push (f x.style.fg y.style.fg defaultFg 255 false true)
        out := out.push (f x.style.bg y.style.bg defaultBg 255 false true)
      else
        out := out.push (f x.style.bg y.style.bg defaultBg 255 false true)
        out := out.push (f x.style.fg y.style.fg defaultFg 255 false true)
  for h : i in [0:a.chrome.size] do
    match opColor a.chrome[i], opColor (b.chrome[i]!) with
    | some (ca, al, d), some (cb, _, _) =>
      let shadow := match (opBase a.chrome[i]).2.2 with | .shadow .. => true | _ => false
      out := out.push (f ca cb d al shadow false)
    | _, _ => pure ()
  if gui then
    for h : i in [0:a.decos.size] do
      let (_, d) := decoBox a.decos[i]
      out := out.push (f (decoColor a.decos[i]) (decoColor (b.decos[i]!)) d 255 false false)
    if showsCursor a then out := out.push (f .default .default defaultCursor 255 false false)
  return out

/-! ## The map's skeleton -/

/-- The element of the surface under scene point `(x, y)` for an op of the pass `over`: the
topmost earlier rect of the same pass there, else (over the tiles) the cell's background, else
the topmost under-tile rect, else element `dflt`. -/
def surfaceAt (rects : Array (Box × Nat × Bool)) (m : SlotMap) (over : Bool) (x y dflt : Nat) :
    Nat := Id.run do
  let mut i := rects.size
  while i > 0 do
    i := i - 1
    let (b, e, o) := rects[i]!
    if o == over && b.contains x y then return e
  if over then
    if let some (c, r) := m.cellAt? x y then
      if m.shown.getD (r * m.cols + c) false then return 2 * (r * m.cols + c)
    i := rects.size
    while i > 0 do
      i := i - 1
      let (b, e, o) := rects[i]!
      if !o && b.contains x y then return e
  return dflt

/-- The bucket index over op boxes: per 16-unit band of `y`, the ops meeting it. -/
def buildIndex (ops : Array OpMark) : Array (Array Nat) := Id.run do
  let bands := ops.foldl (fun n o => max n ((o.box.y + o.box.h) / 16 + 1)) 0
  let mut out : Array (Array Nat) := Array.replicate bands #[]
  for h : i in [0:ops.size] do
    let b := ops[i].box
    if b.isEmpty then continue
    for k in [b.y / 16:(b.y + b.h - 1) / 16 + 1] do
      out := out.modify k (·.push i)
  return out

/-- The map of frame `scr` without paints: which cells show ink and are shown, every colour op's
and decoration's box, role, pass and background element, and the index. -/
def skeleton (scr : Screen) (fr : Frame) (gui : Bool) : SlotMap := Id.run do
  let n := scr.cols * scr.rows
  let ink := scr.cells.flatMap fun row => row.map fun c =>
    !c.cont && (c.ch != ' ' || c.style.underline)
  let base : SlotMap :=
    { cols := scr.cols, rows := scr.rows, paints := #[], ink, shown := shownCells scr, ops := #[],
      tiles := frameTiles scr, cellW := if scr.tiles.isEmpty then 0 else fr.cellW,
      cellH := if scr.tiles.isEmpty then 0 else fr.cellH }
  let mut ops : Array OpMark := #[]
  let mut rects : Array (Box × Nat × Bool) := #[]
  let mut clips : List Box := []
  let mut over := !scr.chrome.contains .tiles
  let mut e := 2 * n
  let mut shell := e
  for op in scr.chrome do
    match op with
    | .tiles => over := true
    | .clip x y w h =>
      let b : Box := ⟨x, y, w, h⟩
      clips := (match clips with | c :: _ => c.inter b | [] => b) :: clips
    | .unclip => clips := clips.drop 1
    | _ =>
      if (opColor op).isNone then continue
      let raw := opBox fr.ui op
      let box := match clips with | c :: _ => c.inter raw | [] => raw
      let role := opRole op
      if ops.isEmpty then shell := e
      let edge := match (opBase op).2.2 with | .stroke _ _ _ _ _ t .. => max t 1 | _ => 0
      let bgElem := if role == .surface then e else
        let (cx, cy) := box.centre
        let under := surfaceAt rects base over cx cy shell
        -- an outline drawn apart from the fill it surrounds (a focus ring two points outside a
        -- button) is on what lies under its line, the middle of its left edge
        let apart := edge > 0 && rects.any fun (rb, re, _) => re == under && rb.x ≥ box.x + 2
        if apart then surfaceAt rects base over box.x cy shell else under
      ops := ops.push { box, role, over, elem := e, bgElem, edge }
      match (opBase op).2.2 with
      | .rect .. | .rule .. => rects := rects.push (box, e, over)
      | _ => pure ()
      e := e + 1
  if gui then
    for d in scr.decos do
      let (b, _) := decoBox d
      let role : Role := match d with | .boxFill .. => .surface | _ => .line
      -- a frame's line is on the cells under the middle of its left edge, not its corner (a
      -- menu's frame passes over its selected first row only at its top)
      let bgElem := if role == .surface then e else 2 * ((b.y + b.h / 2) * scr.cols + b.x)
      ops := ops.push { box := b, role, over := true, elem := e, bgElem }
      e := e + 1
    -- the text cursor: a bar at its point, or its cell
    let caret : Option (Box × Nat) := match scr.cursorPt, scr.cursor with
      | some (x, y), _ => some (⟨x, y, 2, max 1 (fr.cellH / 100)⟩,
          surfaceAt rects base true (x + 1) (y + fr.cellH / 200) shell)
      | none, some (r, c) =>
        some (((base.cellBox? r c).getD ⟨c, r, 1, 1⟩), 2 * (r * scr.cols + c))
      | none, none => none
    if let some (b, bgElem) := caret then
      ops := ops.push { box := b, role := .line, over := true, elem := e, bgElem }
  return { base with ops, index := buildIndex ops }

/-! ## Decoding -/

/-- The decode context of a frame pair. -/
def Ctx.of (realPal probePal : Array UInt32) (book : CodeBook) : Ctx :=
  { realPal, probePal, book, edFg? := editorFgCode book }

/-- Decode the value probe of one frame: each element of `value` decodes through `vb` (after
resolving with `probePal` in the GUI) and is accepted only if the real theme's value of that slot
channel, resolved with `realPal` as the backend resolves it, reproduces the element of `real`
(substitution); otherwise it is `derived` (with its known site) or `fixed`. Owners are pending. A
GUI frame is resolved with the palettes; give empty palettes for a terminal frame. -/
def decode (real value : Screen) (vb : CodeBook) (realPal probePal : Array UInt32) (fr : Frame) :
    Except ShapeError SlotMap := do
  let gui := !realPal.isEmpty
  if let some e := shapeError? real value gui then throw e
  let x := Ctx.of realPal probePal vb
  let paints := walk real value gui fun r v d al sh _ =>
    ({ drawn := classify x v r d al sh } : Paint)
  return { skeleton real fr gui with paints }

/-- Decode the owner probe of one frame to its owner column; `real` is used for the shape gate.
`probePal` is the owner probe's palette in the GUI, empty in the terminal; `program` are the cell
rectangles where a program writes (the terminal panel's body), whose constant colours are the
program's. -/
def decodeOwners (real owner : Screen) (ob : CodeBook) (probePal : Array UInt32)
    (program : Array Box := #[]) : Except ShapeError OwnerColumn := do
  let gui := !probePal.isEmpty
  if let some e := shapeError? real owner gui then throw e
  let x := Ctx.of probePal probePal ob
  let mut col := walk real owner gui fun r v d _ sh _ => classifyOwner x v r d sh
  for b in program do
    for row in [b.y:min real.rows (b.y + b.h)] do
      for c in [b.x:min real.cols (b.x + b.w)] do
        for e in [2 * (row * real.cols + c):2 * (row * real.cols + c) + 2] do
          if col[e]? == some (.site .constant) then col := col.set! e (.site .program)
  return col

/-- The map with the owner job's column merged in (no re-decode); unchanged when the column does
not fit the map. -/
def SlotMap.withOwners (m : SlotMap) (o : OwnerColumn) : SlotMap :=
  if o.size != m.paints.size then m else
  { m with paints := m.paints.zipWith (fun p w => { p with owner := w }) o, owned := true }

/-! ## Reach -/

/-- The elements of `a` that differ in `b` (shown cells only; a cell's foreground only where it
shows ink), resolved with each frame's palette in the GUI. -/
def diffElems (a b : Screen) (palA palB : Array UInt32) : Except ShapeError (Array Nat) := do
  let gui := !palA.isEmpty
  if let some e := shapeError? a b gui then throw e
  let diff := walk a b gui fun ca cb d _ _ _ =>
    if gui then wordIn palA ca d != wordIn palB cb d else ca != cb
  let shown := shownCells a
  let n := a.cols * a.rows
  let mut out : Array Nat := #[]
  for h : i in [0:diff.size] do
    if !diff[i] then continue
    if i < 2 * n then
      let j := i / 2
      if !shown.getD j false then continue
      if i % 2 == 1 then
        let c := a.get (j / a.cols) (j % a.cols)
        if c.cont || (c.ch == ' ' && !c.style.underline) then continue
    out := out.push i
  return out

/-- Boxes merged: runs of boxes side by side on one band become one, then equal runs one above
the other; in reading order. -/
def mergeBoxes (bs : Array Box) : Array Box := Id.run do
  let sorted := bs.qsort fun a b => a.y < b.y || (a.y == b.y && a.x < b.x)
  let mut rowRuns : Array Box := #[]
  for b in sorted do
    if b.isEmpty then continue
    match rowRuns.back? with
    | some l =>
      if l.y == b.y && l.h == b.h && b.x ≤ l.x + l.w then
        rowRuns := rowRuns.pop.push { l with w := max (l.x + l.w) (b.x + b.w) - l.x }
      else if l.covers b then pure ()
      else rowRuns := rowRuns.push b
    | none => rowRuns := rowRuns.push b
  let mut out : Array Box := #[]
  for b in rowRuns do
    match out.findIdx? fun o => o.x == b.x && o.w == b.w && o.y + o.h == b.y with
    | some i => out := out.modify i fun o => { o with h := o.h + b.h }
    | none => out := out.push b
  return out.qsort fun a b => a.y < b.y || (a.y == b.y && a.x < b.x)

/-- The box of element `i` of a map: its cell's (`none` when the cell is not shown) or its op's. -/
def SlotMap.elemBox? (m : SlotMap) (i : Nat) : Option Box :=
  let n := m.cols * m.rows
  if i < 2 * n then
    let j := i / 2
    if m.shown.getD j false then m.cellBox? (j / max m.cols 1) (j % max m.cols 1) else none
  else (m.ops[i - 2 * n]?).map (·.box)

/-- The elements of `real` that differ in `nudged`, as merged boxes in reading order (points in a
frame with tiles, cells otherwise). -/
def diffBoxes (real nudged : Screen) (realPal nudgedPal : Array UInt32) (fr : Frame) :
    Except ShapeError (Array Box) := do
  let es ← diffElems real nudged realPal nudgedPal
  let m := skeleton real fr (!realPal.isEmpty)
  return mergeBoxes (es.filterMap m.elemBox?)

/-! ## Queries -/

/-- What paints scene cell (`col`, `row`). -/
def SlotMap.atCell? (m : SlotMap) (col row : Nat) : Option Mark :=
  if col < m.cols && row < m.rows then some (m.cellMark (row * m.cols + col)) else none

/-- What paints scene point (`x`, `y`): the topmost op over the cells there, then the cell, then
the topmost op under the cells (in the map's units: points with tiles, cells otherwise). An outline
paints only its line (`OpMark.hits`), so the cells inside a card's border answer for themselves. -/
def SlotMap.at? (m : SlotMap) (x y : Nat) : Option Mark := Id.run do
  let band := m.index.getD (y / 16) #[]
  let mut i := band.size
  while i > 0 do
    i := i - 1
    let o := m.ops[band[i]!]!
    if o.over && o.hits x y then return some (m.opMark o)
  if let some (c, r) := m.cellAt? x y then
    if m.shown.getD (r * m.cols + c) false then return m.atCell? c r
  i := band.size
  while i > 0 do
    i := i - 1
    let o := m.ops[band[i]!]!
    if !o.over && o.hits x y then return some (m.opMark o)
  return none

/-- Whether a paint is owned by slot channel `k`/`ch`. -/
def Paint.ownedBy (p : Paint) (k : ThemeSlot) (ch : Channel) : Bool := p.owner == .slot k ch

/-- The places where slot channel `k`/`ch` is the owner, as merged boxes in reading order. -/
def SlotMap.regions (m : SlotMap) (k : ThemeSlot) (ch : Channel) : Array Box := Id.run do
  let mut out : Array Box := #[]
  for j in [0:m.cols * m.rows] do
    if !m.shown.getD j false then continue
    let own := (m.paints.getD (2 * j) default).ownedBy k ch ||
      (m.ink.getD j false && (m.paints.getD (2 * j + 1) default).ownedBy k ch)
    if own then
      if let some b := m.cellBox? (j / m.cols) (j % m.cols) then out := out.push b
  for o in m.ops do
    if (m.paints.getD o.elem default).ownedBy k ch then out := out.push o.box
  return mergeBoxes out

/-- The distinct marks of the shown cells and the ops, each at its first place, in reading
order. -/
def SlotMap.steps (m : SlotMap) : Array (Box × Mark) := Id.run do
  let mut out : Array (Box × Mark) := #[]
  for j in [0:m.cols * m.rows] do
    if !m.shown.getD j false then continue
    let mk := m.cellMark j
    if out.any (·.2 == mk) then continue
    if let some b := m.cellBox? (j / m.cols) (j % m.cols) then out := out.push (b, mk)
  for o in m.ops do
    let mk := m.opMark o
    if o.box.isEmpty || out.any (·.2 == mk) then continue
    out := out.push (o.box, mk)
  return out.qsort fun a b => a.1.y < b.1.y || (a.1.y == b.1.y && a.1.x < b.1.x)

end Ideil.UI.Paint
