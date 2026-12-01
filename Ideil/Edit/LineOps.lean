/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer

/-!
# Line operations

Duplicate (below or above), move, indent and outdent the block of lines `lo..hi` (the cursor
line, or the lines the selection touches), and the Home toggle. Each block operation returns the
new buffer (cursor moved with its line) and the map for the other end of the selection.
-/

namespace Ideil.Edit.LineOps
open Ideil.Core

/-- The lines of a selection `[a, c)`: a selection ending at column 0 does not include that
line. -/
def selLines (a c : Pos) : Nat × Nat :=
  (a.line, if c.col == 0 && c.line > a.line then c.line - 1 else c.line)

private def slice (b : Buffer) (lo hi : Nat) : Array String := b.lines.extract lo (hi + 1)

/-- Copy lines `lo..hi` below themselves; the cursor goes to the copy. -/
def duplicateLines (b : Buffer) (lo hi : Nat) : Buffer × (Pos → Pos) :=
  let hi := min hi (b.lineCount - 1)
  let lo := min lo hi
  let n := hi + 1 - lo
  let lines := b.lines.extract 0 (hi + 1) ++ slice b lo hi ++ b.lines.extract (hi + 1) b.lines.size
  let mv (p : Pos) : Pos := if lo ≤ p.line && p.line ≤ hi then { p with line := p.line + n } else p
  (({ b with lines }).setCursor (mv b.cur), mv)

/-- Copy lines `lo..hi` above themselves; the cursor stays on the upper copy (where it was). -/
def copyLinesUp (b : Buffer) (lo hi : Nat) : Buffer × (Pos → Pos) :=
  let hi := min hi (b.lineCount - 1)
  let lo := min lo hi
  let lines := b.lines.extract 0 (hi + 1) ++ slice b lo hi ++ b.lines.extract (hi + 1) b.lines.size
  (({ b with lines }).setCursor b.cur, id)

/-- The spaces one indentation step adds (`Indent.unit`, two). -/
def indentStep : String := "  "

/-- Indent lines `lo..hi` by `indentStep`: every line of the block, but a blank line only when
the block is that one line (as VS Code); positions on an indented line move with its text. -/
def indentLines (b : Buffer) (lo hi : Nat) : Buffer × (Pos → Pos) :=
  let hi := min hi (b.lineCount - 1)
  let lo := min lo hi
  let n := indentStep.length
  let hit (i : Nat) : Bool := lo ≤ i && i ≤ hi && (lo == hi || !(b.getLine i).isEmpty)
  let lines := b.lines.mapIdx fun i l => if hit i then indentStep ++ l else l
  let mv (p : Pos) : Pos := if hit p.line then { p with col := p.col + n } else p
  (({ b with lines }).setCursor (mv b.cur), mv)

/-- Outdent lines `lo..hi`: up to `indentStep`'s width of leading spaces (or one leading tab)
removed from each; positions move with the text, never before column 0. -/
def outdentLines (b : Buffer) (lo hi : Nat) : Buffer × (Pos → Pos) :=
  let hi := min hi (b.lineCount - 1)
  let lo := min lo hi
  let cut (l : String) : Nat :=
    if l.startsWith "\t" then 1 else min indentStep.length (l.toList.takeWhile (· == ' ')).length
  let inBlock (i : Nat) : Bool := lo ≤ i && i ≤ hi
  let lines := b.lines.mapIdx fun i l => if inBlock i then (l.drop (cut l)).toString else l
  let mv (p : Pos) : Pos :=
    if inBlock p.line then { p with col := p.col - min p.col (cut (b.getLine p.line)) } else p
  (({ b with lines }).setCursor (mv b.cur), mv)

/-- Move lines `lo..hi` up by one (`none` at the top). -/
def moveLinesUp (b : Buffer) (lo hi : Nat) : Option (Buffer × (Pos → Pos)) :=
  let hi := min hi (b.lineCount - 1)
  let lo := min lo hi
  if lo == 0 then none else
  let lines := b.lines.extract 0 (lo - 1) ++ slice b lo hi ++ #[b.getLine (lo - 1)] ++
    b.lines.extract (hi + 1) b.lines.size
  let mv (p : Pos) : Pos :=
    if lo ≤ p.line && p.line ≤ hi then { p with line := p.line - 1 }
    else if p.line == lo - 1 then { p with line := hi } else p
  some (({ b with lines }).setCursor (mv b.cur), mv)

/-- Move lines `lo..hi` down by one (`none` at the bottom). -/
def moveLinesDown (b : Buffer) (lo hi : Nat) : Option (Buffer × (Pos → Pos)) :=
  let hi := min hi (b.lineCount - 1)
  let lo := min lo hi
  if hi + 1 ≥ b.lineCount then none else
  let lines := b.lines.extract 0 lo ++ #[b.getLine (hi + 1)] ++ slice b lo hi ++
    b.lines.extract (hi + 2) b.lines.size
  let mv (p : Pos) : Pos :=
    if lo ≤ p.line && p.line ≤ hi then { p with line := p.line + 1 }
    else if p.line == hi + 1 then { p with line := lo } else p
  some (({ b with lines }).setCursor (mv b.cur), mv)

/-- Column of the first non-blank character of line `i` (the line length when blank). -/
def firstNonBlank (b : Buffer) (i : Nat) : Nat :=
  ((b.getLine i).toList.takeWhile (·.isWhitespace)).length

/-- Home: to the first non-blank column, or to column 0 when already there. -/
def homeToggle (b : Buffer) : Buffer :=
  let p := b.cur
  let f := firstNonBlank b p.line
  b.setCursor ⟨p.line, if p.col == f then 0 else f⟩

end Ideil.Edit.LineOps
