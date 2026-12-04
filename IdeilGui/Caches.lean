/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Lower
import Std.Data.HashSet

/-!
# The texture caches of the window

The caches of the native backend (`IdeilGui.Native`): the glyph atlas (`IdeilGui.Atlas`), the store
of the formulas' masks and the store of the pictures (`IdeilGui.MaskStore`), with the texture ids
(`IdeilGui.TexCmd.Ids`) that they share. Lean decides what each cache keeps and where, and the
lowering of a frame draws from the caches' view (`IdeilGui.CacheState.View`). The native side
rasterizes, decodes and carries out the texture commands (`c/ideil_gui_raster.c`,
`c/ideil_gui_image.c`, `c/ideil_gui_imgmem.c`).

Before a frame's chrome or a run of cells is lowered, the Lean thread gives the caches the glyphs,
text metrics and picture files that the view does not hold (`ensure`, `runBytes`): it rasterizes
the missing glyphs in one call of the main thread, places them, and runs the texture commands in a
second call. The drawing code on the main thread thus never asks the Lean thread for anything.

Each frame notes the masks and pictures that it draws as uses, in their order of draw
(`touchDrawn`), so that the stores evict the texture drawn least recently first.

## Main definitions

* `state` (private): the caches; `view`, their view.
* `ensure`, `runBytes`: the glyphs, metrics and pictures that a lowering needs.
* `uiMeasure`, `uiAdvances`, `glyphAdvance`, `warm`: text measured from the atlas.
* `memPut`, `memHas`, `memStats`: the mask store of `Backend`.
* `pictureHas`, `picturePutBytes`: the pictures of the image tabs.

## Implementation notes

**Threads.** Only the Lean thread runs this code. A function here changes `state` in one step
(`modifyGet`) and then calls the main thread (`rlTexRun`). The values of a reference that threads
share are copied on each change (the runtime never treats them as unshared), so the tables are
balanced trees, where a change copies one path, and the glyphs of a lowering are added in one
batch.

**Writes.** Every write of `state` is `modify` or `modifyGet` with a function made of the
operations of `CacheState.State` applied to the state it gets; the proofs check refuses any other
write, and a definition here that names `state` without a line in `ProofsCheck.cachesUsers`.
-/

namespace IdeilGui.Caches

open IdeilGui.TexCmd IdeilGui.CacheState

/-- Carries out the texture commands `cmds` (`IdeilGui.TexCmd.Cmds`) on the main thread. The
result is the ids of the textures that `new` could not make. -/
@[extern "ideil_gui_tex_run"] opaque rlTexRun (cmds : @& ByteArray) : IO (Array UInt32)

/-- The glyphs of the requests `req` (`CacheState.rasterReq`) rasterized by CoreText on the main
thread, in the form that `CacheState.State.glyphs` reads (`c/ideil_gui_raster.c`). -/
@[extern "ideil_gui_glyph_raster"] opaque rlGlyphRaster (req : @& ByteArray) : IO ByteArray

/-- For each (em in points, weight) of `req` (two 32-bit words), the line box and the ascent of the
UI text in points, as the bits of two 32-bit floats. Main thread. -/
@[extern "ideil_gui_text_metrics"] opaque rlTextMetrics (req : @& ByteArray) : IO ByteArray

/-- The editor font's em in canvas pixels, then its line box and ascent there (the bits of 32-bit
floats). Main thread. -/
@[extern "ideil_gui_mono_metrics"] opaque rlMonoMetrics : IO (Array UInt32)

/-- The window's device pixels per point (`ideil_gui_dpi`), as the bits of a 32-bit float. Main
thread. -/
@[extern "ideil_gui_dpi_bits"] opaque rlDpi : IO UInt32

/-- `bytes` decoded as the format of extension `ext`: the width and height (32-bit words), then the
RGBA pixels, rows from the top. The result is empty when they do not decode. Any thread. -/
@[extern "ideil_gui_image_decode"]
opaque rlImageDecode (ext : @& String) (bytes : @& ByteArray) : IO ByteArray

/-- The picture at `path` decoded, as `rlImageDecode` gives it. The file is read only when it is a
regular file of at most 64 MiB, opened without a wait (`c/ideil_gui_image.c`). Any thread. -/
@[extern "ideil_gui_image_load"] opaque rlImageLoad (path : @& String) : IO ByteArray

/-- The caches of the window. It is private: only the definitions of this module change it, each
with the operations of `CacheState.State` that `IdeilProofs.Gui.Caches` proves keep or advance the
generation of the view. Other modules read the view with `view`. The proofs check holds this
module to that (`ProofsCheck.refFaults`): each definition here that names `state` is on its list
with a reason, reads it with `get`, and writes it only with `modify` or `modifyGet` and a function
that makes the new state from the state it gets with those operations (also through a
projection, a `match` on values made so, an `if` or a left fold); no public one takes a value
that can hold a state (a wrapper type included), and only the initializer names the empty state. A new definition that names `state` fails the check until it
is listed. -/
private initialize state : IO.Ref State ← IO.mkRef {}

/-- The caches' view (`CacheState.View`): what a lowering reads. -/
def view : IO View := return (← state.get).view

/-- The commands carried out, when there are some. -/
def run (cmds : Cmds) : IO Unit := unless cmds.bytes.isEmpty do discard <| rlTexRun cmds.bytes

/-- The glyphs `rs` that the atlas does not hold rasterized, placed and uploaded (each once). -/
def ensureGlyphs (rs : Array Req) : IO Unit := do
  let v := (← state.get).view
  let mut seen : Std.HashSet UInt64 := {}
  let mut todo : Array Req := #[]
  for r in rs do
    let k := r.tableKey
    unless v.glyphs.contains k || seen.contains k do
      seen := seen.insert k
      todo := todo.push r
  if todo.isEmpty then return
  let out ← rlGlyphRaster (rasterReq todo)
  run (← state.modifyGet fun s => let (s, cmds) := s.glyphs todo out; (cmds, s))

/-- The text metrics of the (em, weight) pairs `ks` that the view does not hold, from CoreText. -/
def ensureMetrics (ks : Array (Nat × Nat)) : IO Unit := do
  let v := (← state.get).view
  let ks := ks.filter fun (sz, wt) => !v.metrics.contains (metricKey sz wt)
  if ks.isEmpty then return
  let req := ks.foldl (init := ByteArray.empty) fun b (sz, wt) =>
    ByteArray.mk (b.data ++ (wordList [sz.toUInt32, wt.toUInt32]))
  let out ← rlTextMetrics req
  state.modify (·.metricsPut ks out)
where
  /-- The bytes of the words `ws`, the lowest byte first. -/
  wordList (ws : List UInt32) : Array UInt8 :=
    (ws.flatMap fun (w : UInt32) =>
      [w.toUInt8, (w >>> 8).toUInt8, (w >>> 16).toUInt8, (w >>> 24).toUInt8]).toArray

/-- The picture files `ps` that the picture store does not hold, loaded and put under their paths,
sampled trilinear (a picture `2^n` times its rectangle's pixels is then box-filtered to exactly its
size). A file that does not decode is put without pixels and not loaded again. -/
def ensurePictures (ps : Array String) : IO Unit := do
  for p in ps do
    unless (← state.get).view.pictures.contains p do
      let img ← rlImageLoad p
      run (← state.modifyGet fun s => let (s, cmds) := s.picturePut p img trilinear; (cmds, s))

/-- What a lowering of the chrome needs, given to the caches, and given again from the new view
when the glyph atlas was emptied meanwhile (`Lower.Needs.supply`). -/
def ensure (n : Lower.Needs) : IO Unit :=
  n.supply state.get fun n => do
    ensureMetrics n.metrics
    ensureGlyphs n.glyphs
    ensurePictures n.pictures

/-- The editor font's numbers read again (after its em changed). -/
def refreshMono : IO Unit := do
  let a ← rlMonoMetrics
  let mono : Mono :=
    { em := (a.getD 0 0).toNat, box := Float32.ofBits (a.getD 1 0),
      asc := Float32.ofBits (a.getD 2 0) }
  state.modify (·.setMono mono)

/-- Whether the Codicons font is loaded. -/
def setIcons (ok : Bool) : IO Unit :=
  state.modify (·.setIcons ok)

/-- The atlas emptied (a glyph face changed), its pages freed. -/
def clearAtlas : IO Unit := do
  run (← state.modifyGet fun s => let (s, c) := s.clearAtlas; (c, s))

/-- The masks (`false`) and pictures (`true`) of `u` noted as uses, in their order. -/
def touchDrawn (u : Array (Bool × String)) : IO Unit :=
  unless u.isEmpty do state.modify fun s => u.foldl (fun s (p, k) => s.touch p k) s

/-- The glyphs that `need` names given to the caches, again while it names some (at most four
rounds: a glyph's own size, the size that fits, the `?` and its size that fits). -/
def ensureLoop (need : View → Array Req) : IO Unit := do
  for _ in [0:4] do
    let rs := need (← state.get).view
    if rs.isEmpty then return
    ensureGlyphs rs

/-- The primitives of the run of cells `text` at (`col`, `row`), cells of `cw × ch` canvas pixels
(`LowerText.runPrims`), after the glyphs that it needs were given to the caches. -/
def runBytes (cw ch col row : Nat) (text : String) (fg bg flags : UInt32) : IO ByteArray := do
  ensureLoop (LowerText.runNeeds · cw text flags)
  return encode (LowerText.runPrims (← state.get).view cw ch col row text fg bg flags)

/-- The glyphs of the code points of `cps` at the editor's em, regular and bold, given to the caches
before their first draw. -/
def warm (cps : String) : IO Unit := do
  let em := (← state.get).view.mono.em
  if em = 0 then return
  ensureGlyphs <| (LowerText.chars cps).toArray.flatMap fun ch =>
    #[LowerText.monoReq ch.toNat.toUInt32 em false, LowerText.monoReq ch.toNat.toUInt32 em true]

/-- The width of UI text `t` at em `size` points and `weight`, in hundredths of a point
(`LowerText.textFold` at the window's device pixels per point). -/
def uiMeasure (t : String) (size weight : Nat) : IO Nat := do
  let kp := Float32.ofBits (← rlDpi)
  ensureGlyphs (LowerText.textNeeds t size weight kp)
  let (_, w) := LowerText.textFold (← state.get).view false #[] 0 0 t size weight 0 kp
  return (w * 100 + 0.5).toUInt32.toNat

/-- For `Ideil.UI.UiMetrics`: the line box height of UI text at em `size` points and `weight`, then
the advance of each character of `t`, in hundredths of a point. -/
def uiAdvances (t : String) (size weight : Nat) : IO (Array Nat) := do
  let kp := Float32.ofBits (← rlDpi)
  ensureMetrics #[(size, weight)]
  ensureGlyphs (LowerText.textNeeds t size weight kp)
  let v := (← state.get).view
  let box := ((v.metrics[metricKey size weight]?).map (·.1)).getD 0
  let one (ch : Char) : Nat :=
    ((LowerText.textFold v false #[] 0 0 (String.singleton ch) size weight 0 kp).2 * 100 +
      0.5).toUInt32.toNat
  return #[(box * 100 + 0.5).toUInt32.toNat] ++ (LowerText.chars t).toArray.map one

/-- The advance of code point `cp` as a glyph op draws it in glyph face `face`, in
hundred-thousandths of an em, measured at 16 points; `none` when no font has it. -/
def glyphAdvance (face cp : Nat) : IO (Option Nat) := do
  let k := Float32.ofBits (← rlDpi)
  let r : Req :=
    { cp := cp.toUInt32, size := LowerText.toNat (64 * k + 0.5), k, weight := 400, fid := face }
  ensureGlyphs #[r]
  let a := ((← state.get).view.glyph r).advF
  return if a < 0 then none else some (a / 16 * 100000 + 0.5).toUInt32.toNat

/-- Stores the RGBA pixels `px` (`w × h`) as the mask `key` (`Backend.memPut`), with the store's
rules (`MaskStore.Store.put`). -/
def memPut (key : String) (px : ByteArray) (w h : Nat) : IO Unit := do
  let (cmds, id) ← state.modifyGet fun s =>
    let (s, cmds, id) := s.maskPut key px w h
    ((cmds, id), s)
  let failed ← rlTexRun cmds.bytes
  if id != 0 && failed.contains id then
    state.modify (·.maskNoBytes key)

/-- True if the mask store holds `key`; the use is noted (`Backend.memHas`). -/
def memHas (key : String) : IO Bool :=
  state.modifyGet (·.maskHas key)

/-- The masks held, their bytes, and the masks evicted and refused after the start
(`Backend.memStats`). -/
def memStats : IO (Nat × Nat × Nat × Nat) := return (← state.get).masks.stats

/-- True if the picture store holds `key`; the use is noted. -/
def pictureHas (key : String) : IO Bool :=
  state.modifyGet (·.pictureHas key)

/-- Decodes `bytes` (an image file that the shell read and hashed) as the format of extension `ext`,
and stores the picture as `key`. Bytes that are empty or over 64 MiB store nothing; bytes that do
not decode store a picture without a texture. -/
def picturePutBytes (key ext : String) (bytes : ByteArray) : IO Unit := do
  if bytes.size == 0 || bytes.size > 67108864 then return
  let img ← rlImageDecode ext bytes
  run (← state.modifyGet fun s => let (s, cmds) := s.picturePut key img; (cmds, s))

/-- The sampling of the picture `key` of an image tab set to `filter` (`TexCmd.point` from 300 %,
else `TexCmd.bilinear`), as VS Code pixelates a picture from that scale. -/
def pictureFilter (key : String) (filter : UInt32) : IO Unit := do
  if let some (id, _) := (← state.get).view.pictures[key]? then
    run (({} : Cmds).filter id filter)

end IdeilGui.Caches
