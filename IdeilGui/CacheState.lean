/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Atlas
import IdeilGui.MaskStore
import IdeilGui.TexCmd

/-!
# The texture caches' state

Pure. The caches of the window (`IdeilGui.Caches`) as one value: the glyph atlas
(`IdeilGui.Atlas`), the store of the formulas' masks and the store of the pictures
(`IdeilGui.MaskStore`), the texture ids that they share (`IdeilGui.TexCmd.Ids`), and the text
metrics that CoreText gave. Each change here gives the new state and the texture commands that
carry it out on the native side.

The lowering of a frame (`IdeilGui.Lower`) reads only the `View` of the state: the glyph table,
the text metrics, the texture of each mask and picture, and a generation. Each change of the view
makes a new generation, so a frame that was lowered for an older generation is lowered again. A
use of a mask or a picture (`State.touch`) changes the order of eviction only, not the view.

## Main definitions

* `Req`: a glyph that the lowering needs, and its key in the table.
* `View`: what the lowering reads.
* `State`: the caches.
* `State.glyphs`: rasterized glyphs put in the atlas.
* `State.maskPut`, `State.picturePut`: a mask or a picture put, and the textures that its store
  dropped freed (`State.freeDropped`).
-/

namespace IdeilGui.CacheState

open IdeilGui.TexCmd

/-- A glyph that the lowering needs: code point `cp` of font `fid` (0 the UI font, 1 the editor's,
2 the Codicons, 3 to 31 the glyph faces) at `size` device pixels per em (quarter pixels for the
glyph faces), rasterized at `k` device pixels per point, at `weight`. -/
structure Req where
  /-- The code point. -/
  cp : UInt32
  /-- The size: device pixels per em, or quarter pixels for a glyph face. -/
  size : Nat
  /-- Device pixels per point of the raster. -/
  k : Float32
  /-- The weight (400 regular, 700 bold). -/
  weight : Nat
  /-- The font. -/
  fid : Nat
deriving Inhabited

/-- The weight class of a key: 0 below 500, 1 below 650, else 2. -/
def weightClass (w : Nat) : Nat := if w ≥ 650 then 2 else if w ≥ 500 then 1 else 0

/-- The key of the glyph table for `r`, without its code point: the size, the weight class and
the font in one word. -/
def Req.key (r : Req) : UInt32 := ((r.size * 4 + weightClass r.weight) * 32 + r.fid).toUInt32

/-- The em of the raster of `r` in points: its size (a quarter of it for a glyph face) over `k`. -/
def Req.pt (r : Req) : Float32 :=
  (if r.fid ≥ 3 then r.size.toFloat32 / 4 else r.size.toFloat32) / r.k

/-- The key of `r` in the glyph table (`Atlas.keyOf`). -/
def Req.tableKey (r : Req) : UInt64 := Atlas.keyOf r.cp r.key

/-- The numbers of the editor font: its em in canvas pixels, and the height of its line box and
its ascent there (the bits of 32-bit floats). -/
structure Mono where
  /-- The em in canvas pixels (0: no editor font yet). -/
  em : Nat := 0
  /-- The height of the line box. -/
  box : Float32 := 0
  /-- The ascent. -/
  asc : Float32 := 0
deriving Inhabited

/-- What the lowering of a frame reads of the caches. -/
structure View where
  /-- The glyph table (`Atlas.Cache.table`). -/
  glyphs : Std.TreeMap UInt64 Atlas.Glyph := {}
  /-- `(size <<< 32) ||| weight` ↦ the line box and the ascent of the UI text at that em and
  weight (a weight of 1000 or more: the editor font). -/
  metrics : Std.TreeMap UInt64 (Float32 × Float32) := {}
  /-- Mask key ↦ its texture id, width and height. -/
  masks : Std.TreeMap String (UInt32 × Nat × Nat) := {}
  /-- Picture key or path ↦ its texture id, width and height (0 × 0 when it did not decode). -/
  pictures : Std.TreeMap String (UInt32 × Nat × Nat) := {}
  /-- The editor font. -/
  mono : Mono := {}
  /-- The Codicons font is loaded. -/
  icons : Bool := false
  /-- Changes at each change of the other fields. -/
  gen : Nat := 0
deriving Inhabited

/-- The glyph of `r`; the default glyph (no page, advance -1) when the table does not hold it. -/
def View.glyph (v : View) (r : Req) : Atlas.Glyph := v.glyphs[r.tableKey]?.getD {}

/-- The key of the text metrics of em `size` and `weight`. -/
def metricKey (size weight : Nat) : UInt64 := size.toUInt64 <<< 32 ||| weight.toUInt64

/-- The caches, with the texture ids they share. -/
structure State where
  /-- The glyph atlas. -/
  atlas : Atlas.Cache := {}
  /-- The masks of the formulas. -/
  masks : MaskStore.Store := {}
  /-- The pictures of the image tabs and of the chrome, by key or path. -/
  pictures : MaskStore.Store := MaskStore.pictures
  /-- The free texture ids. -/
  ids : Ids := {}
  /-- What the lowering reads. -/
  view : View := {}
deriving Inhabited

/-- The 32-bit word at byte `i` of `b`, least significant byte first (0 past the end). -/
def wordAt (b : ByteArray) (i : Nat) : UInt32 :=
  (b.get! i).toUInt32 ||| (b.get! (i + 1)).toUInt32 <<< 8 ||| (b.get! (i + 2)).toUInt32 <<< 16 |||
    (b.get! (i + 3)).toUInt32 <<< 24

/-- A 32-bit word read as a signed number. -/
def signed (w : UInt32) : Int := if w < 0x80000000 then w.toNat else (w.toNat : Int) - 2 ^ 32

/-- `v` changed by `f`, in a new generation. -/
def View.bump (v : View) (f : View → View) : View := { f v with gen := v.gen + 1 }

/-- `s` with the textures that its stores dropped freed: their commands added to `cmds`, their ids
given back and their keys taken out of the view. -/
def State.freeDropped (s : State) (cmds : Cmds) : State × Cmds := Id.run do
  let (fm, masks) := s.masks.takeFreed
  let (fp, pictures) := s.pictures.takeFreed
  let mut s := { s with masks, pictures }
  let mut cmds := cmds
  for (i, k) in fm do
    cmds := cmds.free i
    s := { s with ids := s.ids.give i,
                  view := s.view.bump fun v => { v with masks := v.masks.erase k } }
  for (i, k) in fp do
    cmds := cmds.free i
    s := { s with ids := s.ids.give i,
                  view := s.view.bump fun v => { v with pictures := v.pictures.erase k } }
  return (s, cmds)

/-- `s` with the picture `img` (as `rlImageDecode` gives it; empty when it did not decode) put under
`key`, sampled by `filter`, and the commands. The key gets a texture id also when the picture did
not decode: the lowering then draws nothing for it, and Lean does not decode it again. -/
def State.picturePut (s : State) (key : String) (img : ByteArray) (filter : UInt32 := bilinear) :
    State × Cmds :=
  let (id?, ids) := s.ids.take
  let id := id?.getD 0
  let (w, h) := if img.size < 8 then (0, 0) else ((wordAt img 0).toNat, (wordAt img 4).toNat)
  let pictures := s.pictures.put key 0 (id != 0) id
  if pictures.refused != s.pictures.refused then ({ s with pictures }, {}) else
  let (s, cmds) := State.freeDropped { s with pictures, ids } {}
  let cmds :=
    if img.size < 8 then cmds
    else ((cmds.new id w.toUInt32 h.toUInt32 rgba8 (img.extract 8 img.size)).filter id filter).clamp
      id
  ({ s with view := s.view.bump fun v => { v with pictures := v.pictures.insert key (id, w, h) } },
    cmds)

/-- `s` with the RGBA pixels `px` (`w × h`) put as the mask `key` (`MaskStore.Store.put`), the
commands, and the texture id of the mask (0 when the store refused it). -/
def State.maskPut (s : State) (key : String) (px : ByteArray) (w h : Nat) : State × Cmds × UInt32 :=
  let n := w * h * 4
  let (id?, ids) := s.ids.take
  let id := id?.getD 0
  let masks := s.masks.put key n (px.size ≥ n && n > 0 && id != 0) id
  if masks.refused != s.masks.refused then ({ s with masks }, {}, 0) else
  let (s, cmds) := State.freeDropped { s with masks, ids } {}
  let px := if px.size == n then px else px.extract 0 n
  let cmds := (((cmds.new id w.toUInt32 h.toUInt32 rgba8 px).filter id bilinear).clamp id)
  ({ s with view := s.view.bump fun v => { v with masks := v.masks.insert key (id, w, h) } },
    cmds, id)

/-- The words of the requests `rs` for the native rasterizer (`IdeilGui.Caches.rlGlyphRaster`):
for each, the code point, its em in points and `k` (the bits of 32-bit floats), the weight and
the font. -/
def rasterReq (rs : Array Req) : ByteArray :=
  rs.foldl (init := ByteArray.emptyWithCapacity (20 * rs.size)) fun b r =>
    ([r.cp, r.pt.toBits, r.k.toBits, r.weight.toUInt32, r.fid.toUInt32] : List UInt32).foldl
      (fun (b : ByteArray) (w : UInt32) =>
        (((b.push w.toUInt8).push (w >>> 8).toUInt8).push (w >>> 16).toUInt8).push
        (w >>> 24).toUInt8) b

/-- `s` with the glyphs `rs` put in the atlas, as the native rasterizer gave them in `out` (for each
request: whether a font has it, the advance's bits, the width, the height, the signed offsets of
the bitmap, the count of the bytes of the mask (`w × h`, or 0 for a blank glyph), then those bytes
and zeros to a whole word), and the commands. A
request that the table holds already, or that `out` does not cover, changes nothing. -/
def State.glyphs (s : State) (rs : Array Req) (out : ByteArray) : State × Cmds := Id.run do
  let mut s := s
  let mut cmds : Cmds := {}
  let mut i := 0
  for r in rs do
    if i + 28 > out.size then break
    let w (j : Nat) := wordAt out (i + 4 * j)
    let n := (w 6).toNat
    let ras : Atlas.Raster :=
      { ok := w 0 != 0, adv := w 1, w := (w 2).toNat, h := (w 3).toNat, ox := signed (w 4),
        oy := signed (w 5), mask := out.extract (i + 28) (i + 28 + n) }
    i := i + 28 + (n + 3) / 4 * 4
    if s.atlas.table.contains r.tableKey then continue
    let (atlas, ids, c) := s.atlas.add r.cp r.key ras s.ids
    cmds := ⟨cmds.bytes ++ c.bytes⟩
    s := { s with atlas, ids }
  return ({ s with view := s.view.bump fun v => { v with glyphs := s.atlas.table } }, cmds)

/-- `s` with the atlas emptied (a glyph face changed), and the commands. -/
def State.clearAtlas (s : State) : State × Cmds :=
  let (atlas, ids, cmds) := s.atlas.clear s.ids
  ({ s with atlas, ids, view := s.view.bump fun v => { v with glyphs := atlas.table } }, cmds)

/-- `s` with a use of the mask `key` (`picture` false) or of the picture `key` noted. The view
does not change. -/
def State.touch (s : State) (picture : Bool) (key : String) : State :=
  if picture then { s with pictures := s.pictures.touch key }
  else { s with masks := s.masks.touch key }

end IdeilGui.CacheState
