/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Text

/-!
# Text buffer

A buffer is an array of lines (never empty) and a cursor. Columns count Unicode scalar values
(codepoints), not bytes. All operations are total: the operations clamp a cursor that is out of
range before they use it.

## Main definitions

* `Pos`, `Buffer`: a position, and the buffer with its cursor and goal column.
* `Buffer.ofString`, `Buffer.toString`: the conversion from and to text.
* `Buffer.moveLeft` … `Buffer.moveDocEnd`, `Buffer.wordLeft`, `Buffer.wordRight`: the movement of
  the cursor.
* `Buffer.insertText`, `Buffer.backspace`, `Buffer.delete`, `Buffer.deleteRange`: the edits.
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

/-- A text buffer. It holds its lines (never empty), the cursor, the goal column, and the cut that
the last edit made. The cut is only an optimization (see `hint`). -/
structure Buffer where
  /-- The lines, without their newline at the end. Invariant: `lines.size ≥ 1`. -/
  lines : Array String := #[""]
  /-- The cursor. It can be out of range, because each operation clamps it first (`cur`). -/
  cursor : Pos := ⟨0, 0⟩
  /-- Column the cursor tries to return to on vertical movement. -/
  goalCol : Nat := 0
  /-- The cut that the last edit made in the line that it built (`Text.Hint`). The cuts and reads at
  the caret on that line start from it. In the logic, any two buffers have the same hint (a
  `Squash`). Thus, no statement about a buffer depends on it. -/
  hint : Text.Hint := .none
deriving Repr, Inhabited

namespace Buffer

/-- Number of codepoints in `s`. -/
@[inline] def lineLen (s : String) : Nat := s.length

/-- The number of lines (at least 1). -/
def lineCount (b : Buffer) : Nat := b.lines.size

/-- Line `i` (0-based) without its newline, or `""` when `i` is out of range. -/
def getLine (b : Buffer) (i : Nat) : String := b.lines.getD i ""

/-- Builds a buffer from lines. An empty array becomes one empty line. -/
def ofLines (ls : Array String) : Buffer :=
  { lines := if ls.isEmpty then #[""] else ls }

/-- The lines of `s`, split on `\n`, as `s.splitOn "\n"` gives them. The function makes them in one
pass over the bytes, directly into an array. Thus, the text of a large file does not first become a
list of lines. -/
def splitLines (s : String) : Array String := Id.run do
  let n := s.utf8ByteSize
  let mut out : Array String := #[]
  let mut start := 0
  for h : i in [0:n] do
    if s.getUTF8Byte ⟨i⟩ (by simp [String.Pos.Raw.lt_iff]; exact h.2.1) == 10 then
      out := out.push (String.Pos.Raw.extract s ⟨start⟩ ⟨i⟩)
      start := i + 1
  return out.push (String.Pos.Raw.extract s ⟨start⟩ ⟨n⟩)

/-- The number of `\n` bytes in `s` (one less than `(s.splitOn "\n").length`). The function counts
them without a split of `s`. -/
def newlines (s : String) : Nat := Id.run do
  let mut n := 0
  for h : i in [0:s.utf8ByteSize] do
    if s.getUTF8Byte ⟨i⟩ (by simp [String.Pos.Raw.lt_iff]; exact h.2.1) == 10 then n := n + 1
  return n

/-- Splits text on `\n`. `"a\nb"` gives two lines, and `"a\n"` gives `["a", ""]`. -/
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

/-- Sets the line of the cursor, and keeps the goal column. -/
private def setLineKeepGoal (b : Buffer) (line : Nat) : Buffer :=
  let line := min line (b.lineCount - 1)
  { b with cursor := ⟨line, min b.goalCol (lineLen (b.getLine line))⟩ }

/-- The cursor clamped into the buffer. -/
def cur (b : Buffer) : Pos := b.clamp b.cursor

/-! ## Movement -/

/-- The cursor one column to the left. At column 0, it moves to the end of the previous line. Resets
the goal column. -/
def moveLeft (b : Buffer) : Buffer :=
  let p := b.cur
  if p.col > 0 then b.setCursor ⟨p.line, p.col - 1⟩
  else if p.line > 0 then b.setCursor ⟨p.line - 1, lineLen (b.getLine (p.line - 1))⟩
  else b.setCursor p

/-- The cursor one column to the right. At the end of a line, it moves to the start of the next
line. Resets the goal column. -/
def moveRight (b : Buffer) : Buffer :=
  let p := b.cur
  if p.col < lineLen (b.getLine p.line) then b.setCursor ⟨p.line, p.col + 1⟩
  else if p.line + 1 < b.lineCount then b.setCursor ⟨p.line + 1, 0⟩
  else b.setCursor p

/-- The cursor `n` lines up (it stops at the first line). The goal column does not change. -/
def moveUp (b : Buffer) (n : Nat := 1) : Buffer :=
  b.setLineKeepGoal (b.cur.line - n)

/-- The cursor `n` lines down (it stops at the last line). The goal column does not change. -/
def moveDown (b : Buffer) (n : Nat := 1) : Buffer :=
  b.setLineKeepGoal (b.cur.line + n)

/-- The cursor to column 0 of its line. -/
def moveHome (b : Buffer) : Buffer := b.setCursor ⟨b.cur.line, 0⟩

/-- The cursor to the end of its line. -/
def moveEnd (b : Buffer) : Buffer :=
  b.setCursor ⟨b.cur.line, lineLen (b.getLine b.cur.line)⟩

/-- The cursor `page` lines up (at least one line). The goal column does not change. -/
def pageUp (b : Buffer) (page : Nat) : Buffer := b.moveUp (max page 1)

/-- The cursor `page` lines down (at least one line). The goal column does not change. -/
def pageDown (b : Buffer) (page : Nat) : Buffer := b.moveDown (max page 1)

/-- The cursor to the start of the document. -/
def moveDocStart (b : Buffer) : Buffer := b.setCursor ⟨0, 0⟩

/-- The cursor to the end of the document. -/
def moveDocEnd (b : Buffer) : Buffer :=
  let l := b.lineCount - 1
  b.setCursor ⟨l, lineLen (b.getLine l)⟩

/-! ## Edits -/

/-! The edits cut a line with `Text.splitAtCol`. Backspace and Delete use `Text.takeCol` and
`Text.dropCol`. These keep the parts on the two sides of the deleted character, and copy each part
one time.

* On an ASCII line, the cut is found in constant time.
* On other lines, a walk finds the cut. The walk starts from the cut of the last edit on that line
  (`hint`), or from the nearer end.

The parts are copied at memory speed. An edit in a line records its new cut at the caret
(`Text.ColHint.at`). Thus, when you type in the middle of a very long line, the walk is only as long
as the movement of the caret. -/

/-- Insert a string that contains no newline at the cursor. -/
def insertInline (b : Buffer) (t : String) : Buffer :=
  let p := b.cur
  let (l, r) := Text.splitAtCol (b.getLine p.line) p.col b.hint
  let h := Text.ColHint.at (l ++ t) r
  let b := { b with lines := b.lines.set! p.line h.line, hint := Squash.mk h }
  b.setCursor ⟨p.line, p.col + lineLen t⟩

/-- Inserts the character `c` at the cursor. `c` must not be a newline (use `insertNewline`). -/
def insertChar (b : Buffer) (c : Char) : Buffer :=
  b.insertInline (String.singleton c)

/-- Splits the line at the cursor. The cursor goes to column 0 of the new line.

The Enter key of the editor does not call this function. It runs `Ideil.Edit.Indent.insertNewline`,
which also indents the new line and drops the spaces after the cursor. That function is equal to
this split when there is nothing to indent or drop. The tests and the proofs use this function as
that reference split. -/
def insertNewline (b : Buffer) : Buffer :=
  let p := b.cur
  let (l, r) := Text.splitAtCol (b.getLine p.line) p.col
  let before := b.lines.extract 0 p.line
  let after := b.lines.extract (p.line + 1) b.lines.size
  let b := { b with lines := before ++ #[l, r] ++ after }
  b.setCursor ⟨p.line + 1, 0⟩

/-- Inserts any text (it can contain `\n`). The function builds the line array again one time, not
one time for each inserted newline. If not, a paste of 40 000 lines costs quadratic time. -/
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

/-- Deletes the character before the cursor. At column 0, it joins the line to the previous line. -/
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

/-- Deletes the character under the cursor. At the end of a line, it joins the line to the next
line. -/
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

/-- `(min a b, max a b)` after the positions are clamped. -/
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

/-- Deletes the range between `a` and `b` (in either order). The cursor goes to the start of the
range. -/
def deleteRange (b : Buffer) (a c : Pos) : Buffer :=
  let (a, c) := b.ordered a c
  if a == c then b.setCursor a else
  let l := (Text.splitAtCol (b.getLine a.line) a.col b.hint).1
  let r := (Text.splitAtCol (b.getLine c.line) c.col b.hint).2
  let before := b.lines.extract 0 a.line
  let after := b.lines.extract (c.line + 1) b.lines.size
  let h := Text.ColHint.at l r
  ({ b with lines := before ++ #[h.line] ++ after, hint := Squash.mk h }).setCursor a

/-- True if `c` is an identifier character for word motions: an ASCII letter or digit, `_`, `'`,
`!`, `?`, or a character above ASCII that is not white space and not one of
`→←↔∀∃λ·×∘≤≥≠⟨⟩⊢∧∨¬`. -/
def isWordChar (c : Char) : Bool :=
  c.isAlphanum || c == '_' || c == '\'' || c == '!' || c == '?' ||
    (c.toNat ≥ 0x80 && !c.isWhitespace && !"→←↔∀∃λ·×∘≤≥≠⟨⟩⊢∧∨¬".contains c)

/-- Class of a character: 0 blank, 1 word, 2 other symbol. -/
private def charClass (c : Char) : Nat :=
  if c.isWhitespace then 0 else if isWordChar c then 1 else 2

/-- Ctrl-Left: moves to the start of the previous word (or run of symbols), across the starts of
lines. -/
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

/-- Ctrl-Right: moves to the end of the next word (or run of symbols), across the ends of lines. -/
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

/-- The number of codepoints on each side of a column that the search for a word around the column
reads. It is half of the window of `getWordAtText` in VS Code (`maxLen`, 1000). Thus, on a very long
line, the search for the word under the caret or the pointer reads at most this much of the line. -/
def wordWindow : Nat := 500

/-- The word around column `p.col` (a run of identifier characters, or a run of symbols), as
`(start, stop)` columns. The word has at most `wordWindow` codepoints on each side of the column. A
longer run is cut there, as VS Code cuts its word search.

The function reads only that window. It walks the line to the window without a copy, or does not
walk at all on an ASCII line (`Text.window`). Thus, a word on a very long line costs the same as a
word on a short line. -/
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
