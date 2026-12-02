/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.CacheState

/-!
# The texture caches of the window

The caches of the raylib backend (`IdeilGui.Raylib`): the glyph atlas (`IdeilGui.Atlas`), the store
of the formulas' masks and the store of the pictures (`IdeilGui.MaskStore`), with the texture ids
(`IdeilGui.TexCmd.Ids`) that they share. Lean decides what each cache keeps and where. The native
side rasterizes, decodes and carries out the texture commands (`c/ideil_gui_imgmem.c`).

Two routes lead here:

* the Lean thread puts a mask or a picture (`memPut`, `picturePut`), and runs the commands on the
  main thread (`rlTexRun`);
* the drawing code on the main thread does not find a glyph or a picture by path in its tables.
  Then it asks the Lean thread, which waits for that job, for an answer (`answer`, registered by
  `serve`; `ideil_gui_cache_ask`). It carries out the commands of the answer itself.

The drawing code notes each draw of a mask or a picture. Before each use of a store, Lean reads the
draws after the last read (`rlTexDrawn`) and notes them as uses in their order, so the least
recently used texture is the same as when the stores were C.

## Main definitions

* `State`, `state`: the caches.
* `answer`, `serve`: the answers to the drawing code.
* `memPut`, `memHas`, `memStats`: the mask store of `Backend`.
* `pictureHas`, `picturePutBytes`: the pictures of the image tabs.

## Implementation notes

**Threads.** Only the Lean thread runs this code. An answer runs while that thread waits for a job
of the main thread. So the caches are read and written in turn, never at the same time. A function
here changes `state` in one step (`modifyGet`) before it calls the main thread (`rlTexRun`), because
an answer can run during that call. The values of a reference that threads share are copied on
each change (the runtime never treats them as unshared), so the glyph table is a balanced tree,
where a change copies one path.
-/

namespace IdeilGui.Caches

open IdeilGui.TexCmd IdeilGui.CacheState

/-- Registers `f` as the answer to the drawing code's requests (`answer`), and the calling thread
as the thread that runs it (`c/ideil_gui_imgmem.c`). -/
@[extern "ideil_gui_cache_serve"]
opaque rlCacheServe (f : UInt32 → ByteArray → IO ByteArray) : IO Unit

/-- Carries out the texture commands `cmds` (`IdeilGui.TexCmd.Cmds`) on the main thread. The
result is the ids of the textures that `new` could not make. -/
@[extern "ideil_gui_tex_run"] opaque rlTexRun (cmds : @& ByteArray) : IO (Array UInt32)

/-- The masks and pictures drawn after the last call: pairs of a texture id and the number of its
last draw, which orders the draws. Any thread. -/
@[extern "ideil_gui_tex_drawn"] opaque rlTexDrawn : IO (Array UInt32)

/-- `bytes` decoded as the format of extension `ext`: the width and height (32-bit words), then the
RGBA pixels, rows from the top. The result is empty when they do not decode. Any thread. -/
@[extern "ideil_gui_image_decode"]
opaque rlImageDecode (ext : @& String) (bytes : @& ByteArray) : IO ByteArray

/-- The picture at `path` decoded, as `rlImageDecode` gives it. The file is read only when it is a
regular file of at most 64 MiB, opened without a wait (`c/ideil_gui_image.c`). Any thread. -/
@[extern "ideil_gui_image_load"] opaque rlImageLoad (path : @& String) : IO ByteArray

/-- The caches of the window. -/
initialize state : IO.Ref State ← IO.mkRef {}

/-- The draws of masks and pictures after the last read, noted as uses in their order. -/
def noteDraws : IO Unit := do
  let v ← rlTexDrawn
  if v.isEmpty then return
  let pairs := ((List.range (v.size / 2)).map fun i => (v[2 * i]!, v[2 * i + 1]!)).toArray
  state.modify (·.noteDraws pairs)

/-- The answer to a request of the drawing code (`ideil_gui_cache_ask`): the texture commands that
it carries out. The kinds are 1, a glyph that it did not find (`State.glyph`); 2, the atlas emptied
(a glyph face changed, or the window closes); 3, the picture at the path `req` that it did not
find. The main thread waits for the answer, so the answer must not call the main thread
(`rlTexRun`, or any other job of the main thread): such a call does not end. -/
def answer (kind : UInt32) (req : ByteArray) : IO ByteArray := do
  match kind with
  | 1 => state.modifyGet fun s => let (s, cmds) := s.glyph req; (cmds.bytes, s)
  | 2 =>
    state.modifyGet fun s =>
      let (atlas, ids, cmds) := s.atlas.clear s.ids
      (cmds.bytes, { s with atlas, ids })
  | 3 =>
    noteDraws
    let path := String.fromUTF8! req
    if let some id := (← state.get).pictures.ents[path]?.map (·.tex) then
      return ((({} : Cmds)).key id pictureKind path).bytes
    let img ← rlImageLoad path
    state.modifyGet fun s => let (s, cmds) := s.picturePut path img; (cmds.bytes, s)
  | _ => return ByteArray.empty

/-- Registers `answer` with the drawing code, and the calling thread as the one that runs it. -/
def serve : IO Unit := rlCacheServe answer

/-- Stores the RGBA pixels `px` (`w × h`) as the mask `key` (`Backend.memPut`), with the store's
rules (`MaskStore.Store.put`). -/
def memPut (key : String) (px : ByteArray) (w h : Nat) : IO Unit := do
  noteDraws
  let (cmds, id) ← state.modifyGet fun s =>
    let (s, cmds, id) := s.maskPut key px w h
    ((cmds, id), s)
  let failed ← rlTexRun cmds.bytes
  if id != 0 && failed.contains id then
    state.modify fun s => { s with masks := s.masks.noBytes key }

/-- True if the mask store holds `key`; the use is noted (`Backend.memHas`). -/
def memHas (key : String) : IO Bool := do
  noteDraws
  state.modifyGet fun s => let (b, m) := s.masks.has key; (b, { s with masks := m })

/-- The masks held, their bytes, and the masks evicted and refused after the start
(`Backend.memStats`). -/
def memStats : IO (Nat × Nat × Nat × Nat) := return (← state.get).masks.stats

/-- True if the picture store holds `key`; the use is noted. -/
def pictureHas (key : String) : IO Bool := do
  noteDraws
  state.modifyGet fun s => let (b, p) := s.pictures.has key; (b, { s with pictures := p })

/-- Decodes `bytes` (an image file that the shell read and hashed) as the format of extension `ext`,
and stores the picture as `key`. Bytes that are empty or over 64 MiB store nothing; bytes that do
not decode store a picture without a texture. -/
def picturePutBytes (key ext : String) (bytes : ByteArray) : IO Unit := do
  if bytes.size == 0 || bytes.size > 67108864 then return
  let img ← rlImageDecode ext bytes
  let cmds ← state.modifyGet fun s => let (s, cmds) := s.picturePut key img; (cmds, s)
  discard <| rlTexRun cmds.bytes

end IdeilGui.Caches
