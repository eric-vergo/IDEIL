/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Prim
import IdeilGui.Backend
import Ideil.UI.Draw.Frame

/-!
# The frame lowered to primitives

The raylib backend keeps the stored layers of a frame here (`Store`): the chrome ops, the cell
decorations, the canvas tiles and the cursor. At the end of each frame, `Store.frame` lowers them
to the primitives of `IdeilGui.Prim` and gives their bytes (`IdeilGui.encode`). The C side draws
the bytes in one pass (`c/ideil_gui_pxplay.c`).

The parts of a frame, in their order of draw:

* the chrome ops before the tiles' marker (`ChromeOp.tiles`), if there are some;
* the canvas, tile by tile (`lowerTiles`), or whole at the origin;
* the cell decorations (`lowerDecos`);
* the image tabs (`Prim.images`, the C side's store);
* the chrome ops after the marker, or all of them when there is no marker;
* the cursor (`lowerCursor`).

Each part is balanced (`IdeilGui.balanced`): a part pops every clip that it pushes, and a pop
that finds no clip of the part is dropped. A part that ends with clips pushed pops them.

## Device pixels

`snap` gives the nearest whole device pixel of a coordinate, with a tie away from zero. It is
exact: a coordinate is an integer number of hundredths of a point, and the device pixels per
point are the ratio of the canvas width to the window width (`Geom.num`, `Geom.den`). These
coordinates are snapped: the edges of a rule, the origin of a glyph, the top-left of a canvas
block. The other floats are calculated as the C side calculated them before, in 32-bit floats in
the same order, so that the pixels stay the same.

## Cache

`Store.frame` lowers the chrome, the decorations and the tiles again only when they changed after
the last frame (`Memo`), as `IdeilGui.plan` sends them only when they change. The cursor is
lowered each frame.

## Main definitions

* `snap`, `Geom`: device pixels.
* `PxOp`, `DecoOp`: the stored ops, as the backend gets them.
* `lowerChrome`, `lowerDecos`, `lowerTiles`, `lowerCursor`: the parts as primitives.
* `Store`, `Store.frame`, `Parts.prims`: the frame's state, its bytes and its primitives.
* `withStore`: a backend whose chrome, tiles and cursor go into a `Store`.
-/

namespace IdeilGui.Lower

/-! ### Numbers -/

/-- The nearest integer to `v / d`, a tie away from zero; 0 when `d = 0`. This is how a coordinate
goes onto its device pixel (C's `roundf`, in exact arithmetic). -/
def snap (v : Int) (d : Nat) : Int :=
  if 0 ≤ v then (2 * v + d) / (2 * d) else -((2 * -v + d) / (2 * d))

/-- The low 32 bits of `n` as a signed number (C's conversion of the word to `int32_t`). -/
def i32 (n : Nat) : Int :=
  let w := n % 4294967296
  if w < 2147483648 then w else w - 4294967296

/-- `v` held to the range of a signed 32-bit word (`IdeilGui.subWord`). -/
def clamp32 (v : Int) : Int := max (-2147483648) (min 2147483647 v)

/-- The word of a signed number (two's complement). -/
def word (v : Int) : UInt32 := (v % 4294967296).toNat.toUInt32

/-- An integer as a 32-bit float. -/
def fi (v : Int) : Float32 := Float32.ofInt v

/-- A natural number as a 32-bit float. -/
def fn (n : Nat) : Float32 := n.toFloat32

/-- The UTF-8 bytes of `s` up to its first zero byte, then a zero (a C string). -/
def cstr (s : String) : Array UInt8 :=
  let d := s.toUTF8.data
  (if d.contains 0 then d.takeWhile (· != 0) else d).push 0

/-! ### Geometry -/

/-- The frame's geometry, as the C side has it at the frame's start (`ideil_gui_begin`). -/
structure Geom where
  /-- The window's width in points. -/
  sw : Nat := 0
  /-- The canvas width in pixels (the render width). -/
  gw : Nat := 0
  /-- The canvas height in pixels. -/
  gh : Nat := 0
  /-- The cell width in canvas pixels. -/
  cw : Nat := 1
  /-- The cell height in canvas pixels. -/
  ch : Nat := 1
deriving Repr, DecidableEq, Inhabited

/-- Points per canvas pixel: the window width over the canvas width (1 without a canvas). -/
def Geom.k (g : Geom) : Float32 := if g.gw = 0 then 1 else fn g.sw / fn g.gw

/-- Device pixels per point as a float: `1 / k` (1 when `k` is 0). -/
def Geom.kp (g : Geom) : Float32 := if g.k > 0 then 1 / g.k else 1

/-- The numerator of the device pixels per point: the canvas width, or 1 without a size. -/
def Geom.num (g : Geom) : Nat := if g.sw > 0 ∧ g.gw > 0 then g.gw else 1

/-- The denominator of the device pixels per point: the window width, or 1 without a size. -/
def Geom.den (g : Geom) : Nat := if g.sw > 0 ∧ g.gw > 0 then g.sw else 1

/-- The device pixel of the coordinate `v` hundredths of a point (`snap`). -/
def Geom.snapH (g : Geom) (v : Int) : Int := snap (v * g.num) (100 * g.den)

/-! ### The stored ops -/

/-- One stored chrome op, as the backend gets it (`IdeilGui.Backend`'s pixel-chrome fields, the
color resolved). Points are whole numbers; the sub-point ops (`rule`, `glyph`, `tile`, `shift`,
`mask`) are in signed hundredths of a point. -/
inductive PxOp where
  /-- A filled rectangle, corners of radius `r` (0: square). -/
  | fill (x y w h r : Nat) (rgba : UInt32)
  /-- A rectangle's outline `t` inside, corners of radius `r`. -/
  | stroke (x y w h r t : Nat) (rgba : UInt32)
  /-- A line `t` wide (0: 1). -/
  | line (x0 y0 x1 y1 t : Nat) (rgba : UInt32)
  /-- UI text, the line box's top-left at (`x`, `y`). -/
  | text (x y : Nat) (s : String) (size weight : Nat) (rgba : UInt32)
  /-- Codicon `cp`, `size` points square. -/
  | icon (cp x y size : Nat) (rgba : UInt32)
  /-- A clip, met with the clip in force. -/
  | clip (x y w h : Nat)
  /-- The innermost clip removed. -/
  | unclip
  /-- The place of the canvas tiles among the ops. -/
  | tiles
  /-- A soft shadow, corner radius `r`, `blur`. -/
  | shadow (x y w h r blur : Nat) (rgba : UInt32)
  /-- The image file `path` stretched into the rectangle. -/
  | image (path : String) (x y w h : Nat)
  /-- A rule, each edge on the nearest device pixel. -/
  | rule (x y : Int) (w h : Nat) (rgba : UInt32)
  /-- Glyph `cp` of glyph face `face` at an em of `size`, its baseline origin at (`x`, `y`). -/
  | glyph (x y : Int) (cp face size : Nat) (mirror : Bool) (rgba : UInt32)
  /-- The canvas cells (`col`, `row`, `cols`, `rows`) with their top-left at (`x`, `y`). -/
  | tile (col row cols rows : Nat) (x y : Int)
  /-- The next op, a whole-point op, moved by (`dx`, `dy`). -/
  | shift (dx dy : Int)
  /-- The stored mask `key`, tinted, its top-left at (`x`, `y`). -/
  | mask (key : String) (x y : Int) (rgba : UInt32)
deriving Repr, BEq, Inhabited

/-- True for the tiles' marker. -/
def PxOp.isTiles : PxOp → Bool
  | .tiles => true
  | _ => false

/-- The bytes of the store's text pool that an op takes: its string and a zero, or 0. -/
def PxOp.poolBytes : PxOp → Nat
  | .text _ _ s .. | .image s .. | .mask s .. => (cstr s).size
  | _ => 0

/-- One stored cell decoration, as `IdeilGui.Raylib.packDeco` packs a `Deco`: kind 0 a horizontal
line (`a` row, `b` col, `c` length, `d` edge), 1 a vertical line (`a` col, `b` row, `c` length, `d`
edge), 2 a box, 3 a filled box (`a b c d`: x y w h in cells, `e` the corner radius in points). The
edges are 0 top, 1 bottom, 2 left, 3 right. In `flags`, bit 0 is thick and bit 1 the top corners
only. -/
structure DecoOp where
  /-- The kind (0 to 3). -/
  kind : UInt32
  /-- The first number. -/
  a : UInt32
  /-- The second number. -/
  b : UInt32
  /-- The third number. -/
  c : UInt32
  /-- The edge of a line, or the height of a box. -/
  d : UInt32
  /-- The corner radius of a box. -/
  e : UInt32
  /-- The color. -/
  color : UInt32
  /-- The flags. -/
  flags : UInt32
deriving Repr, BEq, Inhabited

/-! ### Lowering -/

/-- The box of four floats. -/
abbrev bx (x y w h : Float32) : Box := Box.ofFloats x y w h

/-- The outline of the rectangle (`x`, `y`, `w`, `h`), `t` thick inside it, as four rectangles
(top, bottom, left, right), `t` at most half the shorter side; nothing for a thickness of 0. -/
def outline (out : Array Prim) (x y w h t : Float32) (c : UInt32) : Array Prim :=
  let t := if t > w / 2 ∨ t > h / 2 then (if w ≥ h then h / 2 else w / 2) else t
  if t ≤ 0 then out
  else
    out.push (.rect (bx x y w t) c) |>.push (.rect (bx x (y - t + h) w t) c)
      |>.push (.rect (bx x (y + t) t (h - t * 2)) c)
      |>.push (.rect (bx (x - t + w) (y + t) t (h - t * 2)) c)

/-- The canvas cells (`col`, `row`, `cols`, `rows`) with their top-left at (`x`, `y`) hundredths
of a point, put on the nearest device pixel. Nothing for a block that does not lie within the
canvas's rows, and the columns are cut at its right edge. -/
def blitAt (g : Geom) (out : Array Prim) (col row cols rows : Int) (x y : Int) : Array Prim :=
  let k := g.k
  let sx := fi (col * g.cw)
  let sw := fi (cols * g.cw)
  let sh := fi (rows * g.ch)
  let sy := fi (row * g.ch)
  let below := fn g.gh - sy - sh
  let sw := if sx + sw > fn g.gw then fn g.gw - sx else sw
  if sw ≤ 0 ∨ sh ≤ 0 ∨ below < 0 ∨ k ≤ 0 then out
  else
    out.push (.quad texCanvas (bx sx sy sw sh)
      (bx (fi (g.snapH x) * k) (fi (g.snapH y) * k) (sw * k) (sh * k)) 0xFFFFFFFF)

/-- The primitives of one stored op other than a clip, an unclip or a shift, moved by
(`ox`, `oy`) points (a `shift` before it), after `out`. `faces` has bit `f` set for each glyph
face from 3 to 31 that has a font file. These primitives push and pop no clip. -/
def drawOp (g : Geom) (faces : UInt32) (ox oy : Float32) (out : Array Prim) :
    PxOp → Array Prim
  | .fill x y w h r c =>
    let b := bx (fi (i32 x) + ox) (fi (i32 y) + oy) (fi (i32 w)) (fi (i32 h))
    if i32 r ≠ 0 then out.push (.sdf b (fi (i32 r)).toBits 0 c g.kp.toBits)
    else out.push (.rect b c)
  | .stroke x y w h r t c =>
    let (px, py) := (fi (i32 x) + ox, fi (i32 y) + oy)
    if i32 r ≠ 0 then
      out.push (.sdf (bx px py (fi (i32 w)) (fi (i32 h))) (fi (i32 r)).toBits (fi (i32 t)).toBits c
        g.kp.toBits)
    else outline out px py (fi (i32 w)) (fi (i32 h)) (fi (i32 t)) c
  | .line x0 y0 x1 y1 t c =>
    let th := if i32 t ≠ 0 then fi (i32 t) else 1
    out.push (.line (fi (i32 x0) + ox).toBits (fi (i32 y0) + oy).toBits (fi (i32 x1) + ox).toBits
      (fi (i32 y1) + oy).toBits th.toBits c)
  | .text x y s size wt c =>
    out.push (.text (fi (i32 x) + ox).toBits (fi (i32 y) + oy).toBits size.toUInt32 wt.toUInt32 c
      g.kp.toBits (cstr s))
  | .icon cp x y size c =>
    out.push (.icon cp.toUInt32 (fi (i32 x) + ox).toBits (fi (i32 y) + oy).toBits size.toUInt32 c
      g.kp.toBits)
  | .shadow x y w h r blur c =>
    let b := bx (fi (i32 x) + ox) (fi (i32 y) + oy) (fi (i32 w)) (fi (i32 h))
    out.push (.sdf b (fi (i32 r)).toBits (-(fi (i32 blur))).toBits c g.kp.toBits)
  | .image p x y w h =>
    out.push (.image (bx (fi (i32 x) + ox) (fi (i32 y) + oy) (fi (i32 w)) (fi (i32 h))) (cstr p))
  | .rule x y w h c =>
    let (x, y, w, h) := (clamp32 x, clamp32 y, i32 w, i32 h)
    if w ≤ 0 ∨ h ≤ 0 then out
    else
      let (x0, y0, x1, y1) := (g.snapH x, g.snapH y, g.snapH (x + w), g.snapH (y + h))
      let x1 := if x1 ≤ x0 then x0 + 1 else x1
      let y1 := if y1 ≤ y0 then y0 + 1 else y1
      let kp := g.kp
      out.push (.rect (bx (fi x0 / kp) (fi y0 / kp) (fi (x1 - x0) / kp) (fi (y1 - y0) / kp)) c)
  | .glyph x y cp face size m c =>
    let f := i32 face
    let fid : Int :=
      if f < 3 then f else if f < 32 ∧ (faces >>> f.toNat.toUInt32) &&& 1 = 1 then f else 0
    let kp := g.kp
    let px := (fi (i32 size) / 100 * kp * (if fid ≥ 3 then 4 else 1) + 0.5).toInt32.toInt
    if fid < 0 ∨ px ≤ 0 then out
    else
      let lk : Float32 := if fid = 1 then 1 else kp
      out.push (.glyph cp.toUInt32 (word fid) (word px) lk.toBits (word (g.snapH (clamp32 x)))
        (word (g.snapH (clamp32 y))) (if m then 1 else 0) kp.toBits c)
  | .tile col row cols rows x y =>
    blitAt g out (i32 col) (i32 row) (i32 cols) (i32 rows) (clamp32 x) (clamp32 y)
  | .mask key x y c =>
    out.push (.mask (fi (clamp32 x) / 100).toBits (fi (clamp32 y) / 100).toBits c g.kp.toBits
      (cstr key))
  | .clip .. | .unclip | .tiles | .shift .. => out

/-- A segment being lowered: its primitives and the depth of its clips. -/
structure Seg where
  /-- The primitives so far. -/
  out : Array Prim := #[]
  /-- The clips pushed and not popped. -/
  depth : Nat := 0
deriving Inhabited

/-- The segment with the stored op `op` lowered after it, moved by (`ox`, `oy`): a clip pushes,
an unclip pops (nothing when the segment has no clip), any other op draws (`drawOp`). -/
def Seg.add (g : Geom) (faces : UInt32) (ox oy : Float32) (s : Seg) : PxOp → Seg
  | .clip x y w h =>
    { out := s.out.push (.clipPush (bx (fi (i32 x) + ox) (fi (i32 y) + oy) (fi (i32 w))
        (fi (i32 h)))), depth := s.depth + 1 }
  | .unclip => if s.depth = 0 then s else { out := s.out.push .clipPop, depth := s.depth - 1 }
  | op => { s with out := drawOp g faces ox oy s.out op }

/-- The segment's primitives closed: the end of its run of boxes, then a pop for each clip that
it did not pop. -/
def Seg.close (s : Seg) : Array Prim := s.out.push .sdfEnd ++ Array.replicate s.depth .clipPop

/-- The state of `lowerChrome` over the ops. -/
structure ChromeAcc where
  /-- The finished part before the marker. -/
  under : Array Prim := #[]
  /-- The segment being lowered. -/
  cur : Seg := {}
  /-- The move of the next op (after a `shift`). -/
  pending : Option (Float32 × Float32) := none
  /-- True after the first `tiles` marker. -/
  marked : Bool := false
  /-- The ops before the marker. -/
  before : Nat := 0
deriving Inhabited

/-- One stored op added to the state of `lowerChrome`. The first `tiles` marker closes the part
under the tiles (only when an op came before it). A `shift` moves the op after it, whatever that
op is; a shift that is moved draws nothing. -/
def chromeStep (g : Geom) (faces : UInt32) (a : ChromeAcc) (op : PxOp) : ChromeAcc :=
  if !a.marked && op.isTiles then
    let under := if a.before > 0 then a.cur.close else #[]
    { a with under, cur := {}, pending := none, marked := true }
  else
    let before := if a.marked then a.before else a.before + 1
    match a.pending, op with
    | some _, .shift .. => { a with pending := none, before }
    | some (ox, oy), op => { a with cur := a.cur.add g faces ox oy op, pending := none, before }
    | none, .shift dx dy =>
      { a with pending := some (fi (clamp32 dx) / 100, fi (clamp32 dy) / 100), before }
    | none, op => { a with cur := a.cur.add g faces 0 0 op, before }

/-- The stored chrome ops as two parts of primitives: those under the tiles (the ops before the
first `tiles` marker; empty without one) and those over them. -/
def lowerChrome (g : Geom) (faces : UInt32) (ops : Array PxOp) : Array Prim × Array Prim :=
  let a := ops.foldl (chromeStep g faces) {}
  (a.under, a.cur.close)

/-- The primitives of one cell decoration (`DecoOp`), after `out`. A box with top corners only is
drawn taller under a clip to the box, which it pops. -/
def decoPrims (g : Geom) (out : Array Prim) (d : DecoOp) : Array Prim :=
  let k := g.k
  let (cw, ch, kp) := (fi g.cw * k, fi g.ch * k, g.kp)
  let kind := d.kind.toNat % 256
  let edge := if d.kind < 2 then d.d.toNat % 256 else 0
  let flags := d.flags.toNat % 256
  let (a, b, c) := (d.a.toNat % 65536, d.b.toNat % 65536, d.c.toNat % 65536)
  let h := if d.kind < 2 then 0 else d.d.toNat % 65536
  let e := d.e.toNat % 65536
  let t : Float32 := if flags % 2 = 1 then 2 else 1
  if kind = 0 then
    let y := if edge = 0 then fn a * ch + t / 2 else fn (a + 1) * ch - t / 2
    out.push (.line (fn b * cw).toBits y.toBits (fn (b + c) * cw).toBits y.toBits t.toBits d.color)
  else if kind = 1 then
    let x := if edge = 2 then fn a * cw + t / 2 else fn (a + 1) * cw - t / 2
    out.push (.line x.toBits (fn b * ch).toBits x.toBits (fn (b + c) * ch).toBits t.toBits d.color)
  else
    let (rx, ry, rw, rh) := (fn a * cw, fn b * ch, fn c * cw, fn h * ch)
    if kind = 3 then
      if e ≠ 0 then out.push (.sdf (bx rx ry rw rh) (fn e).toBits 0 d.color kp.toBits)
      else out.push (.rect (bx rx ry rw rh) d.color)
    else
      let top := flags / 2 % 2 = 1
      let bh := if top then rh + fn (2 * e + 2) else rh
      let out := if top then out.push (.clipPush (bx rx ry (rw + 1) rh)) else out
      let out :=
        if e ≠ 0 then out.push (.sdf (bx rx ry rw bh) (fn e).toBits t.toBits d.color kp.toBits)
        else outline out rx ry rw bh t d.color
      if top then out.push .clipPop else out

/-- The cell decorations as primitives, then the end of their run of boxes. -/
def lowerDecos (g : Geom) (ds : Array DecoOp) : Array Prim :=
  (ds.foldl (decoPrims g) #[]).push .sdfEnd

/-- The canvas as primitives: tile by tile (`ts`: six numbers for each tile, the source cells
`col row cols rows` and the destination point `x y`, at most `Ideil.UI.Draw.tileStore` tiles),
each moved by (`dx`, `dy`) hundredths of a point; with no tiles, the whole canvas at the
origin. -/
def lowerTiles (g : Geom) (ts : Array Nat) (dx dy : Int) : Array Prim :=
  if ts.isEmpty then
    let k := g.k
    #[.quad texCanvas (bx 0 0 (fn g.gw) (fn g.gh)) (bx 0 0 (fi g.gw * k) (fi g.gh * k))
      0xFFFFFFFF]
  else
    let n := min (ts.size / 6) Ideil.UI.Draw.tileStore
    (List.range n).foldl (init := #[]) fun out i =>
      let t (j : Nat) := (ts[6 * i + j]?.getD 0) % 4294967296
      blitAt g out (i32 (t 0)) (i32 (t 1)) (i32 (t 2)) (i32 (t 3))
        (t 4 * 100 + clamp32 dx) (t 5 * 100 + clamp32 dy)

/-- The cursor of the frame in `color`: at a cell (`cell`), 1 point wide below 2 device pixels a
point and 2 points wide above; else at a window point (`pt`), 2 points wide; else none. -/
def lowerCursor (g : Geom) (cell pt : Option (Nat × Nat)) (color : UInt32) : Array Prim :=
  let k := g.k
  match cell.filter (i32 ·.1 ≥ 0), pt with
  | some (c, r), _ =>
    #[.rect (bx (fi (i32 c * g.cw) * k) (fi (i32 r * g.ch) * k) (if k < 1 then 1 else 2)
      (fi g.ch * k)) color]
  | none, some (x, y) =>
    #[.rect (bx (fn (x % 4294967296)) (fn (y % 4294967296)) 2 (fi g.ch * k)) color]
  | none, none => #[]

/-! ### The frame -/

/-- The lowered parts of a frame. -/
structure Parts where
  /-- The chrome under the tiles. -/
  under : Array Prim := #[]
  /-- The canvas. -/
  tiles : Array Prim := #[]
  /-- The cell decorations. -/
  decos : Array Prim := #[]
  /-- Points per canvas pixel, for the image tabs' layer (the bits of a 32-bit float). -/
  k : UInt32 := 0
  /-- The chrome over the tiles. -/
  over : Array Prim := #[]
  /-- The cursor. -/
  cursor : Array Prim := #[]
deriving Inhabited

/-- The primitives of a frame, in their order of draw. -/
def Parts.prims (p : Parts) : Array Prim :=
  p.under ++ p.tiles ++ p.decos ++ #[.images p.k] ++ p.over ++ p.cursor

/-- The parts of a frame from its stored layers. This is what `Store.frame` gives the bytes of
(with the parts that did not change from its cache). -/
def parts (g : Geom) (faces : UInt32) (ops : Array PxOp) (ds : Array DecoOp) (ts : Array Nat)
    (dx dy : Int) (cell pt : Option (Nat × Nat)) (cursor : UInt32) : Parts :=
  let (under, over) := lowerChrome g faces ops
  { under, over, tiles := lowerTiles g ts dx dy, decos := lowerDecos g ds, k := g.k.toBits,
    cursor := lowerCursor g cell pt cursor }

/-- A value kept with the key it was made from. -/
structure Memo (κ α : Type) where
  /-- The key and the value. -/
  entry : Option (κ × α) := none
deriving Inhabited

/-- The value for `key`: the kept one when the key is the same (`true`), else `make ()`, kept. -/
def Memo.get {κ α : Type} [BEq κ] (m : Memo κ α) (key : κ) (make : Unit → α) :
    α × Memo κ α × Bool :=
  match m.entry with
  | some (k, v) =>
    if k == key then (v, m, true) else let v := make (); (v, ⟨some (key, v)⟩, false)
  | none => let v := make (); (v, ⟨some (key, v)⟩, false)

/-- The stored layers of the frame and the lowered parts kept from the last frame. -/
structure Store where
  /-- The chrome ops. -/
  ops : Array PxOp := Array.mkEmpty Ideil.UI.Draw.opStore
  /-- The pool bytes the ops' strings take (`PxOp.poolBytes`). -/
  pool : Nat := 0
  /-- The ops dropped after the last `chromeClear`: past `Ideil.UI.PxFrame.opMax` ops or
  `Ideil.UI.PxFrame.poolMax` pool bytes. -/
  dropped : Nat := 0
  /-- Changes at each change of `ops`. -/
  opsGen : Nat := 0
  /-- The cell decorations (at most 4096). -/
  decos : Array DecoOp := #[]
  /-- Changes at each change of `decos`. -/
  decoGen : Nat := 0
  /-- The canvas tiles (six numbers for each). -/
  tiles : Array Nat := #[]
  /-- The move of every tile, hundredths of a point (the test hook `guiTileShift`). -/
  shift : Int × Int := (0, 0)
  /-- The cursor at a cell in this frame. -/
  cell : Option (Nat × Nat) := none
  /-- The cursor at a window point in this frame. -/
  point : Option (Nat × Nat) := none
  /-- The cursor color. -/
  cursorColor : UInt32 := 0
  /-- Bit `f` for each glyph face from 3 to 31 with a font file. -/
  faces : UInt32 := 0
  /-- The chrome's parts and the inputs they were lowered from. -/
  chromeMemo : Memo (Nat × Geom × UInt32) (ByteArray × ByteArray) := {}
  /-- The decorations' bytes and their inputs. -/
  decoMemo : Memo (Nat × Geom) ByteArray := {}
  /-- The canvas's bytes and their inputs. -/
  tileMemo : Memo (Array Nat × (Int × Int) × Geom) ByteArray := {}
  /-- The frames whose chrome was lowered (not taken from the cache). -/
  lowered : Nat := 0
deriving Inhabited

namespace Store

/-- The chrome ops forgotten (`Backend.chromeClear`). -/
def chromeClear (s : Store) : Store :=
  let ops := Array.mkEmpty Ideil.UI.Draw.opStore
  { s with ops, pool := 0, dropped := 0, opsGen := s.opsGen + 1 }

/-- One chrome op stored, or dropped and counted when the store is full. -/
def push (s : Store) (op : PxOp) : Store :=
  let n := op.poolBytes
  if s.ops.size ≥ Ideil.UI.PxFrame.opMax ∨ s.pool + n > Ideil.UI.PxFrame.poolMax then
    { s with dropped := s.dropped + 1 }
  else { s with ops := s.ops.push op, pool := s.pool + n, opsGen := s.opsGen + 1 }

/-- The decorations forgotten. -/
def decoClear (s : Store) : Store := { s with decos := #[], decoGen := s.decoGen + 1 }

/-- One decoration stored (at most 4096). -/
def deco (s : Store) (d : DecoOp) : Store :=
  if s.decos.size ≥ 4096 then s else { s with decos := s.decos.push d, decoGen := s.decoGen + 1 }

/-- The parts of the frame that the store's layers lower to for geometry `g` (`parts`). The bytes
of `frame` are the bytes of these parts (`IdeilProofs.Gui.Lower.frame_bytes`). -/
def parts (s : Store) (g : Geom) : Parts :=
  Lower.parts g s.faces s.ops s.decos s.tiles s.shift.1 s.shift.2 s.cell s.point s.cursorColor

/-- The frame's start: no cursor yet. -/
def begin (s : Store) : Store := { s with cell := none, point := none }

/-- The bytes of the frame for geometry `g` (`IdeilGui.encode` of `parts`), and the store with
the lowered parts kept. The chrome, the decorations and the tiles are lowered again only when
they or `g` changed. -/
def frame (s : Store) (g : Geom) : ByteArray × Store :=
  let (ch, chromeMemo, hit) := s.chromeMemo.get (s.opsGen, g, s.faces) fun _ =>
    let (u, o) := lowerChrome g s.faces s.ops
    (encode u, encode o)
  let (dc, decoMemo, _) := s.decoMemo.get (s.decoGen, g) fun _ => encode (lowerDecos g s.decos)
  let (tl, tileMemo, _) := s.tileMemo.get (s.tiles, s.shift, g) fun _ =>
    encode (lowerTiles g s.tiles s.shift.1 s.shift.2)
  let b := ch.1 ++ tl ++ dc ++ encode #[.images g.k.toBits] ++ ch.2
  let b := b ++ encode (lowerCursor g s.cell s.point s.cursorColor)
  let lowered := if hit then s.lowered else s.lowered + 1
  (b, { s with chromeMemo, decoMemo, tileMemo, lowered })

end Store

/-- `b` with its pixel chrome, its tiles and its cursor kept in the store `r` (`Store.push` and the
other changes of `Store`): what the raylib backend lowers at the end of each frame. A glyph face
also goes to `b` (its font is native) and is noted in the store. -/
def withStore (r : IO.Ref Store) (b : Backend) : Backend :=
  let st (f : Store → Store) : IO Unit := r.modify f
  { b with
    chromeClear := st (·.chromeClear)
    chromeStats := do let s ← r.get; return (s.ops.size, s.pool, s.dropped)
    drawUiText := fun x y t size col wt => st (·.push (.text x y t size wt col))
    drawRectPx := fun x y w h col => st (·.push (.fill x y w h 0 col))
    drawRoundRectPx := fun x y w h rad col => st (·.push (.fill x y w h rad col))
    strokeRectPx := fun x y w h rad t col => st (·.push (.stroke x y w h rad t col))
    drawLinePx := fun x0 y0 x1 y1 t col => st (·.push (.line x0 y0 x1 y1 t col))
    drawIcon := fun cp x y size col => st (·.push (.icon cp x y size col))
    clipPx := fun x y w h => st (·.push (.clip x y w h))
    unclipPx := st (·.push .unclip)
    chromeTilesMark := st (·.push .tiles)
    shadowPx := fun x y w h rad bl col => st (·.push (.shadow x y w h rad bl col))
    drawImagePx := fun p x y w h => st (·.push (.image p x y w h))
    drawBitmapSub := fun k x y col => st (·.push (.mask k x y col))
    drawRuleSub := fun x y w h col => st (·.push (.rule x y w h col))
    drawGlyphSub := fun x y ch face size m col => st (·.push (.glyph x y ch.toNat face size m col))
    drawTileSub := fun c rw cs rs x y => st (·.push (.tile c rw cs rs x y))
    shiftPx := fun dx dy => st (·.push (.shift dx dy))
    setTiles := fun ts => st ({ · with tiles := ts })
    drawCursor := fun c rw => st ({ · with cell := some (c, rw) })
    drawCursorPt := fun x y => st ({ · with point := some (x, y) })
    glyphFace := fun f p => do
      b.glyphFace f p
      if 3 ≤ f ∧ f < 32 then
        let bit : UInt32 := 1 <<< f.toUInt32
        st fun s => { s with faces := if p.isEmpty then s.faces &&& ~~~bit else s.faces ||| bit } }

end IdeilGui.Lower
