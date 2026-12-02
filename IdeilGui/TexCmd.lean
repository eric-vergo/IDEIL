/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Texture commands

Pure. The GUI's caches (`IdeilGui.Atlas`, `IdeilGui.MaskStore`) are in Lean, and the textures are
native (`c/ideil_r.h`). A cache decides what to make, fill and free. It writes each decision as a
command. The native side (`ideil_gui_tex_exec` in `c/ideil_gui_imgmem.c`) carries out the commands
in order. It does not decide anything itself.

A command is a run of 32-bit words, least significant byte first, with its opcode first. A command
that has bytes (`new`, `update`, `key`) has the count of the bytes, then the bytes, with zeros to the
next whole word.

Lean names each texture with an id (`Ids`). The native side keeps the table from an id to its
texture. The drawing code reads that table and two lookup tables that the commands fill: the glyphs
of the atlas by code point and key (`glyph`), and the pictures and masks by name (`key`).

## Main definitions

* `Cmds` and its commands: `new`, `update`, `free`, `filter`, `clamp`, `flush`, `glyph`,
  `glyphsClear`, `key`.
* `Ids`: the free texture ids.
-/

namespace IdeilGui.TexCmd

/-- The texel format of 8-bit red, green, blue and alpha (`IDEIL_R_RGBA8`). -/
def rgba8 : UInt32 := 0

/-- The texel format of 8-bit gray and alpha (`IDEIL_R_GRAY_ALPHA`). -/
def grayAlpha : UInt32 := 1

/-- Sampling by the nearest texel (`IDEIL_R_POINT`). -/
def point : UInt32 := 0

/-- Bilinear sampling (`IDEIL_R_BILINEAR`). -/
def bilinear : UInt32 := 1

/-- The lookup table kind of a mask of a formula (`key`). -/
def maskKind : UInt32 := 0

/-- The lookup table kind of a picture: an image tab or a file the chrome draws (`key`). -/
def pictureKind : UInt32 := 1

/-- The largest texture id. The native table has the ids 1 to `maxId`; 0 names no texture. -/
def maxId : UInt32 := 4095

/-- A list of commands, as the bytes that the native side reads. -/
structure Cmds where
  /-- The words of the commands so far. -/
  bytes : ByteArray := ByteArray.empty
deriving Inhabited

namespace Cmds

/-- `c` with the word `w` added, least significant byte first. -/
def word (c : Cmds) (w : UInt32) : Cmds :=
  ⟨((((c.bytes.push w.toUInt8).push (w >>> 8).toUInt8).push (w >>> 16).toUInt8).push
    (w >>> 24).toUInt8)⟩

/-- `c` with the count of the bytes of `b`, then `b`, then zeros to the next whole word. -/
def blob (c : Cmds) (b : ByteArray) : Cmds := Id.run do
  let mut out := (c.word b.size.toUInt32).bytes ++ b
  for _ in [0:(4 - b.size % 4) % 4] do
    out := out.push 0
  return ⟨out⟩

/-- The texture `id` made new, `w × h` texels of format `fmt`, filled from `px` (rows from the
top). When `px` is empty, every texel is zero. -/
def new (c : Cmds) (id w h fmt : UInt32) (px : ByteArray) : Cmds :=
  ((((c.word 1).word id).word w).word h |>.word fmt).blob px

/-- The texels (`x`, `y`, `w`, `h`) of texture `id` replaced by `px` (its format, rows from the
top). -/
def update (c : Cmds) (id x y w h : UInt32) (px : ByteArray) : Cmds :=
  (((((c.word 2).word id).word x).word y).word w |>.word h).blob px

/-- Texture `id` freed, and its name (`key`) dropped from its table. -/
def free (c : Cmds) (id : UInt32) : Cmds := (c.word 3).word id

/-- Texture `id` sampled by filter `f` (`point`, `bilinear`). -/
def filter (c : Cmds) (id f : UInt32) : Cmds := ((c.word 4).word id).word f

/-- The edges of texture `id` clamped. -/
def clamp (c : Cmds) (id : UInt32) : Cmds := (c.word 5).word id

/-- The queued draws sent to the GPU. A texture that a queued draw uses can be freed after it. -/
def flush (c : Cmds) : Cmds := c.word 6

/-- The glyph table's entry for code point `cp` under `key`: the rectangle (`x`, `y`, `w`, `h`) of
texture `id` (0: nothing to draw), the offsets `ox` and `oy` of its bitmap in device pixels, and
its advance `adv` (the bits of a 32-bit float; -1 when no font has the code point). -/
def glyph (c : Cmds) (cp key id x y w h : UInt32) (ox oy : Int) (adv : UInt32) : Cmds :=
  let i (v : Int) : UInt32 := (if v < 0 then 2 ^ 32 + v else v).toNat.toUInt32
  ((((((((((c.word 7).word cp).word key).word id).word x).word y).word w).word h).word (i ox)).word
    (i oy)).word adv

/-- Every entry of the glyph table dropped. -/
def glyphsClear (c : Cmds) : Cmds := c.word 8

/-- Texture `id` named `k` in the table of `kind` (`maskKind`, `pictureKind`). The name stays
when the texture could not be made: the drawing code then draws nothing for it. -/
def key (c : Cmds) (id kind : UInt32) (k : String) : Cmds :=
  (((c.word 9).word id).word kind).blob k.toUTF8

end Cmds

/-- The texture ids that are free: those below `next` that were given back, and every id from
`next` to `maxId`. -/
structure Ids where
  /-- The lowest id never taken. -/
  next : UInt32 := 1
  /-- The ids given back. -/
  free : List UInt32 := []
deriving Inhabited

namespace Ids

/-- A free id, and the ids without it. The result is `none` when every id from 1 to `maxId` is
in use. -/
def take (s : Ids) : Option UInt32 × Ids :=
  match s.free with
  | i :: rest => (some i, { s with free := rest })
  | [] => if s.next ≤ maxId then (some s.next, { s with next := s.next + 1 }) else (none, s)

/-- The ids with `i` given back. -/
def give (s : Ids) (i : UInt32) : Ids := if i == 0 then s else { s with free := i :: s.free }

end Ids

end IdeilGui.TexCmd
