/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Text

/-!
# Text buffer

A buffer is an array of lines (never empty) plus a cursor. Columns count Unicode scalar values
(codepoints), not bytes. All operations are total: a cursor out of range is clamped before use.

## Main definitions

* `Pos`, `Buffer`: a position and the buffer with its cursor and goal column.
* `Buffer.ofString`, `Buffer.toString`: conversion from and to text.
* `Buffer.moveLeft` … `Buffer.moveDocEnd`, `Buffer.wordLeft`, `Buffer.wordRight`: cursor movement.
* `Buffer.insertText`, `Buffer.backspace`, `Buffer.delete`, `Buffer.deleteRange`: editing.
-/

namespace Ideil.Core

/-- A position in a buffer: 0-based line and 0-based codepoint column. -/
structure Pos where
  /-- The 0-based line. -/
  line : Nat
  /-- The 0-based column, in codepoints. -/
  col : Nat
deriving Repr, BEq, DecidableEq, Inhabited

instance : Ord Pos where
  compare a b := match compare a.line b.line with
    | .eq => compare a.col b.col
    | o => o

instance : LT Pos := ltOfOrd
instance : LE Pos := leOfOrd

/-- A text buffer: its lines (never empty), the cursor, the goal column, and the cut the last edit
made (an optimisation only: see `hint`). -/
structure Buffer where
  /-- Lines without their terminating newline. Invariant: `lines.size ≥ 1`. -/
  lines : Array String := #[""]
  /-- The cursor; may be out of range, every operation clamps it first (`cur`). -/
  cursor : Pos := ⟨0, 0⟩
  /-- Column the cursor tries to return to on vertical movement. -/
  goalCol : Nat := 0
  /-- The cut the last edit made in the line it built (`Text.Hint`): the cuts and reads at the
  caret on that line walk from it. Equal for every two buffers in the logic (a `Squash`), so no
  statement about a buffer depends on it. -/
  hint : Text.Hint := .none
deriving Repr, Inhabited

namespace Buffer

/-- Number of codepoints in `s`. -/
@[inline] def lineLen (s : String) : Nat := s.length

/-- The number of lines (at least 1). -/
def lineCount (b : Buffer) : Nat := b.lines.size

/-- Line `i` (0-based) without its newline, or `""` when `i` is out of range. -/
def getLine (b : Buffer) (i : Nat) : String := b.lines.getD i ""

/-- Build a buffer from lines; an empty array becomes one empty line. -/
def ofLines (ls : Array String) : Buffer :=
  { lines := if ls.isEmpty then #[""] else ls }

/-- The lines of `s` split on `\n`, as `s.splitOn "\n"` gives them, in one pass over its bytes
straight into an array (a large file's text is not first turned into a list of lines). -/
def splitLines (s : String) : Array String := Id.run do
  let n := s.utf8ByteSize
  let mut out : Array String := #[]
  let mut start := 0
  for h : i in [0:n] do
    if s.getUTF8Byte ⟨i⟩ (by simp [String.Pos.Raw.lt_iff]; exact h.2.1) == 10 then
      out := out.push (String.Pos.Raw.extract s ⟨start⟩ ⟨i⟩)
      start := i + 1
  return out.push (String.Pos.Raw.extract s ⟨start⟩ ⟨n⟩)

/-- How many `\n` bytes `s` holds (one less than `(s.splitOn "\n").length`), counted without
splitting it. -/
def newlines (s : String) : Nat := Id.run do
  let mut n := 0
  for h : i in [0:s.utf8ByteSize] do
    if s.getUTF8Byte ⟨i⟩ (by simp [String.Pos.Raw.lt_iff]; exact h.2.1) == 10 then n := n + 1
  return n

/-- Split text on `\n`. `"a\nb"` gives two lines; `"a\n"` gives `["a", ""]`. -/
def ofString (s : String) : Buffer :=
  ofLines (splitLines s)

/-- Join lines with `\n` (inverse of `ofString`). -/
def toString (b : Buffer) : String :=
  "\n".intercalate b.lines.toList

/-- Clamp a position into the buffer. -/
def clamp (b : Buffer) (p : Pos) : Pos :=
  let line := min p.line (b.lineCount - 1)
  ⟨line, min p.col (lineLen (b.getLine line))⟩

/-- Set the cursor (clamped) and reset the goal column. -/
def setCursor (b : Buffer) (p : Pos) : Buffer :=
  let p := b.clamp p
  { b with cursor := p, goalCol := p.col }

/-- Set the cursor line, keeping the goal column. -/
private def setLineKeepGoal (b : Buffer) (line : Nat) : Buffer :=
  let line := min line (b.lineCount - 1)
  { b with cursor := ⟨line, min b.goalCol (lineLen (b.getLine line))⟩ }

/-- The cursor clamped into the buffer. -/
def cur (b : Buffer) : Pos := b.clamp b.cursor

/-! ## Movement -/

/-- The cursor one column left; at column 0 it moves to the end of the previous line. Resets the
goal column. -/
def moveLeft (b : Buffer) : Buffer :=
  let p := b.cur
  if p.col > 0 then b.setCursor ⟨p.line, p.col - 1⟩
  else if p.line > 0 then b.setCursor ⟨p.line - 1, lineLen (b.getLine (p.line - 1))⟩
  else b.setCursor p

/-- The cursor one column right; at the end of a line it moves to the start of the next. Resets the
goal column. -/
def moveRight (b : Buffer) : Buffer :=
  let p := b.cur
  if p.col < lineLen (b.getLine p.line) then b.setCursor ⟨p.line, p.col + 1⟩
  else if p.line + 1 < b.lineCount then b.setCursor ⟨p.line + 1, 0⟩
  else b.setCursor p

/-- The cursor `n` lines up (stopping at the first line), keeping the goal column. -/
def moveUp (b : Buffer) (n : Nat := 1) : Buffer :=
  b.setLineKeepGoal (b.cur.line - n)

/-- The cursor `n` lines down (stopping at the last line), keeping the goal column. -/
def moveDown (b : Buffer) (n : Nat := 1) : Buffer :=
  b.setLineKeepGoal (b.cur.line + n)

/-- The cursor to column 0 of its line. -/
def moveHome (b : Buffer) : Buffer := b.setCursor ⟨b.cur.line, 0⟩

/-- The cursor to the end of its line. -/
def moveEnd (b : Buffer) : Buffer :=
  b.setCursor ⟨b.cur.line, lineLen (b.getLine b.cur.line)⟩

/-- The cursor `page` lines up (at least one line), keeping the goal column. -/
def pageUp (b : Buffer) (page : Nat) : Buffer := b.moveUp (max page 1)

/-- The cursor `page` lines down (at least one line), keeping the goal column. -/
def pageDown (b : Buffer) (page : Nat) : Buffer := b.moveDown (max page 1)

/-- The cursor to the start of the document. -/
def moveDocStart (b : Buffer) : Buffer := b.setCursor ⟨0, 0⟩

/-- The cursor to the end of the document. -/
def moveDocEnd (b : Buffer) : Buffer :=
  let l := b.lineCount - 1
  b.setCursor ⟨l, lineLen (b.getLine l)⟩

/-! ## Editing -/

/-! The edits cut a line with `Text.splitAtCol` (Backspace and Delete with `Text.takeCol` and
`Text.dropCol`, which keep the parts on either side of the deleted character, each copied once):
the cut found in constant time on an ASCII line and otherwise by a walk from the last edit's cut on
that line (`hint`) or from the nearer end, the parts copied at memory speed. An edit within a line
records its new cut at the caret (`Text.ColHint.at`), so typing in the middle of a very long line
walks only as far as the caret moved. -/

/-- Insert a string that contains no newline at the cursor. -/
def insertInline (b : Buffer) (t : String) : Buffer :=
  let p := b.cur
  let (l, r) := Text.splitAtCol (b.getLine p.line) p.col b.hint
  let h := Text.ColHint.at (l ++ t) r
  let b := { b with lines := b.lines.set! p.line h.line, hint := Squash.mk h }
  b.setCursor ⟨p.line, p.col + lineLen t⟩

/-- Insert the character `c` at the cursor; `c` must not be a newline (use `insertNewline`). -/
def insertChar (b : Buffer) (c : Char) : Buffer :=
  b.insertInline (String.singleton c)

/-- Split the line at the cursor; the cursor ends at column 0 of the new line. The editor's Enter
does not call this: it runs `Ideil.Edit.Indent.insertNewline`, which also indents the new line and
drops the spaces after the cursor, and equals this split when there is nothing to indent or drop.
The tests and the proofs use it as that reference split. -/
def insertNewline (b : Buffer) : Buffer :=
  let p := b.cur
  let (l, r) := Text.splitAtCol (b.getLine p.line) p.col
  let before := b.lines.extract 0 p.line
  let after := b.lines.extract (p.line + 1) b.lines.size
  let b := { b with lines := before ++ #[l, r] ++ after }
  b.setCursor ⟨p.line + 1, 0⟩

/-- Insert arbitrary text (may contain `\n`). The line array is rebuilt once, not once per
inserted newline (a 40 000-line paste would be quadratic otherwise). -/
def insertText (b : Buffer) (t : String) : Buffer :=
  match t.splitOn "\n" with
  | [] => b
  | [one] => b.insertInline one
  | first :: rest =>
    let p := b.cur
    let (l, r) := Text.splitAtCol (b.getLine p.line) p.col b.hint
    let last := rest.getLast?.getD ""
    let mid := rest.dropLast.toArray
    let before := b.lines.extract 0 p.line
    let after := b.lines.extract (p.line + 1) b.lines.size
    let h := Text.ColHint.at last r
    let b := { b with
      lines := before ++ #[l ++ first] ++ mid ++ #[h.line] ++ after, hint := Squash.mk h }
    b.setCursor ⟨p.line + rest.length, lineLen last⟩

/-- Delete the character before the cursor, joining lines at column 0. -/
def backspace (b : Buffer) : Buffer :=
  let p := b.cur
  if p.col > 0 then
    -- the part before the deleted character and the part after it, each copied once
    let line := b.getLine p.line
    let h := Text.ColHint.at (Text.takeCol line (p.col - 1) b.hint) (Text.dropCol line p.col b.hint)
    ({ b with lines := b.lines.set! p.line h.line, hint := Squash.mk h }).setCursor
      ⟨p.line, p.col - 1⟩
  else if p.line > 0 then
    let prev := b.getLine (p.line - 1)
    let joined := prev ++ b.getLine p.line
    -- one copy of the line array at most (none when it is not shared), not three
    ({ b with lines := (b.lines.eraseIdxIfInBounds p.line).set! (p.line - 1) joined }).setCursor
      ⟨p.line - 1, lineLen prev⟩
  else b.setCursor p

/-- Delete the character under the cursor, joining with the next line at EOL. -/
def delete (b : Buffer) : Buffer :=
  let p := b.cur
  let line := b.getLine p.line
  if p.col < lineLen line then
    let h := Text.ColHint.at (Text.takeCol line p.col b.hint) (Text.dropCol line (p.col + 1) b.hint)
    ({ b with lines := b.lines.set! p.line h.line, hint := Squash.mk h }).setCursor p
  else if p.line + 1 < b.lineCount then
    let joined := line ++ b.getLine (p.line + 1)
    ({ b with lines := (b.lines.eraseIdxIfInBounds (p.line + 1)).set! p.line joined }).setCursor p
  else b.setCursor p

/-! ## Ranges and words -/

/-- `(min a b, max a b)` after clamping. -/
def ordered (b : Buffer) (a c : Pos) : Pos × Pos :=
  let a := b.clamp a
  let c := b.clamp c
  if decide (a ≤ c) then (a, c) else (c, a)

/-- Text of the half-open range between `a` and `b` (either order), lines joined by `\n`. -/
def textRange (b : Buffer) (a c : Pos) : String :=
  let (a, c) := b.ordered a c
  if a.line == c.line then
    String.ofList (((b.getLine a.line).toList.drop a.col).take (c.col - a.col))
  else Id.run do
    let mut parts : Array String := #[String.ofList ((b.getLine a.line).toList.drop a.col)]
    for i in [a.line + 1:c.line] do
      parts := parts.push (b.getLine i)
    parts := parts.push (String.ofList ((b.getLine c.line).toList.take c.col))
    return "\n".intercalate parts.toList

/-- Delete the range between `a` and `b` (either order); the cursor ends at its start. -/
def deleteRange (b : Buffer) (a c : Pos) : Buffer :=
  let (a, c) := b.ordered a c
  if a == c then b.setCursor a else
  let l := (Text.splitAtCol (b.getLine a.line) a.col b.hint).1
  let r := (Text.splitAtCol (b.getLine c.line) c.col b.hint).2
  let before := b.lines.extract 0 a.line
  let after := b.lines.extract (c.line + 1) b.lines.size
  let h := Text.ColHint.at l r
  ({ b with lines := before ++ #[h.line] ++ after, hint := Squash.mk h }).setCursor a

/-- Identifier characters for word motions: Unicode letters, digits, `_`, `'`, `!`, `?`. -/
def isWordChar (c : Char) : Bool :=
  c.isAlphanum || c == '_' || c == '\'' || c == '!' || c == '?' ||
    (c.toNat ≥ 0x80 && !c.isWhitespace && !"→←↔∀∃λ·×∘≤≥≠⟨⟩⊢∧∨¬".contains c)

/-- Class of a character: 0 blank, 1 word, 2 other symbol. -/
private def charClass (c : Char) : Nat :=
  if c.isWhitespace then 0 else if isWordChar c then 1 else 2

/-- Ctrl-Left: to the start of the previous word (or symbol run); across line starts. -/
def wordLeft (b : Buffer) : Buffer :=
  let p := b.cur
  if p.col == 0 then b.moveLeft else
  -- read back from the cursor over the blanks and the run only (the line up to the cursor is
  -- taken by its bytes on an ASCII line: `Text.window`)
  let before := (Text.window (b.getLine p.line) 0 p.col b.hint).toSlice
  let blanks := (before.takeEndWhile (charClass · == 0)).copy.length
  let rest := before.dropEnd blanks
  let n := match rest.back? with
    | none => 0
    | some c => let k := charClass c; (rest.takeEndWhile (charClass · == k)).copy.length
  b.setCursor ⟨p.line, p.col - blanks - n⟩

/-- Ctrl-Right: to the end of the next word (or symbol run); across line ends. -/
def wordRight (b : Buffer) : Buffer :=
  let p := b.cur
  let line := b.getLine p.line
  if p.col ≥ lineLen line then b.moveRight else
  -- read on from the cursor over the blanks and the run only
  let after := (Text.window line p.col (lineLen line - p.col) b.hint).toSlice
  let blanks := (after.takeWhile (charClass · == 0)).copy.length
  let rest := after.drop blanks
  let n := match rest.front? with
    | none => 0
    | some c => let k := charClass c; (rest.takeWhile (charClass · == k)).copy.length
  b.setCursor ⟨p.line, p.col + blanks + n⟩

/-- The codepoints a word around a column is looked for on each side of it: half of VS Code's
`getWordAtText` window (`maxLen`, 1000), so that finding the word under the caret or the pointer
on a very long line reads at most this much of it. -/
def wordWindow : Nat := 500

/-- The word (identifier run, or symbol run) around column `p.col`: `(start, stop)` columns, at
most `wordWindow` codepoints on each side of the column (a longer run is cut there, as VS Code
cuts its word search). Only that window is read (the line is walked to it without copying, or
not at all on an ASCII line: `Text.window`), so a word on a very long line costs what a short one
costs. -/
def wordAt (b : Buffer) (p : Pos) : Nat × Nat :=
  let p := b.clamp p
  let line := b.getLine p.line
  let a := p.col - min p.col wordWindow
  let before := (Text.window line a (p.col - a) b.hint).toSlice
  let after := (Text.window line p.col wordWindow b.hint).toSlice
  let k := match after.front? with
    | some c => charClass c
    | none => match before.back? with | some c => charClass c | none => 0
  let leftN := (before.takeEndWhile (charClass · == k)).copy.length
  let rightN := (after.takeWhile (charClass · == k)).copy.length
  (p.col - leftN, p.col + rightN)

/-- Select-all: the anchor is the document start, the cursor the document end. -/
def selectAll (b : Buffer) : Pos × Buffer := (⟨0, 0⟩, b.moveDocEnd)

end Buffer

end Ideil.Core
