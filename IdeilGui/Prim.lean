/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# The drawing primitives of a frame

A frame of the GUI goes to the C side as one `ByteArray` of primitives. Each primitive is one call
of the drawing interface `c/ideil_r.h` (a rectangle, a texture quad, a line, a rounded box, a clip),
or one call of a native helper that holds a texture cache (UI text, a Codicon, a glyph of the atlas,
an image file, a stored mask, the image tabs). `IdeilGui.Lower` makes the primitives from the ops of
a frame, with every coordinate that has a device-pixel rule already on its device pixel. The C side
(`c/ideil_gui_pxplay.c`) reads the bytes and makes one call for each primitive. It does no
arithmetic other than the decoding.

## The encoding

Every value is a 32-bit word, little-endian (`wordBytes`). A primitive is its code (`Prim.code`),
then the words of its fields (`Prim.args`, `arity` of them, in the order of the constructor). A
primitive with bytes (`hasBytes`: text, an image path, a mask key) then has the count of the bytes
and the bytes. A coordinate is the bits of a 32-bit float (`Float32.toBits`). A texture is an
opaque id (`texCanvas`), which the C side changes into its handle.

## The rules of order

These rules apply to every list that `IdeilGui.Lower` makes. `c/ideil_r.h` states them for its
callers too.

* Every `clipPush` has a `clipPop` later in the same list (`balanced`). Thus the clip stack is
  empty at each change of target and at the start of each frame.
* A list does not change the target. The targets (the window, the 2x frame) and their clears are
  the C side's, before and after the list.
* `sdfEnd` closes each run of `sdf` boxes before the list ends.
* A list does not present. The C side flushes, then presents.

## Main definitions

* `Prim`: the primitives. `Prim.code`, `Prim.args`, `Prim.bytes`: the encoding as a spec.
* `encode`: the bytes of a list, as the GUI sends them. `decode`: the bytes read back.
* `depthAfter`, `balanced`: the depth of the clip stack after a list.
-/

namespace IdeilGui

/-- A rectangle of the current target, as the bits of four 32-bit floats: x, y (the top-left)
and the width and height. -/
structure Box where
  /-- The left edge (the bits of a 32-bit float). -/
  x : UInt32
  /-- The top edge. -/
  y : UInt32
  /-- The width. -/
  w : UInt32
  /-- The height. -/
  h : UInt32
deriving Repr, BEq, DecidableEq, Inhabited

/-- The box of four floats. -/
def Box.ofFloats (x y w h : Float32) : Box := ⟨x.toBits, y.toBits, w.toBits, h.toBits⟩

/-- The texture id of the cell canvas (`g_canvas` of `c/ideil_gui.h`). -/
def texCanvas : UInt32 := 1

/-- One drawing primitive. A field named as a coordinate, a size or a scale holds the bits of a
32-bit float. A color is `0xRRGGBBAA`. `kp` is device pixels per unit.

A list of primitives that the GUI sends obeys the rules of order of `c/ideil_r.h`:

* it pops each clip that it pushes (`balanced`), because the clip stack is one for all targets
  and must be empty at each change of target;
* it changes no target (targets do not nest, and the C side owns them);
* it closes each run of `sdf` boxes with `sdfEnd`, and holds no readback or present in the run;
* it does not present: the C side flushes the list, then presents. -/
inductive Prim where
  /-- `ideil_r_rect`: the box filled. -/
  | rect (r : Box) (rgba : UInt32)
  /-- `ideil_r_quad`: the texels `src` of texture `tex` drawn into `dst`, times `rgba`. -/
  | quad (tex : UInt32) (src dst : Box) (rgba : UInt32)
  /-- `ideil_r_line`: the segment from (`x0`, `y0`) to (`x1`, `y1`), `thick` wide. -/
  | line (x0 y0 x1 y1 thick : UInt32) (rgba : UInt32)
  /-- `ideil_r_sdf`: a rounded box (filled, outlined `thick` inside, or a shadow of blur
  `-thick`). -/
  | sdf (r : Box) (rad thick : UInt32) (rgba : UInt32) (kp : UInt32)
  /-- `ideil_r_sdf_end`: the end of a run of boxes. -/
  | sdfEnd
  /-- `ideil_r_clip_push`: the clip met with the clip in force. -/
  | clipPush (r : Box)
  /-- `ideil_r_clip_pop`: the clip below again. -/
  | clipPop
  /-- UI text (`ideil_gui_uitext`): the UTF-8 `text` and a terminating zero, the line box's
  top-left at (`x`, `y`), em `size` points, `weight`. -/
  | text (x y : UInt32) (size weight rgba kp : UInt32) (text : Array UInt8)
  /-- Codicon `cp` (`ideil_gui_icon_draw`), `size` points square, top-left at (`x`, `y`). -/
  | icon (cp : UInt32) (x y : UInt32) (size rgba kp : UInt32)
  /-- Glyph `cp` of the atlas (`ideil_gui_glyph`): font `face`, raster size `px`, atlas scale
  `lk`. Its origin is at device pixel (`ox`, `oy`) (signed words); `mirror` 1 reflects it. -/
  | glyph (cp face px lk ox oy mirror kp rgba : UInt32)
  /-- The image file at `path` (UTF-8 and a terminating zero) stretched into `r`
  (`ideil_gui_image_px`). -/
  | image (r : Box) (path : Array UInt8)
  /-- The stored mask `key` (UTF-8 and a terminating zero) tinted `rgba`, top-left at (`x`, `y`)
  points (`ideil_imgmem_draw_sub`). -/
  | mask (x y rgba kp : UInt32) (key : Array UInt8)
  /-- The image tabs' layer (`ideil_gui_replay_images`), `k` points per canvas pixel. -/
  | images (k : UInt32)
deriving Repr, BEq, DecidableEq, Inhabited

namespace Prim

/-- The code of a primitive: its first word. -/
def code : Prim → UInt32
  | .rect .. => 0 | .quad .. => 1 | .line .. => 2 | .sdf .. => 3 | .sdfEnd => 4
  | .clipPush .. => 5 | .clipPop => 6 | .text .. => 7 | .icon .. => 8 | .glyph .. => 9
  | .image .. => 10 | .mask .. => 11 | .images .. => 12

/-- The words of a primitive's fields after its code, in the order of the constructor (its bytes
not included). -/
def args : Prim → List UInt32
  | .rect r c => [r.x, r.y, r.w, r.h, c]
  | .quad t s d c => [t, s.x, s.y, s.w, s.h, d.x, d.y, d.w, d.h, c]
  | .line x0 y0 x1 y1 t c => [x0, y0, x1, y1, t, c]
  | .sdf r rad t c kp => [r.x, r.y, r.w, r.h, rad, t, c, kp]
  | .sdfEnd => []
  | .clipPush r => [r.x, r.y, r.w, r.h]
  | .clipPop => []
  | .text x y size wt c kp _ => [x, y, size, wt, c, kp]
  | .icon cp x y size c kp => [cp, x, y, size, c, kp]
  | .glyph cp f px lk ox oy m kp c => [cp, f, px, lk, ox, oy, m, kp, c]
  | .image r _ => [r.x, r.y, r.w, r.h]
  | .mask x y c kp _ => [x, y, c, kp]
  | .images k => [k]

/-- The bytes of a primitive (text, a path, a key), empty for the others. -/
def str : Prim → Array UInt8
  | .text _ _ _ _ _ _ s => s | .image _ s => s | .mask _ _ _ _ s => s | _ => #[]

end Prim

/-- The number of field words of the primitive with code `c` (0 for an unknown code). -/
def arity (c : UInt32) : Nat :=
  match c.toNat with
  | 0 => 5 | 1 => 10 | 2 => 6 | 3 => 8 | 4 => 0 | 5 => 4 | 6 => 0 | 7 => 6 | 8 => 6 | 9 => 9
  | 10 => 4 | 11 => 4 | 12 => 1 | _ => 0

/-- True if the primitive with code `c` has bytes after its fields. -/
def hasBytes (c : UInt32) : Bool := c == 7 || c == 10 || c == 11

/-- The primitive of code `c` with the field words `as` and the bytes `s`. The result is `none`
when the code is unknown or the count of the words is not its arity. -/
def Prim.ofArgs (c : UInt32) (as : List UInt32) (s : Array UInt8) : Option Prim :=
  match c.toNat, as with
  | 0, [x, y, w, h, col] => some (.rect ⟨x, y, w, h⟩ col)
  | 1, [t, sx, sy, sw, sh, dx, dy, dw, dh, col] =>
    some (.quad t ⟨sx, sy, sw, sh⟩ ⟨dx, dy, dw, dh⟩ col)
  | 2, [x0, y0, x1, y1, t, col] => some (.line x0 y0 x1 y1 t col)
  | 3, [x, y, w, h, rad, t, col, kp] => some (.sdf ⟨x, y, w, h⟩ rad t col kp)
  | 4, [] => some .sdfEnd
  | 5, [x, y, w, h] => some (.clipPush ⟨x, y, w, h⟩)
  | 6, [] => some .clipPop
  | 7, [x, y, size, wt, col, kp] => some (.text x y size wt col kp s)
  | 8, [cp, x, y, size, col, kp] => some (.icon cp x y size col kp)
  | 9, [cp, f, px, lk, ox, oy, m, kp, col] => some (.glyph cp f px lk ox oy m kp col)
  | 10, [x, y, w, h] => some (.image ⟨x, y, w, h⟩ s)
  | 11, [x, y, col, kp] => some (.mask x y col kp s)
  | 12, [k] => some (.images k)
  | _, _ => none

/-! ### Encoding -/

/-- The four bytes of a word, the lowest first. -/
def wordBytes (w : UInt32) : List UInt8 :=
  [w.toUInt8, (w >>> 8).toUInt8, (w >>> 16).toUInt8, (w >>> 24).toUInt8]

/-- The bytes of one primitive: its code, its field words, then (`hasBytes`) the count of its
bytes and its bytes. This is the spec of `Prim.put`. -/
def Prim.bytes (p : Prim) : List UInt8 :=
  wordBytes p.code ++ p.args.flatMap wordBytes ++
    (if hasBytes p.code then wordBytes p.str.size.toUInt32 ++ p.str.toList else [])

/-- `b` with the four bytes of `w` after it (`wordBytes`). -/
def putWord (b : ByteArray) (w : UInt32) : ByteArray :=
  (((b.push w.toUInt8).push (w >>> 8).toUInt8).push (w >>> 16).toUInt8).push (w >>> 24).toUInt8

/-- `b` with the words `w0 … w3` after it. -/
@[inline] def put4 (b : ByteArray) (w0 w1 w2 w3 : UInt32) : ByteArray :=
  putWord (putWord (putWord (putWord b w0) w1) w2) w3

/-- `b` with the count of the bytes `s` and the bytes after it. -/
@[inline] def putStr (b : ByteArray) (s : Array UInt8) : ByteArray :=
  putWord b s.size.toUInt32 ++ ⟨s⟩

/-- `b` with the bytes of `p` after it (`Prim.bytes`), word by word with no list in between. -/
def Prim.put (b : ByteArray) : Prim → ByteArray
  | .rect r c => putWord (put4 (putWord b 0) r.x r.y r.w r.h) c
  | .quad t sr d c =>
    putWord (put4 (put4 (putWord (putWord b 1) t) sr.x sr.y sr.w sr.h) d.x d.y d.w d.h) c
  | .line x0 y0 x1 y1 t c => putWord (putWord (put4 (putWord b 2) x0 y0 x1 y1) t) c
  | .sdf r rad t c kp => put4 (put4 (putWord b 3) r.x r.y r.w r.h) rad t c kp
  | .sdfEnd => putWord b 4
  | .clipPush r => put4 (putWord b 5) r.x r.y r.w r.h
  | .clipPop => putWord b 6
  | .text x y size wt c kp s =>
    putStr (putWord (putWord (put4 (putWord b 7) x y size wt) c) kp) s
  | .icon cp x y size c kp => putWord (putWord (put4 (putWord b 8) cp x y size) c) kp
  | .glyph cp f px lk ox oy m kp c =>
    putWord (put4 (put4 (putWord b 9) cp f px lk) ox oy m kp) c
  | .image r s => putStr (put4 (putWord b 10) r.x r.y r.w r.h) s
  | .mask x y c kp s => putStr (put4 (putWord b 11) x y c kp) s
  | .images k => putWord (putWord b 12) k

/-- The bytes of the primitives `ps`, one after the other. This is what the GUI sends to the C side
for a frame. -/
def encode (ps : Array Prim) : ByteArray :=
  ps.foldl Prim.put (ByteArray.emptyWithCapacity (ps.size * 24))

/-! ### Decoding (the tests and the proofs; the C side decodes for the product) -/

/-- The word of the first four bytes of `l` (the lowest first), and the bytes after them. The result
is `none` when `l` has fewer than four. -/
def readWord : List UInt8 → Option (UInt32 × List UInt8)
  | a :: b :: c :: d :: r =>
    some (UInt32.ofNat (a.toNat + 256 * (b.toNat + 256 * (c.toNat + 256 * d.toNat))), r)
  | _ => none

/-- The first `n` words of `l`, and the bytes after them. -/
def readWords : Nat → List UInt8 → Option (List UInt32 × List UInt8)
  | 0, l => some ([], l)
  | n + 1, l => do
    let (w, l) ← readWord l
    let (ws, l) ← readWords n l
    return (w :: ws, l)

/-- The `n` bytes at the start of `l` and the bytes after them (`none` when `l` is shorter). -/
def readBytes (n : Nat) (l : List UInt8) : Option (Array UInt8 × List UInt8) :=
  if n ≤ l.length then some ((l.take n).toArray, l.drop n) else none

/-- The first primitive of `l`, and the bytes after it. The result is `none` when the bytes do not
start with a whole primitive. -/
def decodeOne (l : List UInt8) : Option (Prim × List UInt8) := do
  let (c, l) ← readWord l
  let (as, l) ← readWords (arity c) l
  let (s, l) ← if hasBytes c then do
      let (n, l) ← readWord l
      readBytes n.toNat l
    else pure (#[], l)
  let p ← Prim.ofArgs c as s
  return (p, l)

/-- The primitives of `l`, at most `fuel` of them. The result is `none` when a byte is left over
that does not start a whole primitive. -/
def decodeList : Nat → List UInt8 → Option (List Prim)
  | _, [] => some []
  | 0, _ :: _ => none
  | fuel + 1, l => do
    let (p, r) ← decodeOne l
    let ps ← decodeList fuel r
    return p :: ps

/-- The primitives of `b` (`encode` read back). -/
def decode (b : ByteArray) : Option (Array Prim) :=
  (decodeList b.size b.data.toList).map List.toArray

/-! ### The clip stack -/

/-- The depth of the clip stack after `p`, from depth `d` (`none`: a pop found the stack empty,
or `d` is `none`). -/
def Prim.step (d : Option Nat) (p : Prim) : Option Nat :=
  match p with
  | .clipPush _ => d.map (· + 1)
  | .clipPop => d.bind fun n => if n = 0 then none else some (n - 1)
  | _ => d

/-- The depth of the clip stack after the primitives `l`, from depth `d`. The result is `none` if a
pop finds the stack empty. -/
def depthAfter (d : Nat) (l : List Prim) : Option Nat := l.foldl Prim.step (some d)

/-- The primitives `l` pop no clip that they did not push, and pop every clip that they push. -/
def balanced (l : List Prim) : Prop := depthAfter 0 l = some 0

instance (l : List Prim) : Decidable (balanced l) := inferInstanceAs (Decidable (_ = _))

end IdeilGui
