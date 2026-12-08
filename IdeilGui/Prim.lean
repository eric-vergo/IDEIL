/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

import IdeilGui.TexCmd

/-!
# The drawing primitives of a frame

A frame of the GUI goes to the C side as one `ByteArray` of primitives. Each primitive is one call
of the drawing interface `c/ideil_r.h`: a rectangle, a texture quad, a line, a rounded box, the end
of a run of boxes, a clip push or a clip pop. `IdeilGui.Lower` makes the primitives from the ops of
a frame, with every coordinate final: a glyph, an icon, the glyphs of UI text, a mask and a
picture are quads from their textures, at their device pixels. The C side
(`c/ideil_gui_pxplay.c`) reads the bytes and makes one call for each primitive. It does no
arithmetic other than the decoding.

## The encoding

Every value is a 32-bit word, little-endian (`wordBytes`). A primitive is its code (`Prim.code`),
then the words of its fields (`Prim.args`, `arity` of them, in the order of the constructor). A
coordinate is the bits of a 32-bit float (`Float32.toBits`). A texture is an opaque id
(`IdeilGui.TexCmd.Ids`, or `texCanvas`), which the C side changes into its handle.

## The rules of order

These rules apply to every list that `IdeilGui.Lower` makes. `c/ideil_r.h` states them for its
callers too.

* Every `clipPush` has a `clipPop` later in the same list, and at most `clipKept` clips are pushed
  and not popped at any point (`balanced`). Thus the clip stack is empty at each change of target
  and at the start of each frame, and the C side keeps every clip that the list pushes.
* A list does not change the target. The targets (the window, the 2x frame) and their clears are
  the C side's, before and after the list.
* `sdfEnd` closes each run of `sdf` boxes before the list ends.
* A list does not present. The C side flushes, then presents.

## Main definitions

* `Prim`: the primitives. `Prim.code`, `Prim.args`, `Prim.bytes`: the encoding as a spec.
* `encode`: the bytes of a list, as the GUI sends them. `decode`: the bytes read back.
* `clipKept`, `depthAfter`, `balanced`: the depth of the clip stack after a list, within what the
  C side keeps.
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

/-- The intersection of two boxes, with the arithmetic of the C side's `meet`
(`c/ideil_r_metal_rec.c`): the larger left and top edges, the smaller right and bottom edges, and
no width or height below zero. -/
def Box.meet (a b : Box) : Box :=
  let f := Float32.ofBits
  let (ax, ay, aw, ah, bx, by_, bw, bh) := (f a.x, f a.y, f a.w, f a.h, f b.x, f b.y, f b.w, f b.h)
  let x0 := if ax > bx then ax else bx
  let y0 := if ay > by_ then ay else by_
  let x1 := if ax + aw < bx + bw then ax + aw else bx + bw
  let y1 := if ay + ah < by_ + bh then ay + ah else by_ + bh
  .ofFloats x0 y0 (if x1 > x0 then x1 - x0 else 0) (if y1 > y0 then y1 - y0 else 0)

/-- The texture id of the cell canvas (`g_canvas` of `c/ideil_gui.h`). The texture ids of the
caches never take it (`IdeilGui.TexCmd.canvasId`). -/
def texCanvas : UInt32 := TexCmd.canvasId

/-- One drawing primitive. A field named as a coordinate, a size or a scale holds the bits of a
32-bit float. A color is `0xRRGGBBAA`. `kp` is device pixels per unit.

A list of primitives that the GUI sends obeys the rules of order of `c/ideil_r.h`:

* it pops each clip that it pushes, with at most `clipKept` pushed at a time (`balanced`), because
  the clip stack is one for all targets, must be empty at each change of target, and keeps
  `clipKept` clips;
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
deriving Repr, BEq, DecidableEq, Inhabited

namespace Prim

/-- The code of a primitive: its first word. -/
def code : Prim → UInt32
  | .rect .. => 0 | .quad .. => 1 | .line .. => 2 | .sdf .. => 3 | .sdfEnd => 4
  | .clipPush .. => 5 | .clipPop => 6

/-- The words of a primitive's fields after its code, in the order of the constructor. -/
def args : Prim → List UInt32
  | .rect r c => [r.x, r.y, r.w, r.h, c]
  | .quad t s d c => [t, s.x, s.y, s.w, s.h, d.x, d.y, d.w, d.h, c]
  | .line x0 y0 x1 y1 t c => [x0, y0, x1, y1, t, c]
  | .sdf r rad t c kp => [r.x, r.y, r.w, r.h, rad, t, c, kp]
  | .sdfEnd => []
  | .clipPush r => [r.x, r.y, r.w, r.h]
  | .clipPop => []

end Prim

/-- The number of field words of the primitive with code `c` (0 for an unknown code). -/
def arity (c : UInt32) : Nat :=
  match c.toNat with
  | 0 => 5 | 1 => 10 | 2 => 6 | 3 => 8 | 4 => 0 | 5 => 4 | 6 => 0 | _ => 0

/-- The primitive of code `c` with the field words `as`. The result is `none` when the code is
unknown or the count of the words is not its arity. -/
def Prim.ofArgs (c : UInt32) (as : List UInt32) : Option Prim :=
  match c.toNat, as with
  | 0, [x, y, w, h, col] => some (.rect ⟨x, y, w, h⟩ col)
  | 1, [t, sx, sy, sw, sh, dx, dy, dw, dh, col] =>
    some (.quad t ⟨sx, sy, sw, sh⟩ ⟨dx, dy, dw, dh⟩ col)
  | 2, [x0, y0, x1, y1, t, col] => some (.line x0 y0 x1 y1 t col)
  | 3, [x, y, w, h, rad, t, col, kp] => some (.sdf ⟨x, y, w, h⟩ rad t col kp)
  | 4, [] => some .sdfEnd
  | 5, [x, y, w, h] => some (.clipPush ⟨x, y, w, h⟩)
  | 6, [] => some .clipPop
  | _, _ => none

/-! ### Encoding -/

/-- The four bytes of a word, the lowest first. -/
def wordBytes (w : UInt32) : List UInt8 :=
  [w.toUInt8, (w >>> 8).toUInt8, (w >>> 16).toUInt8, (w >>> 24).toUInt8]

/-- The bytes of one primitive: its code, then its field words. This is the spec of
`Prim.put`. -/
def Prim.bytes (p : Prim) : List UInt8 := wordBytes p.code ++ p.args.flatMap wordBytes

/-- `b` with the four bytes of `w` after it (`wordBytes`). -/
def putWord (b : ByteArray) (w : UInt32) : ByteArray :=
  (((b.push w.toUInt8).push (w >>> 8).toUInt8).push (w >>> 16).toUInt8).push (w >>> 24).toUInt8

/-- `b` with the words `w0 … w3` after it. -/
@[inline] def put4 (b : ByteArray) (w0 w1 w2 w3 : UInt32) : ByteArray :=
  putWord (putWord (putWord (putWord b w0) w1) w2) w3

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

/-- The first primitive of `l`, and the bytes after it. The result is `none` when the bytes do not
start with a whole primitive. -/
def decodeOne (l : List UInt8) : Option (Prim × List UInt8) := do
  let (c, l) ← readWord l
  let (as, l) ← readWords (arity c) l
  let p ← Prim.ofArgs c as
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

/-- The number of clips that the C side keeps on its stack (`c/ideil_r.h`). A push on a full stack
clips, but the C side does not keep it, so the pop after it would drop a clip that it did not
push. -/
def clipKept : Nat := 8

/-- The depth of the clip stack after `p`, from depth `d` (`none`: a pop found the stack empty, a
push found `clipKept` clips on it, or `d` is `none`). -/
def Prim.step (d : Option Nat) (p : Prim) : Option Nat :=
  match p with
  | .clipPush _ => d.bind fun n => if n < clipKept then some (n + 1) else none
  | .clipPop => d.bind fun n => if n = 0 then none else some (n - 1)
  | _ => d

/-- The depth of the clip stack after the primitives `l`, from depth `d`. The result is `none` if a
pop finds the stack empty, or a push finds `clipKept` clips on it. -/
def depthAfter (d : Nat) (l : List Prim) : Option Nat := l.foldl Prim.step (some d)

/-- The primitives `l` pop no clip that they did not push, pop every clip that they push, and never
have more than `clipKept` clips pushed and not popped. -/
def balanced (l : List Prim) : Prop := depthAfter 0 l = some 0

instance (l : List Prim) : Decidable (balanced l) := inferInstanceAs (Decidable (_ = _))

end IdeilGui
