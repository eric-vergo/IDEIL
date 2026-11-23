/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ImageSource

/-!
# Images: header probing and the zoom state

Pure. `Image.probe?` reads the width, height and format from the first bytes of a PNG, GIF, BMP
or JPEG file (no decoding: the GUI's raylib decodes the bytes the shell read and hashed,
`c/ideil_gui_image.c`; `withinBudget` bounds what it may be asked to decode). An image
tab is a read-only `EditorDoc` of kind `DocKind.image info` (`Ideil.UI.RunImage`); its zoom is
`EditorDoc.img`.

## References

* `docs/design/images-and-figures.md`: image tabs.
-/

namespace Ideil.UI

/-- What the header says about an image file, and its size on disk. -/
structure ImageInfo where
  /-- The width in pixels. -/
  w : Nat
  /-- The height in pixels. -/
  h : Nat
  /-- `PNG`, `GIF`, `BMP` or `JPEG`. -/
  format : String
  /-- The file's size on disk in bytes. -/
  bytes : Nat := 0
  /-- The source record of an image PILean generated, with the verdict of a manifest beside it
  (`Ideil.UI.ImageSource`; read by the shell, `App.Files.probeImage`). -/
  source : Option ImageSource := none
  /-- While the shell reads the file in a task (`App.Files.probeImage`), the probe's number: the
  tab then shows "checking…" and no picture, and only that probe's answer fills it in
  (`State.imageProbedMsg`). `none` once the header was read. -/
  checking : Option Nat := none
  /-- The lower-case hexadecimal SHA-256 of the file's bytes as the probe read them, once: the
  bytes the header above, the source record, the manifest's verdict and the GUI's picture are all
  about (`App.Files.probeImage`; the picture is decoded from those same bytes, keyed by this
  hash, `textureKey`). `""` while none were read. -/
  sha : String := ""
  /-- Why the file, read again after it changed on disk, is no picture now (it vanished, is being
  written, is no image): the tab stays open without a picture, a source line or a verdict until
  the file reads as an image again. -/
  unreadable : Option String := none
deriving Repr, BEq, Inhabited

/-- An image tab's zoom. -/
structure ImageView where
  /-- 0 = fit to the area (aspect kept); else percent of the image's pixel size. -/
  scalePct : Nat := 0
deriving Repr, BEq, Inhabited

namespace Image

/-- The suffixes opened as images (lowercased). -/
def suffixes : List String := [".png", ".jpg", ".jpeg", ".gif", ".bmp"]

/-- Whether `p` ends in one of `suffixes`, ignoring case. -/
def isImagePath (p : System.FilePath) : Bool :=
  let l := p.toString.map Char.toLower
  suffixes.any (l.endsWith ·)

/-- How many bytes `probe?` needs at most (an EXIF APP1 segment can come before the JPEG SOF). -/
def probeBytes : Nat := 131072

private def u8 (b : ByteArray) (i : Nat) : Nat := (b.get! i).toNat
private def be16 (b : ByteArray) (i : Nat) : Nat := u8 b i * 256 + u8 b (i + 1)
private def le16 (b : ByteArray) (i : Nat) : Nat := u8 b i + u8 b (i + 1) * 256
private def be32 (b : ByteArray) (i : Nat) : Nat := be16 b i * 65536 + be16 b (i + 2)
private def le32 (b : ByteArray) (i : Nat) : Nat := le16 b i + le16 b (i + 2) * 65536

/-- `|x|` of a little-endian signed 32-bit value (a BMP's height is negative when top-down). -/
private def absI32 (n : Nat) : Nat := if n ≥ 2147483648 then 4294967296 - n else n

private def startsWith (b : ByteArray) (sig : List Nat) : Bool :=
  b.size ≥ sig.length && (List.range sig.length).all fun i => u8 b i == sig[i]!

/-- JPEG: walk the marker segments from offset 2 to the first SOFn (C0..CF except C4, C8, CC);
its height is at +5 and its width at +7 (big-endian). -/
private def jpeg (b : ByteArray) : Option (Nat × Nat) := Id.run do
  let mut i := 2
  for _ in [0:b.size] do
    if i + 1 ≥ b.size then return none
    if u8 b i != 0xFF then return none
    let m := u8 b (i + 1)
    if m == 0xFF then  -- fill byte
      i := i + 1
      continue
    if m == 0x01 || (0xD0 ≤ m && m ≤ 0xD7) then  -- no length
      i := i + 2
      continue
    if m == 0xD9 || m == 0xDA then return none  -- end of image / scan data before any SOF
    if i + 3 ≥ b.size then return none
    let len := be16 b (i + 2)
    if 0xC0 ≤ m && m ≤ 0xCF && m != 0xC4 && m != 0xC8 && m != 0xCC then
      if i + 8 ≥ b.size then return none
      return some (be16 b (i + 7), be16 b (i + 5))
    if len < 2 then return none
    i := i + 2 + len
  return none

/-- `(width, height, format)` from a file's first bytes; `none` when the header is not one of
PNG, GIF, BMP, JPEG, is truncated, or says 0 × 0. -/
def probe? (b : ByteArray) : Option (Nat × Nat × String) :=
  let r : Option (Nat × Nat × String) :=
    if startsWith b [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A] then
      if b.size ≥ 24 && startsWith (b.extract 12 16) [0x49, 0x48, 0x44, 0x52] then
        some (be32 b 16, be32 b 20, "PNG") else none
    else if startsWith b [0x47, 0x49, 0x46, 0x38] then  -- GIF8
      if b.size ≥ 10 then some (le16 b 6, le16 b 8, "GIF") else none
    else if startsWith b [0x42, 0x4D] then  -- BM
      if b.size < 26 then none
      else if le32 b 14 == 12 then some (le16 b 18, le16 b 20, "BMP")  -- OS/2 core header
      else some (absI32 (le32 b 18), absI32 (le32 b 22), "BMP")
    else if startsWith b [0xFF, 0xD8] then
      (jpeg b).map fun (w, h) => (w, h, "JPEG")
    else none
  r.filter fun (w, h, _) => w > 0 && h > 0

/-- The longest side an image tab decodes, in pixels (the GPU's largest texture side). -/
def maxSide : Nat := 16384

/-- The most pixels an image tab decodes (64 Mpx: 256 MiB as RGBA). A header that says more is
refused before anything is decoded, so a small file cannot make the GUI allocate more. -/
def maxPixels : Nat := 64 * 1024 * 1024

/-- Whether a picture of `w` × `h` pixels is within `maxSide` and `maxPixels`. -/
def withinBudget (w h : Nat) : Bool := w ≤ maxSide && h ≤ maxSide && w * h ≤ maxPixels

/-- The file extension raylib decodes the format `f` (`ImageInfo.format`) by. -/
def extOf (f : String) : String :=
  match f with
  | "PNG" => ".png"
  | "GIF" => ".gif"
  | "BMP" => ".bmp"
  | _ => ".jpg"

/-- `12 KB`, `75 B`, `1.5 MB`. -/
def bytesText (n : Nat) : String :=
  if n < 1024 then s!"{n} B"
  else if n < 1048576 then s!"{(n + 512) / 1024} KB"
  else
    let t := (n * 10 + 524288) / 1048576
    s!"{t / 10}.{t % 10} MB"

/-- The zoom steps in percent (`zoomIn`/`zoomOut`, the toolbar's `[+]`/`[−]`, the wheel). -/
def steps : List Nat := [25, 50, 75, 100, 150, 200, 300, 400]

/-- One step bigger: from fit (0) to 100; at 400 it stays. -/
def zoomIn (pct : Nat) : Nat :=
  if pct == 0 then 100 else (steps.find? (· > pct)).getD 400

/-- One step smaller: from fit (0) to 75; at 25 it stays. -/
def zoomOut (pct : Nat) : Nat :=
  if pct == 0 then 75 else (steps.reverse.find? (· < pct)).getD 25

/-- The toolbar's indicator: `fit` or `150%`. -/
def scaleText (pct : Nat) : String := if pct == 0 then "fit" else s!"{pct}%"

end Image

/-- The key of the GUI's picture of these bytes: their SHA-256 and the format's extension
(`Image.extOf`); `none` without bytes read, or when the file is unreadable now. -/
def ImageInfo.textureKey (i : ImageInfo) : Option String :=
  if i.sha.isEmpty || i.unreadable.isSome || i.checking.isSome then none
  else some (i.sha ++ Image.extOf i.format)

/-- `640×480 PNG`. -/
def ImageInfo.dimText (i : ImageInfo) : String := s!"{i.w}×{i.h} {i.format}"

/-- `640×480 PNG 12 KB`. -/
def ImageInfo.sizeText (i : ImageInfo) : String := s!"{i.dimText} {Image.bytesText i.bytes}"

end Ideil.UI
