/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.CacheState
import IdeilGui.Prim
import LeanTests.Support.Check

/-!
# The texture caches

The caches that decide the window's textures (`IdeilGui.Atlas`, `IdeilGui.MaskStore`,
`IdeilGui.CacheState`), run on scripted inputs, with their texture commands read back
(`IdeilGui.TexCmd`):

* the packer on a scripted run of glyph sizes: no two rectangles overlap, each lies inside its page,
  a glyph past the shelf's end starts a new shelf, one past the page's end starts a new page, and
  one past the last page drops every page;
* the glyph table: a request for a glyph it holds is a hit and makes no texture; a code point that
  no font has is kept without a place; a full table drops every page;
* the order of eviction: the least recently used texture goes first, and a test or a draw is a use;
  the tree of the order of use names each texture once, at its last use;
* the picture store: the texture of an evicted picture is freed and its id taken again; a picture
  that did not decode keeps a name without a texture;
* the texture ids: the cell canvas's id is never given out;
* the view: each change of what the lowering reads makes a new generation, a use does not;
* the interpreters: a scripted run of operations through `CacheState.run` and
  `CacheState.runGet` gives the states, commands and values of the operations called directly.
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
  /-- The bytes, for `new` and `update`. -/
  bytes : ByteArray := ByteArray.empty
deriving Inhabited

/-- The words that each opcode has before its bytes (as `tex_exec` of `c/ideil_gui_imgmem.c` reads
them). -/
def wordsOf (op : UInt32) : Nat :=
  match op with
  | 1 => 4 | 2 => 5 | 3 => 1 | 4 => 2 | 5 => 1 | _ => 0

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
    if op == 1 || op == 2 then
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
  let fifth := c.table[keyOf 1004 7]?
  check "atlas: a glyph past the page's end goes to a new page"
    (c.pages == #[2, 3] && news.size == 2 &&
      (fifth.map fun g => (g.tex, g.rect.x, g.rect.y)) == some (3, 0, 0))
    s!"{c.pages} {news.size} {(fifth.map fun g => (g.tex, g.rect.x, g.rect.y))}"
  let (c, ids, _) := addAll {} {} (List.replicate 16 (500, 500))
  let (c, _, cmds) := addAll c ids [(500, 500)]
  let ops := cmds.map (·.op)
  check "atlas: a glyph past the last page drops every page first (flush, frees, table emptied)"
    (c.resets == 1 && c.table.size == 1 && c.pages.size == 1 &&
      ops.toList.take 5 == [6, 3, 3, 3, 3]) s!"{c.resets} {c.table.size} {ops}"

/-- The glyph table's hits and misses. -/
def glyphChecks (check : Check) : IO Unit := do
  let (c, ids, cs) := ({} : Cache).add 65 100 (raster 8 10) {}
  let first := decode cs
  let (c, ids, cs2) := c.add 65 100 (raster 8 10) ids
  let again := decode cs2
  let (c, _, cs3) := c.add 0x10FFFF 100 (raster 0 0 false) ids
  let none := decode cs3
  check "glyphs: a first request is a miss that makes a page and uploads the mask"
    ((first.map (·.op)) == #[1, 4, 2] && first[2]!.bytes.size == 8 * 10 * 2)
    s!"{first.map (·.op)}"
  check "glyphs: a request for a held glyph is a hit, with no texture work"
    (again.isEmpty && c.hits == 1 && c.misses == 2) s!"{again.map (·.op)} {c.hits}"
  let g := c.table[keyOf 0x10FFFF 100]?
  check "glyphs: a code point no font has is kept without a place, its advance -1"
    (none.isEmpty && (g.map (·.tex)) == some 0 && (g.map (·.adv)) == some noFont)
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
    (st.freed.map (·.1) == #[2] && !st.ents.contains "b" && st.evicted == 1) s!"{st.freed}"
  let (_, st) := st.has "c"
  let st := st.put "e" 900 (tex := 5)
  check "lru: past the byte cap the least recently used go in order until it fits (a, d)"
    (st.freed.map (·.1) == #[2, 1, 4] && st.bytes == 1000 && st.ents.size == 2)
    s!"{st.freed} {st.bytes}"
  check "lru: the tree of the order of use names each texture once, at its last use"
    (st.order.toList == (st.ents.toList.map fun (k, e) => (e.tick, k)).mergeSort
      (fun a b => a.1 ≤ b.1))
    s!"{st.order.toList}"
  let s : State := {}
  let (s, _, _) := s.maskPut "m1" (ByteArray.mk (Array.replicate 16 1)) 2 2
  let (s, _, _) := s.maskPut "m2" (ByteArray.mk (Array.replicate 16 1)) 2 2
  let gen := s.view.gen
  let s := (s.touch false "m2").touch false "m1"
  check "lru: draws noted as uses in their order of draw, the view not changed"
    ((s.masks.ents["m1"]?.map (·.tick)) == some 4 && (s.masks.ents["m2"]?.map (·.tick)) == some 3 &&
      s.view.gen == gen && s.view.masks.contains "m1")
    s!"{s.masks.ents.toList.map fun (k, e) => (k, e.tick)}"
  -- a store of 2048 masks used in a scripted order evicts in that order
  let big := (List.range 2048).foldl (init := ({} : MaskStore.Store)) fun st i =>
    st.put s!"k{i}" 4 (tex := (i + 2).toUInt32)
  let big := (List.range 1024).foldl (init := big) fun st i => st.touch s!"k{2 * i}"
  let big := big.put "new" 4 (tex := 9000)
  check "lru: at 2048 masks, the first untouched one is the one evicted"
    (big.freed.map (·.2) == #["k1"] && big.order.size == big.ents.size) s!"{big.freed}"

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
  check "pictures: the freed id is given back, its key out of the view, the next picture takes it"
    (made.size == 1 && !made.contains ids[0]! && !s1.view.pictures.contains "p0" &&
      made9 == #[ids[0]!]) s!"{made} {made9}"
  -- a picture that does not decode keeps a key and no texture; its eviction drops the key
  let (s2, cmds) := s1.picturePut "bad" ByteArray.empty
  let cs := decode cmds
  let badId := ((s2.view.pictures["bad"]?).map (·.1)).getD 0
  check "pictures: one that does not decode is held without a texture, and not decoded again"
    ((cs.filter (·.op == 1)).isEmpty && badId != 0 && s2.pictures.ents.contains "bad" &&
      s2.view.pictures["bad"]? == some (badId, 0, 0)) s!"{cs.map (·.op)}"
  let mut s3 := s2
  for i in [0:MaskStore.pictureEntries] do
    s3 := (s3.picturePut s!"q{i}" onePixel).1
  check "pictures: the failed one is evicted like any other, its id given back"
    (!s3.pictures.ents.contains "bad" && !s3.view.pictures.contains "bad" &&
      s3.view.gen > s2.view.gen)
    s!"{s3.pictures.ents.size}"

/-- The texture ids: the canvas's id is never given out. -/
def idChecks (check : Check) : IO Unit := do
  let (first, ids) := ({} : Ids).take
  let ids := ids.give canvasId
  let taken := (List.range 5000).foldl (init := (#[], ids)) fun (acc, ids) _ =>
    match ids.take with
    | (some i, ids) => (acc.push i, ids)
    | (none, ids) => (acc, ids)
  check "ids: the cell canvas's id is never given out, also when given back"
    (first == some (canvasId + 1) && !taken.1.contains canvasId && taken.1.size == 4093 &&
      texCanvas == canvasId) s!"{first} {taken.1.size}"

/-- The interpreters: the operations carried out by `CacheState.run` and `CacheState.runGet`
give what the operations of `State` give when called directly. -/
def interpreterChecks (check : Check) : IO Unit := do
  let px := ByteArray.mk (Array.replicate 16 1)
  let s0 : State := {}
  let (c1, s1) := CacheState.runGet (.maskPut "m" px 2 2) s0
  let (d1, e1) := s0.maskPut "m" px 2 2
  let (c2, s2) := CacheState.runGet (.picturePut "p" onePixel trilinear) s1
  let (d2, e2) := d1.picturePut "p" onePixel trilinear
  let (h3, s3) := CacheState.runGet (.maskHas "m") s2
  let (g3, d3) := d2.maskHas "m"
  let s4 := CacheState.run (.touchAll #[(false, "m"), (true, "p")]) s3
  let d4 := (d3.touch false "m").touch true "p"
  let s5 := CacheState.run (.setIcons true) s4
  let d5 := d4.setIcons true
  let (c6, s6) := CacheState.runGet .clearAtlas s5
  let (d6, e6) := d5.clearAtlas
  let same (a b : State) : Bool :=
    a.view.gen == b.view.gen && a.view.masks.toList == b.view.masks.toList &&
      a.view.pictures.toList == b.view.pictures.toList && a.view.icons == b.view.icons &&
      (a.masks.ents.toList.map fun (k, e) => (k, e.tick)) ==
        (b.masks.ents.toList.map fun (k, e) => (k, e.tick))
  check "interpreters: run and runGet give the states, commands and values of the operations"
    (same s1 d1 && same s2 d2 && same s3 d3 && same s4 d4 && same s5 d5 && same s6 d6 &&
      c1.1.bytes == e1.1.bytes && c1.2 == e1.2 && c2.bytes == e2.bytes && h3 == g3 &&
      c6.bytes == e6.bytes && s6.view.gen > s0.view.gen + 3)
    s!"{s6.view.gen} {d6.view.gen}"

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  packerChecks check
  glyphChecks check
  lruChecks check
  pictureChecks check
  idChecks check
  interpreterChecks check

end LeanTests.TextureCaches
