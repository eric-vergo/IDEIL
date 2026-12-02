/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Shot
import LeanTests.Support.Check

/-!
# The kept pixels of a shot

`IdeilGui.Shot.ofKept` reads the pixels that the C side kept for a shot (a 12-byte header, then
RGBA rows). An empty readback (a window with no size), a short one and one whose size does not
match its header give no image, and are read without an index past the end; a whole one gives
the image, RGB when the header asks to drop the alpha.
-/

namespace LeanTests.KeptShots

open IdeilGui.Shot
open LeanTests.Support (Check)

/-- The kept bytes: the width, the height and the alpha flag as 32-bit little-endian numbers, then
`px`. -/
def kept (w h drop : UInt32) (px : List UInt8) : ByteArray :=
  let le := fun (n : UInt32) => [n.toUInt8, (n >>> 8).toUInt8, (n >>> 16).toUInt8,
    (n >>> 24).toUInt8]
  ⟨(le w ++ le h ++ le drop ++ px).toArray⟩

/-- The checks of `ofKept` and of the reader of the numbers of its header. -/
def run (check : Check) : IO Unit := do
  check "kept shot: an empty readback gives no image" (ofKept ByteArray.empty).isNone ""
  check "kept shot: a readback shorter than its header gives no image"
    (ofKept ⟨#[2, 0, 0, 0, 2]⟩).isNone ""
  check "kept shot: a number past the end of the bytes reads as 0"
    (le32 ByteArray.empty 0 == 0 && le32 ⟨#[7, 1]⟩ 0 == 263) ""
  check "kept shot: a size that does not match the header gives no image"
    (ofKept (kept 2 1 0 [1, 2, 3, 4])).isNone ""
  check "kept shot: a side of 0 gives no image" (ofKept (kept 0 1 0 [])).isNone ""
  let rgba := ofKept (kept 2 1 0 [1, 2, 3, 4, 5, 6, 7, 8])
  check "kept shot: whole pixels give the RGBA image of the header's size"
    (rgba.any fun im => im.width == 2 && im.height == 1 && im.mode == .rgba &&
      im.data.toList == [1, 2, 3, 4, 5, 6, 7, 8]) ""
  let rgb := ofKept (kept 1 1 1 [9, 8, 7, 255])
  check "kept shot: a header that drops the alpha gives an RGB image"
    (rgb.any fun im => im.mode == .rgb && im.data.toList == [9, 8, 7]) ""

end LeanTests.KeptShots
