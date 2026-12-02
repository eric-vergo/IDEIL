/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Std.Data.TreeMap
import IdeilGui.TexCmd

/-!
# The glyph atlas

Pure. The GUI draws text glyph by glyph from atlas pages: textures of `pageSide × pageSide` gray
and alpha texels, at most `maxPages`. CoreText rasterizes a glyph to a coverage mask
(`c/ideil_gui_ct.m`). This module decides where the mask goes, keeps the table from a glyph to its
rectangle, and writes the texture commands (`IdeilGui.TexCmd`) that make the pages, fill them and
give the drawing code its table.

The packer is a shelf packer. A page fills shelf by shelf from its top. Each shelf fills from its
left. A glyph that does not fit on the shelf starts a new shelf below the tallest glyph of the
shelf. A glyph that does not fit below the last shelf starts a new page. When every page is full,
or the table holds `maxGlyphs` glyphs, every page and glyph is dropped and the atlas fills again.
One texel stays clear to the right of and below each glyph.

## Main definitions

* `Rect`: a rectangle of texels on a page.
* `Shelf`, `Shelf.place`: the packer of one page. Its rectangles never overlap and lie inside the
  page (`IdeilProofs.Gui.Atlas`).
* `Raster`: a glyph as CoreText rasterized it.
* `Cache`, `Cache.add`: the atlas and its glyph table.

## Implementation notes

The key of a glyph is the code point with the font, size and weight packed as the C side packs
them (`ideil_gui_glyph`). The advance stays the bits of a 32-bit float, so Lean passes the value
of CoreText to the drawing code unchanged.
-/

namespace IdeilGui.Atlas

open IdeilGui.TexCmd

/-- The side of an atlas page in texels. -/
def pageSide : Nat := 1024

/-- The most atlas pages. -/
def maxPages : Nat := 4

/-- The most glyphs that the table holds. -/
def maxGlyphs : Nat := 8192

/-- A rectangle of texels on a page: its top-left corner (`x`, `y`) and its size (`w`, `h`). -/
structure Rect where
  /-- The left column. -/
  x : Nat
  /-- The top row. -/
  y : Nat
  /-- The width. -/
  w : Nat
  /-- The height. -/
  h : Nat
deriving BEq, DecidableEq, Repr, Inhabited

/-- The state of the packer on one page: the next free column `x` of the current shelf, the top
`y` of that shelf, and its height `h` (the tallest glyph on it, plus one clear row). -/
structure Shelf where
  /-- The next free column on the current shelf. -/
  x : Nat := 0
  /-- The top row of the current shelf. -/
  y : Nat := 0
  /-- The height of the current shelf, its clear row included. -/
  h : Nat := 0
deriving BEq, Repr, Inhabited

/-- The rectangle for a glyph of `w × h` texels, and the shelf after it. When the glyph does not
fit on the current shelf, a new shelf starts below it. The result is `none` when the glyph does not
fit on the page. -/
def Shelf.place (s : Shelf) (w h : Nat) : Option (Rect × Shelf) :=
  let s := if s.x + w > pageSide then { x := 0, y := s.y + s.h, h := 0 } else s
  if w > pageSide ∨ s.y + h > pageSide then none
  else some (⟨s.x, s.y, w, h⟩, { x := s.x + w + 1, y := s.y, h := max s.h (h + 1) })

/-- A glyph as CoreText rasterized it (`ideil_ct_glyph`). -/
structure Raster where
  /-- A font has the code point. -/
  ok : Bool
  /-- The advance in points, as the bits of a 32-bit float. -/
  adv : UInt32
  /-- The width of the mask in device pixels. -/
  w : Nat
  /-- The height of the mask in device pixels. -/
  h : Nat
  /-- The left edge of the mask from the pen, in device pixels. -/
  ox : Int
  /-- The top edge of the mask above the baseline, in device pixels. -/
  oy : Int
  /-- The coverage of each pixel, `w × h` bytes, rows from the top. Empty: a blank glyph. -/
  mask : ByteArray

/-- The bits of the 32-bit float -1: the advance of a code point that no font has. -/
def noFont : UInt32 := 0xBF800000

/-- A glyph of the table. -/
structure Glyph where
  /-- The id of the page's texture; 0 when there is nothing to draw (a blank glyph, or no font). -/
  tex : UInt32 := 0
  /-- The rectangle of the mask on its page (only its size for a glyph without a page). -/
  rect : Rect := ⟨0, 0, 0, 0⟩
  /-- The left edge of the mask from the pen, in device pixels. -/
  ox : Int := 0
  /-- The top edge of the mask above the baseline, in device pixels. -/
  oy : Int := 0
  /-- The advance, as the bits of a 32-bit float (`noFont` when no font has it). -/
  adv : UInt32 := noFont
deriving Inhabited

/-- The key of the glyph table for code point `cp` under `key`. -/
def keyOf (cp key : UInt32) : UInt64 := cp.toUInt64 <<< 32 ||| key.toUInt64

/-- The atlas: the glyph table by code point and key, the textures of the pages in order (the last
one fills), the packer of the last page, and the counts after the start. -/
structure Cache where
  /-- `keyOf` code point key ↦ its glyph. A balanced tree: the caches live in a reference that
  threads share, where every change copies what it changes, so a change copies one path, not the
  whole table. -/
  table : Std.TreeMap UInt64 Glyph := {}
  /-- The texture ids of the pages, in the order they were made. -/
  pages : Array UInt32 := #[]
  /-- The packer of the last page. -/
  shelf : Shelf := {}
  /-- Requests for a glyph that the table held. -/
  hits : Nat := 0
  /-- Requests for a glyph that the table did not hold. -/
  misses : Nat := 0
  /-- Times that every page and glyph was dropped. -/
  resets : Nat := 0
deriving Inhabited

/-- The gray and alpha texels of a coverage mask: white, with the coverage as the alpha. -/
def grayAlphaOf (mask : ByteArray) : ByteArray := Id.run do
  let mut out := ByteArray.emptyWithCapacity (2 * mask.size)
  for b in mask do
    out := (out.push 255).push b
  return out

namespace Cache

/-- The command that gives the drawing code the glyph `g` of code point `cp` under `key`. -/
def glyphCmd (cmds : Cmds) (cp key : UInt32) (g : Glyph) : Cmds :=
  cmds.glyph cp key g.tex g.rect.x.toUInt32 g.rect.y.toUInt32 g.rect.w.toUInt32 g.rect.h.toUInt32
    g.ox g.oy g.adv

/-- The atlas with every page and glyph dropped, the ids of the pages given back, and the commands
that do the same on the native side: the queued draws sent first (they use the pages), then the
pages freed and the glyph table emptied. -/
def reset (c : Cache) (ids : Ids) (cmds : Cmds) : Cache × Ids × Cmds :=
  let cmds := c.pages.foldl (fun cmds id => cmds.free id) cmds.flush
  ({ c with table := {}, pages := #[], shelf := {}, resets := c.resets + 1 },
    c.pages.foldl Ids.give ids, cmds.glyphsClear)

/-- The atlas with a new empty page (all texels zero, sampled by the nearest texel), or `none` when
no texture id is free. -/
def newPage (c : Cache) (ids : Ids) (cmds : Cmds) : Option (Cache × Ids × Cmds) :=
  match ids.take with
  | (some id, ids) =>
    let side := pageSide.toUInt32
    some ({ c with pages := c.pages.push id, shelf := {} }, ids,
      (cmds.new id side side grayAlpha ByteArray.empty).filter id point)
  | (none, _) => none

/-- The glyph of `r` placed on the last page at `rect`, with its mask uploaded there. -/
def upload (c : Cache) (rect : Rect) (shelf : Shelf) (r : Raster) (cmds : Cmds) :
    Cache × Glyph × Cmds :=
  let id := c.pages.back?.getD 0
  ({ c with shelf }, { tex := id, rect, ox := r.ox, oy := r.oy, adv := r.adv },
    cmds.update id rect.x.toUInt32 rect.y.toUInt32 rect.w.toUInt32 rect.h.toUInt32
      (grayAlphaOf r.mask))

/-- The glyph of `r` placed: on the last page when it fits there; else on a new page; else on a new
page after every page was dropped. A glyph without pixels, or with a side of a page or more, gets
no place: it draws nothing and advances. -/
def place (c : Cache) (r : Raster) (ids : Ids) (cmds : Cmds) : Cache × Ids × Glyph × Cmds :=
  let blank : Glyph := { rect := ⟨0, 0, r.w, r.h⟩, ox := r.ox, oy := r.oy, adv := r.adv }
  if r.mask.size == 0 || r.w ≥ pageSide || r.h ≥ pageSide then (c, ids, blank, cmds) else
  match (if c.pages.isEmpty then none else c.shelf.place r.w r.h) with
  | some (rect, s) =>
    let (c, g, cmds) := c.upload rect s r cmds
    (c, ids, g, cmds)
  | none =>
    let (c, ids, cmds) := if c.pages.size < maxPages then (c, ids, cmds) else c.reset ids cmds
    match c.newPage ids cmds with
    | some (c, ids, cmds) =>
      match c.shelf.place r.w r.h with
      | some (rect, s) =>
        let (c, g, cmds) := c.upload rect s r cmds
        (c, ids, g, cmds)
      | none => (c, ids, blank, cmds)
    | none => (c, ids, blank, cmds)

/-- The atlas after a request for the glyph `cp` under `key`, which CoreText rasterized as `r`,
the texture ids after it, and the commands to carry out. A glyph that the table holds is a hit: the
drawing code gets its entry again. Else it is a miss: when the table is full, every page and glyph
is dropped first; then the glyph is placed (`place`) and put in the table. A code point that no font
has is kept as such, with no place. -/
def add (c : Cache) (cp key : UInt32) (r : Raster) (ids : Ids) : Cache × Ids × Cmds :=
  match c.table[keyOf cp key]? with
  | some g => ({ c with hits := c.hits + 1 }, ids, glyphCmd {} cp key g)
  | none =>
    let (c, ids, cmds) := if c.table.size ≥ maxGlyphs then c.reset ids {} else (c, ids, {})
    let (c, ids, g, cmds) :=
      if r.ok then c.place r ids cmds else (c, ids, ({} : Glyph), cmds)
    ({ c with table := c.table.insert (keyOf cp key) g, misses := c.misses + 1 }, ids,
      glyphCmd cmds cp key g)

/-- The atlas emptied on a request of the drawing code (a glyph face changed, or the window
closes), with the commands. -/
def clear (c : Cache) (ids : Ids) : Cache × Ids × Cmds := c.reset ids {}

end Cache

end IdeilGui.Atlas
