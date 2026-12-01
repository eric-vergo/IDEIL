/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Display width of characters

`charWidth c` is the number of terminal cells that `c` takes:

* 0 for combining marks and zero-width characters;
* 2 for East Asian Wide and Fullwidth characters and for emoji;
* 1 for all other characters.

Symbols of ambiguous width (`∀ ⊢ ℕ ⟨⟩ α`) are 1, as in Terminal.app and `wcwidth` (which pyte uses).
The bidirectional controls and the invisible format characters (`Ideil.Core.Invisible`) take one
cell each, because the screen draws them as a visible marker (`Screen.safeChar`, the editor). The
table is a sorted array of inclusive ranges, and a bisection searches it. See
`docs/design/editor-buffer.md`.
-/

namespace Ideil.Term

/-- Sorted, disjoint, inclusive codepoint ranges with their width (0 or 2). -/
def widthTable : Array (Nat × Nat × Nat) := #[
  (0x0300, 0x034E, 0), (0x0350, 0x036F, 0), (0x0483, 0x0489, 0), (0x0591, 0x05BD, 0),
  (0x1100, 0x115E, 2),
  (0x1AB0, 0x1AFF, 0), (0x1DC0, 0x1DFF, 0),
  (0x20D0, 0x20FF, 0),
  (0x2E80, 0x303E, 2), (0x3041, 0x3163, 2), (0x3165, 0x33FF, 2), (0x3400, 0x4DBF, 2),
  (0x4E00, 0x9FFF, 2),
  (0xA000, 0xA4CF, 2), (0xAC00, 0xD7A3, 2), (0xF900, 0xFAFF, 2),
  (0xFE20, 0xFE2F, 0), (0xFE30, 0xFE4F, 2),
  (0xFF00, 0xFF60, 2), (0xFFE0, 0xFFE6, 2),
  (0x1F300, 0x1F64F, 2), (0x1F680, 0x1F6FF, 2), (0x1F900, 0x1F9FF, 2), (0x1FA70, 0x1FAFF, 2),
  (0x20000, 0x3FFFD, 2)]

/-- The cells that `c` takes (0, 1 or 2). Control characters count 1, because the screen shows them
as their control picture or as a blank. The bidirectional and invisible characters also count 1,
because they show as a marker. -/
def charWidth (c : Char) : Nat := Id.run do
  let n := c.toNat
  if n < 0x300 then return 1
  -- largest entry whose start is ≤ n
  let mut lo := 0
  let mut hi := widthTable.size
  while lo + 1 < hi do
    let mid := (lo + hi) / 2
    if widthTable[mid]!.1 ≤ n then lo := mid else hi := mid
  let (a, b, w) := widthTable[lo]!
  return if a ≤ n && n ≤ b then w else 1

/-- Total cells of a list of characters. -/
def listWidth (cs : List Char) : Nat := cs.foldl (fun acc c => acc + charWidth c) 0

/-- The index of the codepoint of `cs` that covers cell `x` (from the first codepoint). Past the
end, the result is the end index plus the cells that are left (callers clamp). A zero-width
codepoint is never the answer, because it belongs to the glyph before it. -/
def listColAtWidth (cs : List Char) (x : Nat) : Nat := Id.run do
  let mut acc := 0
  let mut i := 0
  for c in cs do
    let w := charWidth c
    if acc + w > x then return i
    acc := acc + w
    i := i + 1
  return i + (x - acc)

/-- The caret index nearest to the cell position `x100` (in hundredths of a cell). This is the glyph
under the position (a wide glyph covers both cells). If the position is on the right half of the
glyph, it is the glyph after it, past its zero-width marks (combining marks stay with their base).
-/
def listColNearest (cs : List Char) (x100 : Nat) : Nat := Id.run do
  let mut acc := 0
  let mut i := 0
  let mut after := false
  for c in cs do
    let w := charWidth c
    if after then
      if w == 0 then i := i + 1 else return i
    else if (acc + w) * 100 > x100 then
      if 2 * (x100 - acc * 100) < w * 100 then return i
      after := true; i := i + 1
    else
      acc := acc + w
      i := i + 1
  if after then return i
  return i + (x100 / 100 - min (x100 / 100) acc)

/-- Cells of the whole string. -/
def _root_.String.displayWidth (s : String) : Nat := listWidth s.toList

/-- Cells of the first `cols` codepoints of `s`. -/
def prefixWidth (s : String) (cols : Nat) : Nat := listWidth (s.toList.take cols)

/-- Inverse of `prefixWidth`: the codepoint index under cell `x` (for mouse clicks). -/
def colAtWidth (s : String) (x : Nat) : Nat := listColAtWidth s.toList x

end Ideil.Term
