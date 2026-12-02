/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import PILean.Image.Ops

/-!
# Shots as PNG files

The GUI's shots (the full-window pictures of a scripted run, the canvas, and the web pages drawn
into a window shot) are written by PILean's PNG codec, in Lean. The C side reads the pixels back
from the GPU and keeps them (`c/ideil_gui_win.c`); `IdeilGui.Native` takes them and calls `save`.

## Main definitions

* `ofKept`: the kept pixels (a 12-byte header, then RGBA rows) as a PILean image.
* `save`: those pixels written as a PNG file.
* `overlay`: one PNG drawn, scaled, into a part of another PNG, saved in place.

## Implementation notes

The PNG writer is deterministic: the same pixels give the same bytes. The compression is PILean's
deflate at its default level. The files carry no colour chunk (`plain`). A shot that drops its
alpha (the 2x frame of `IDEIL_GUI_SCALE=2`) is written as RGB.
-/

namespace IdeilGui.Shot

open PILean

/-- The metadata of a shot: none. The pixels are the window's encoded values as drawn, with no
colour space named (no `sRGB` or `gAMA` chunk), so a viewer shows them as it shows an untagged
file. -/
def plain : Png.Metadata := { srgbIntent := none, gamma := none }

/-- The 32-bit little-endian number at byte `i` of `b` (0 past the end). -/
def le32 (b : ByteArray) (i : Nat) : Nat :=
  (b.get! i).toNat ||| (b.get! (i + 1)).toNat <<< 8 ||| (b.get! (i + 2)).toNat <<< 16 |||
    (b.get! (i + 3)).toNat <<< 24

/-- The kept pixels of `c/ideil_gui_win.c` (`ideil_gui_shot_take`): the width, the height and 1
when the alpha is to be dropped, each a 32-bit little-endian number, then `width * height` RGBA
pixels, rows from the top. The image is RGB when the alpha is dropped, else RGBA. `none` when `b`
is empty, its size does not match, or a side is 0. -/
def ofKept (b : ByteArray) : Option Image :=
  let w := le32 b 0
  let h := le32 b 4
  if b.size < 12 || w == 0 || h == 0 || b.size != 12 + w * h * 4 then none
  else
    let im : Image := { mode := .rgba, width := w, height := h, data := b.extract 12 b.size }
    some (if le32 b 8 == 1 then im.convert .rgb else im)

/-- Writes the kept pixels `b` (`ofKept`) as a PNG file at `path`. The result is `false` when there
are no pixels, or when the encoder or the file system refuses. -/
def save (path : String) (b : ByteArray) : IO Bool := do
  let some im := ofKept b | return false
  match im.writePng plain with
  | .ok bytes =>
    try IO.FS.writeBinFile path bytes; return true catch _ => return false
  | .error _ => return false

/-- Draws the PNG `over` into the PNG `base` at the pixel rectangle `x y w h`, scaled to it
(bilinear), over what is there (straight alpha, PILean's `alphaComposite`), and writes `base` again
in place. With `same`, only the part of `over` at that same rectangle is drawn (a window shot put
back where a web page has a hole); else all of `over`. The result is `false` when a file cannot be
read or decoded, the rectangle is empty, or the file cannot be written. -/
def overlay (base over : String) (same : Bool) (x y w h : Nat) : IO Bool := do
  if w == 0 || h == 0 then return false
  let read (p : String) : IO (Option Image) := do
    try
      match Image.readPng (← IO.FS.readBinFile p) with
      | .ok im => return some im
      | .error _ => return none
    catch _ => return none
  let some b ← read base | return false
  let some o ← read over | return false
  let part := if same then o.crop x y (x + w) (y + h) else o
  let out := b.alphaComposite (part.resize w h .bilinear) x y
  match out.writePng plain with
  | .ok bytes =>
    try IO.FS.writeBinFile base bytes; return true catch _ => return false
  | .error _ => return false

end IdeilGui.Shot
