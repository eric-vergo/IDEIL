/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer
import Ideil.Lang.MathScan
import Ideil.Lang.TexUnicode
import Ideil.Term.Width

/-!
# The editor's display map (inline math preview)

Pure. Where the editor's buffer columns and lines land on screen when the inline math preview
replaces formulas by their rendered images.

* `LineMap`: one visible line as segments from the horizontal scroll (`origin`, a buffer column)
  on: `text` runs of buffer columns drawn as text, and `conceal` spans drawn as `cells` cells of
  rendered math. `toDisplay` / `toBuffer` convert a buffer column to the cell offset from `origin`
  and back. The identity map (one text segment, the math preview off or no span on the line)
  computes exactly what plain text layout computes (`listWidth`, `listColAtWidth`,
  `listColNearest`).
* `ViewRows`: screen rows of the editor from `scrollLine` on; a line holding display math gets
  `extraRows` rows below it (one per display span ending on it). Without math every row is its
  own line (`rowAt r = (scrollLine + r, 0)`).
* `spanRevealed`: the rule that shows a span's source (caret inside, selection, diagnostic or
  current find match touching it, or cut by the horizontal scroll).

## References

* `docs/decisions/WP6-M1-display-map.md`: the display map.
-/

namespace Ideil.UI

open Ideil.Core
open Ideil.Lang.MathScan (MathSpan)
open Ideil.Term (charWidth listWidth listColAtWidth listColNearest)

/-- A segment of a displayed line. -/
inductive Seg where
  /-- Buffer columns `[bufFrom, bufTo)` drawn as text. -/
  | text (bufFrom bufTo : Nat)
  /-- A concealed span drawn as `cells` cells of rendered math. -/
  | conceal (span : MathSpan) (cells : Nat)
deriving BEq, Repr, Inhabited

/-- One line as displayed from buffer column `origin` on. -/
structure LineMap where
  /-- The 0-based buffer line. -/
  line : Nat
  /-- The segments from `origin` on, left to right. -/
  segs : Array Seg
  /-- Rows of display math below the line. -/
  extraRows : Nat := 0
  /-- The first buffer column shown (the editor's `scrollCol`). -/
  origin : Nat := 0
  /-- The line's characters. -/
  chars : Array Char := #[]
deriving Inhabited

/-- The span's start and end as positions. -/
def spanRange (sp : MathSpan) : Pos × Pos := (⟨sp.line, sp.start⟩, ⟨sp.stopLine, sp.stop⟩)

/-- The cells a concealed span takes when it is not drawn (the terminal): the approximation's width
(at least 1) for inline math, nothing for a one-line display span (its block shows it). -/
def placeholderCells (sp : MathSpan) : Nat :=
  if sp.display then 0 else max 1 (listWidth (Ideil.Lang.TexUnicode.approx sp.tex).toList)

/-- Whether a span shows its source: the caret in `[start, stop]`, the selection intersecting it,
a range in `touch` (diagnostics, the current find match) touching it, or (for a one-line span)
its start left of the horizontal scroll `origin`. -/
def spanRevealed (sp : MathSpan) (caret : Pos) (sel : Option (Pos × Pos))
    (touch : Array (Pos × Pos)) (origin : Nat := 0) : Bool :=
  let (a, b) := spanRange sp
  (a ≤ caret && caret ≤ b) ||
  (match sel with | some (x, y) => x < b && a < y | none => false) ||
  touch.any (fun (x, y) => x ≤ b && a ≤ y) ||
  (sp.start < origin)

namespace LineMap

/-- The identity map of `text` from `origin`. -/
def identity (line : Nat) (text : String) (origin : Nat) : LineMap :=
  let chars := text.toList.toArray
  { line, origin, chars, segs := if origin < chars.size then #[.text origin chars.size] else #[] }

/-- Build the map of line `line` (text `text`) shown from `origin`: the one-line spans of `spans`
(those ending on the line) that are not `shown` are concealed in `cells sp` cells; every display
span ending on the line adds a row below it. -/
def build (line : Nat) (text : String) (spans : Array MathSpan) (origin : Nat)
    (shown : MathSpan → Bool) (cells : MathSpan → Nat := placeholderCells) : LineMap := Id.run do
  let chars := text.toList.toArray
  let len := chars.size
  let extraRows := (spans.filter (·.display)).size
  let mut segs : Array Seg := #[]
  let mut at_ := origin
  for sp in spans do
    if !sp.singleLine || sp.line != line || sp.start < at_ || sp.stop > len || shown sp then
      continue
    if sp.start > at_ then segs := segs.push (.text at_ sp.start)
    segs := segs.push (.conceal sp (cells sp))
    at_ := sp.stop
  if at_ < len then segs := segs.push (.text at_ len)
  return { line, segs, extraRows, origin, chars }

/-- Whether the map shows the line as plain text. -/
def isIdentity (m : LineMap) : Bool := m.segs.all fun | .text .. => true | .conceal .. => false

private def width (m : LineMap) (a b : Nat) : Nat := Id.run do
  let mut w := 0
  for i in [a:b] do w := w + charWidth (m.chars.getD i ' ')
  return w

/-- The cell offset (from `origin`) of buffer column `bufCol` (`bufCol ≥ origin`); columns past
the end of the line count one cell each; a column inside a concealed span maps to its first
cell. -/
def toDisplay (m : LineMap) (bufCol : Nat) : Nat := Id.run do
  let mut acc := 0
  for s in m.segs do
    match s with
    | .text a b =>
      if bufCol < b then return acc + m.width a (max a bufCol)
      acc := acc + m.width a b
    | .conceal sp cells =>
      if bufCol < sp.stop then return acc
      acc := acc + cells
  return acc + (bufCol - max m.chars.size m.origin)

/-- The buffer column under cell offset `dispCol` (from `origin`). `frac = 0` (the terminal): the
glyph covering the cell; `frac > 0` (the GUI, the point inside the cell in percent): the nearest
glyph boundary. A cell of a concealed span gives the span's start on its left half and its end
on its right half. Past the end: the end plus the remaining cells. -/
def toBuffer (m : LineMap) (dispCol : Nat) (frac : Nat := 50) : Nat := Id.run do
  let mut acc := 0
  let n := m.segs.size
  for h : k in [0:n] do
    match m.segs[k] with
    | .text a b =>
      let w := m.width a b
      if k + 1 == n || dispCol < acc + w then
        let cs := (m.chars.extract a b).toList
        let x := dispCol - acc
        let r :=
          if frac == 0 then listColAtWidth cs x else listColNearest cs (x * 100 + min frac 99)
        return a + (if k + 1 == n then r else min r (b - a))
      acc := acc + w
    | .conceal sp cells =>
      if dispCol < acc + cells then
        let pos := (dispCol - acc) * 100 + (if frac == 0 then 0 else min frac 99)
        return if 2 * pos < cells * 100 then sp.start else sp.stop
      acc := acc + cells
  return max m.chars.size m.origin + (dispCol - acc)

/-- Cells of the whole displayed line from `origin`. -/
def cells (m : LineMap) : Nat := m.toDisplay (max m.chars.size m.origin)

end LineMap

/-- The editor's screen rows from `top` (`scrollLine`): `rows[r] = (line, subRow)`, `subRow = 0`
the line itself, `k > 0` its `k`-th display block row. -/
structure ViewRows where
  /-- The first line shown (`scrollLine`). -/
  top : Nat := 0
  /-- Each screen row's `(line, subRow)`. -/
  rows : Array (Nat × Nat) := #[]
deriving Inhabited

namespace ViewRows

/-- Rows for a screen of `h` rows from line `top` of `lineCount` lines, `extra l` block rows below
line `l`. -/
def build (top h lineCount : Nat) (extra : Nat → Nat := fun _ => 0) : ViewRows := Id.run do
  let mut rows : Array (Nat × Nat) := Array.mkEmpty h
  let mut l := top
  while rows.size < h && l < lineCount do
    rows := rows.push (l, 0)
    for k in [1:extra l + 1] do
      if rows.size < h then rows := rows.push (l, k)
    l := l + 1
  return { top, rows }

/-- The line and sub-row on screen row `r`. -/
def rowAt (v : ViewRows) (r : Nat) : Option (Nat × Nat) := v.rows[r]?

/-- The screen row of line `line` (its own row), when it is on screen. -/
def rowOf? (v : ViewRows) (line : Nat) : Option Nat :=
  if line < v.top then none else v.rows.findIdx? (· == (line, 0))

/-- Rows holding content. -/
def total (v : ViewRows) : Nat := v.rows.size

end ViewRows

end Ideil.UI
