/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.CacheState
import LeanTests.Support.Check

/-!
# The texture caches

The caches that decide the window's textures (`IdeilGui.Atlas`, `IdeilGui.MaskStore`,
`IdeilGui.CacheState`), run on scripted inputs, with their texture commands read back
(`IdeilGui.TexCmd`):

* the packer on a scripted run of glyph sizes: no two rectangles overlap, each lies inside its page,
  a glyph past the shelf's end starts a new shelf, one past the page's end starts a new page, and
  one past the last page drops every page;
* the glyph table: a request for a glyph it holds is a hit and makes no texture; a code point that no
  font has is kept without a place; a full table drops every page;
* the order of eviction: the least recently used texture goes first, and a test or a draw is a use;
* the picture store: the texture of an evicted picture is freed and its id taken again; a picture
  that did not decode keeps a name without a texture.
-/

namespace LeanTests.TextureCaches

open IdeilGui IdeilGui.Atlas IdeilGui.TexCmd IdeilGui.CacheState
open LeanTests.Support (Check)

/-- One command read back: its opcode, its words and its bytes. -/
structure Cmd where
  /-- The opcode. -/
  op : UInt32
  /-- The words after the opcode. -/
  words : Array UInt32
  /-- The bytes, for `new`, `update` and `key`. -/
  bytes : ByteArray := ByteArray.empty
deriving Inhabited

/-- The words that each opcode has before its bytes (as `ideil_gui_tex_exec` reads them). -/
def wordsOf (op : UInt32) : Nat :=
  match op with
  | 1 => 4 | 2 => 5 | 3 => 1 | 4 => 2 | 5 => 1 | 7 => 10 | 9 => 2 | _ => 0

/-- The commands of `c`, read as the native side reads them. -/
def decode (c : Cmds) : Array Cmd := Id.run do
  let b := c.bytes
  let mut i := 0
  let mut out : Array Cmd := #[]
  for _ in [0:b.size] do
    if i + 4 > b.size then break
    let op := wordAt b i
    i := i + 4
    let mut ws : Array UInt32 := #[]
    for _ in [0:wordsOf op] do
      ws := ws.push (wordAt b i)
      i := i + 4
    let mut bytes := ByteArray.empty
    if op == 1 || op == 2 || op == 9 then
      let n := (wordAt b i).toNat
      bytes := b.extract (i + 4) (i + 4 + n)
      i := i + 4 + (n + 3) / 4 * 4
    out := out.push { op, words := ws, bytes }
  return out

/-- A rasterized glyph of `w × h` pixels, all covered. -/
def raster (w h : Nat) (ok : Bool := true) : Raster :=
  { ok, adv := 0x41000000, w, h, ox := -1, oy := 9, mask := ⟨Array.replicate (w * h) 200⟩ }

/-- Whether two rectangles share a texel. -/
def overlaps (a b : Rect) : Bool :=
  a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h

/-- The rectangles of a run of placements of `sizes` on one page from an empty packer, until one
does not fit. -/
def placeRun (sizes : List (Nat × Nat)) : Array Rect × Bool := Id.run do
  let mut s : Shelf := {}
  let mut out : Array Rect := #[]
  for (w, h) in sizes do
    match s.place w h with
    | some (r, s') => out := out.push r; s := s'
    | none => return (out, true)
  return (out, false)

/-- Adds the glyphs of `sizes` in turn (code points from 1000), from the atlas `c`. -/
def addAll (c : Cache) (ids : Ids) (sizes : List (Nat × Nat)) : Cache × Ids × Array Cmd :=
  sizes.foldl (init := (c, ids, #[])) fun (c, ids, cmds) (w, h) =>
    let cp := (1000 + c.misses + c.hits).toUInt32
    let (c, ids, cs) := c.add cp 7 (raster w h) ids
    (c, ids, cmds ++ decode cs)

/-- The packer and the atlas's pages. -/
def packerChecks (check : Check) : IO Unit := do
  -- a scripted run: small, wide and tall glyphs mixed until the page is full
  let sizes := (List.range 4000).map fun i => (3 + (i * 37) % 61, 4 + (i * 13) % 29)
  let (rs, full) := placeRun sizes
  let bad := Id.run do
    let mut bad : Array String := #[]
    for i in [0:rs.size] do
      let a := rs[i]!
      if a.x + a.w > pageSide || a.y + a.h > pageSide then bad := bad.push s!"outside {i}"
      for j in [0:i] do
        if overlaps a rs[j]! then bad := bad.push s!"{i} over {j}"
    return bad
  check "packer: a scripted run of glyphs fills the page without an overlap, inside it"
    (full && rs.size > 500 && bad.isEmpty) s!"{rs.size} {full} {bad.toList.take 5}"
  -- a glyph past the shelf's end starts a shelf below the tallest glyph of the shelf
  let (rs, _) := placeRun [(600, 20), (300, 40), (200, 10)]
  check "packer: a glyph past the shelf's end starts a new shelf below the tallest one"
    (rs.map (fun r => (r.x, r.y)) == #[(0, 0), (601, 0), (0, 41)]) s!"{repr rs}"
  -- 500 × 500 glyphs: four on a page, the fifth on a new page, the seventeenth drops every page
  let (c, _, cmds) := addAll {} {} (List.replicate 5 (500, 500))
  let news := cmds.filter (·.op == 1)
  let fifth := c.table[((1004 : UInt32), (7 : UInt32))]?
  check "atlas: a glyph past the page's end goes to a new page"
    (c.pages == #[1, 2] && news.size == 2 &&
      (fifth.map fun g => (g.tex, g.rect.x, g.rect.y)) == some (2, 0, 0))
    s!"{c.pages} {news.size} {(fifth.map fun g => (g.tex, g.rect.x, g.rect.y))}"
  let (c, ids, _) := addAll {} {} (List.replicate 16 (500, 500))
  let (c, _, cmds) := addAll c ids [(500, 500)]
  let ops := cmds.map (·.op)
  check "atlas: a glyph past the last page drops every page first (flush, frees, table emptied)"
    (c.resets == 1 && c.table.size == 1 && c.pages.size == 1 &&
      ops.toList.take 6 == [6, 3, 3, 3, 3, 8]) s!"{c.resets} {c.table.size} {ops}"

/-- The glyph table's hits and misses. -/
def glyphChecks (check : Check) : IO Unit := do
  let (c, ids, cs) := ({} : Cache).add 65 100 (raster 8 10) {}
  let first := decode cs
  let (c, ids, cs2) := c.add 65 100 (raster 8 10) ids
  let again := decode cs2
  let (c, _, cs3) := c.add 0x10FFFF 100 (raster 0 0 false) ids
  let none := decode cs3
  check "glyphs: a first request is a miss that makes a page and uploads the mask"
    ((first.map (·.op)) == #[1, 4, 2, 7] && first[2]!.bytes.size == 8 * 10 * 2)
    s!"{first.map (·.op)}"
  check "glyphs: a request for a held glyph is a hit, with no texture work"
    ((again.map (·.op)) == #[7] && c.hits == 1 && c.misses == 2) s!"{again.map (·.op)} {c.hits}"
  check "glyphs: a code point no font has is kept without a place, its advance -1"
    ((none.map (·.op)) == #[7] && none[0]!.words[2]! == 0 && none[0]!.words[9]! == noFont)
    s!"{none.map (·.words)}"
  -- a full table drops every page before the next glyph
  let (c, ids) := (List.range maxGlyphs).foldl (init := (({} : Cache), ({} : Ids)))
    fun (c, ids) i =>
      let (c, ids, _) := c.add (i.toUInt32 + 1) 4 (raster 1 1) ids
      (c, ids)
  let (c, _, cs) := c.add 0 4 (raster 1 1) ids
  check "glyphs: a full table drops every page and glyph before the next glyph"
    (c.resets == 1 && c.table.size == 1 && (decode cs)[0]!.op == 6) s!"{c.resets} {c.table.size}"

/-- The order of eviction. -/
def lruChecks (check : Check) : IO Unit := do
  let st : MaskStore.Store := { maxEntries := 3, maxBytes := 1000 }
  let st := ((st.put "a" 100 (tex := 1)).put "b" 100 (tex := 2)).put "c" 100 (tex := 3)
  let st := st.touch "a"
  let st := st.put "d" 100 (tex := 4)
  check "lru: past the count cap the least recently used goes (a drawn after b, so b)"
    (st.freed == #[2] && !st.ents.contains "b" && st.evicted == 1) s!"{st.freed}"
  let (_, st) := st.has "c"
  let st := st.put "e" 900 (tex := 5)
  check "lru: past the byte cap the least recently used go in order until it fits (a, d)"
    (st.freed == #[2, 1, 4] && st.bytes == 1000 && st.ents.size == 2) s!"{st.freed} {st.bytes}"
  let s : State := {}
  let (s, _, ida) := s.maskPut "m1" (ByteArray.mk (Array.replicate 16 1)) 2 2
  let (s, _, idb) := s.maskPut "m2" (ByteArray.mk (Array.replicate 16 1)) 2 2
  let s := s.noteDraws #[(idb, 9), (ida, 12)]
  check "lru: draws read back from the drawing code are uses in the order of their numbers"
    ((s.masks.ents["m1"]?.map (·.tick)) == some 4 && (s.masks.ents["m2"]?.map (·.tick)) == some 3)
    s!"{s.masks.ents.toList.map fun (k, e) => (k, e.tick)}"

/-- An 1 × 1 picture as `rlImageDecode` gives it. -/
def onePixel : ByteArray := ⟨#[1, 0, 0, 0, 1, 0, 0, 0, 9, 9, 9, 255]⟩

/-- The picture store: frees and failed decodes. -/
def pictureChecks (check : Check) : IO Unit := do
  let mut s : State := {}
  let mut ids : Array UInt32 := #[]
  for i in [0:MaskStore.pictureEntries] do
    let (s', cmds) := s.picturePut s!"p{i}" onePixel
    s := s'
    let news := (decode cmds).filter (·.op == 1)
    ids := ids ++ news.map (·.words[0]!)
  -- the ninth picture evicts the least recently used one (p0) and frees its texture
  let (s1, cmds) := s.picturePut "p8" onePixel
  let cs := decode cmds
  let freed := (cs.filter (·.op == 3)).map (·.words[0]!)
  let made := (cs.filter (·.op == 1)).map (·.words[0]!)
  check "pictures: a ninth picture frees the texture of the least recently used one"
    (freed == #[ids[0]!] && !s1.pictures.ents.contains "p0" && s1.pictures.ents.size == 8)
    s!"{freed} {ids}"
  let (_, cmds9) := s1.picturePut "p9" onePixel
  let made9 := ((decode cmds9).filter (·.op == 1)).map (·.words[0]!)
  check "pictures: the freed id is given back, its name forgotten, and the next picture takes it"
    (made.size == 1 && !made.contains ids[0]! && !s1.names.contains ids[0]! &&
      made9 == #[ids[0]!]) s!"{made} {made9}"
  -- a picture that does not decode keeps a name and no texture; its eviction frees the name
  let (s2, cmds) := s1.picturePut "bad" ByteArray.empty
  let cs := decode cmds
  let badId := ((cs.filter (·.op == 9)).map (·.words[0]!))[0]?.getD 0
  check "pictures: one that does not decode is named without a texture, and not decoded again"
    ((cs.filter (·.op == 1)).isEmpty && badId != 0 && s2.pictures.ents.contains "bad")
    s!"{cs.map (·.op)}"
  let mut s3 := s2
  for i in [0:MaskStore.pictureEntries] do
    s3 := (s3.picturePut s!"q{i}" onePixel).1
  check "pictures: the failed one is evicted like any other, its id given back"
    (!s3.pictures.ents.contains "bad" && !s3.names.contains badId) s!"{s3.pictures.ents.size}"

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  packerChecks check
  glyphChecks check
  lruChecks check
  pictureChecks check

end LeanTests.TextureCaches
