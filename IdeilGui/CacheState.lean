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
(`IdeilGui.MaskStore`), the texture ids that they share (`IdeilGui.TexCmd.Ids`), and the names of
the textures. Each change here gives the new state and the texture commands that carry it out on
the native side.

## Main definitions

* `State`: the caches.
* `State.maskPut`, `State.picturePut`: a mask or a picture put, and the textures that its store
  dropped freed (`State.freeDropped`).
* `State.glyph`: a glyph that the drawing code asked for.
-/

namespace IdeilGui.CacheState

open IdeilGui.TexCmd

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
  /-- Texture id ↦ (true for a picture, false for a mask; its key), for the draws noted. -/
  names : Std.HashMap UInt32 (Bool × String) := {}
deriving Inhabited

/-- The 32-bit word at byte `i` of `b`, least significant byte first (0 past the end). -/
def wordAt (b : ByteArray) (i : Nat) : UInt32 :=
  (b.get! i).toUInt32 ||| (b.get! (i + 1)).toUInt32 <<< 8 ||| (b.get! (i + 2)).toUInt32 <<< 16 |||
    (b.get! (i + 3)).toUInt32 <<< 24

/-- A 32-bit word read as a signed number. -/
def signed (w : UInt32) : Int := if w < 0x80000000 then w.toNat else (w.toNat : Int) - 2 ^ 32

/-- `s` with the textures that its stores dropped freed: their commands added to `cmds`, their ids
given back and their names forgotten. -/
def State.freeDropped (s : State) (cmds : Cmds) : State × Cmds := Id.run do
  let (fm, masks) := s.masks.takeFreed
  let (fp, pictures) := s.pictures.takeFreed
  let mut s := { s with masks, pictures }
  let mut cmds := cmds
  for i in fm ++ fp do
    cmds := cmds.free i
    s := { s with ids := s.ids.give i, names := s.names.erase i }
  return (s, cmds)

/-- `s` with the picture `img` (as `rlImageDecode` gives it; empty when it did not decode) put under
`key`, and the commands. The key gets a texture id also when the picture did not decode: the
drawing code then draws nothing for it, and Lean does not decode it again. -/
def State.picturePut (s : State) (key : String) (img : ByteArray) : State × Cmds :=
  let (id?, ids) := s.ids.take
  let id := id?.getD 0
  let pictures := s.pictures.put key 0 (id != 0) id
  if pictures.refused != s.pictures.refused then ({ s with pictures }, {}) else
  let (s, cmds) := State.freeDropped { s with pictures, ids } {}
  let (w, h) := (wordAt img 0, wordAt img 4)
  let cmds :=
    if img.size < 8 then cmds
    else ((cmds.new id w h rgba8 (img.extract 8 img.size)).filter id bilinear).clamp id
  ({ s with names := s.names.insert id (true, key) }, cmds.key id pictureKind key)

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
  let cmds :=
    ((((cmds.new id w.toUInt32 h.toUInt32 rgba8 px).filter id bilinear).clamp id).key id maskKind
      key)
  ({ s with names := s.names.insert id (false, key) }, cmds, id)

/-- `s` after the request for the glyph `req` of the drawing code, and the commands. `req` has the
code point, the key, whether a font has it, the advance (the bits of a 32-bit float), the width,
the height, the offsets of the bitmap (signed), then the mask (`Atlas.Cache.add`). -/
def State.glyph (s : State) (req : ByteArray) : State × Cmds :=
  let w (i : Nat) := wordAt req (4 * i)
  let r : Atlas.Raster :=
    { ok := w 2 != 0, adv := w 3, w := (w 4).toNat, h := (w 5).toNat, ox := signed (w 6),
      oy := signed (w 7), mask := req.extract 32 req.size }
  let (atlas, ids, cmds) := s.atlas.add (w 0) (w 1) r s.ids
  ({ s with atlas, ids }, cmds)

/-- `s` with the draws `pairs` (texture id, draw number) noted as uses of their masks and pictures,
in the order of their numbers. -/
def State.noteDraws (s : State) (pairs : Array (UInt32 × UInt32)) : State :=
  (pairs.qsort (fun a b => a.2 < b.2)).foldl (init := s) fun s (id, _) =>
    match s.names[id]? with
    | some (true, k) => { s with pictures := s.pictures.touch k }
    | some (false, k) => { s with masks := s.masks.touch k }
    | none => s

end IdeilGui.CacheState
