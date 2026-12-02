/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer
import Ideil.Core.Text

/-!
# Auto-indent

The indent of a line is its number of leading spaces. Lean source uses spaces, and this module does
not count a tab character as indentation.

* Enter keeps the indent of the line, and adds two spaces after a block opener.
* Backspace in the leading whitespace removes back to the previous 2-column stop.
* Tab in the leading whitespace indents to the next 2-column stop.
-/

namespace Ideil.Edit.Indent
open Ideil.Core

/-- The indent unit (in columns). -/
def unit : Nat := 2

open Ideil.Core.Text (spaces leadingSpaces)

/-- The tokens after which the next line gets one more unit of indent. -/
def openers : List String := ["by", ":=", "where", "do", "=>", "then", "else", "(", "[", "{", "⟨"]

/-- True if `c` can continue an identifier (so `standby` does not end with `by`). -/
def identChar (c : Char) : Bool := Buffer.isWordChar c || c == '.'

/-- True if one of these conditions is true:

* The text `l` ends with an opener after its trailing whitespace is removed.
* `l` is exactly `·` after its leading whitespace is removed too.

The openers are `by`, `:=`, `where`, `do`, `=>`, `then`, `else`, `(`, `[`, `{` and `⟨`. A word
opener must not be the end of a longer identifier.

The function reads `l` in place, without a copy and without a list of its characters. It reads from
the end of `l` back over the trailing whitespace and at most an opener and one more character. It
reads from the start of `l` over the leading whitespace. The comparison with `·` copies at most the
two bytes of `·`. `IdeilProofs.Edit.Indent.sliceOpensBlock_eq` states this function on the list of
the characters of `l`. -/
def sliceOpensBlock (l : String.Slice) : Bool :=
  let t := l.dropEndWhile Char.isWhitespace
  let u := t.dropWhile Char.isWhitespace
  if u.utf8ByteSize == "·".utf8ByteSize && u.copy == "·" then true else
  openers.any fun o =>
    let isWord := match o.toList.head? with | some c => c.isAlpha | none => false
    t.endsWith o && (!isWord || !(t.dropEnd o.length).endsWith identChar)

/-- True if `sliceOpensBlock` holds for the whole of `l`. -/
def opensBlock (l : String) : Bool := sliceOpensBlock l.toSlice

/-- The indent of a new line that is split from `line` after its part `left`. It is the indent of
the line, plus one unit when `left` opens a block. -/
def indentAfter (line : String) (left : String.Slice) : Nat :=
  leadingSpaces line + (if sliceOpensBlock left then unit else 0)

/-- The indent of the line that Enter makes at `p`. It is the indent of the line, plus one unit when
the text before `p` opens a block. The function finds the text before `p` in the same way as the
edits of the buffer (`Text.posOfCol` through the hint of the buffer). -/
def newlineIndent (b : Buffer) (p : Pos) : Nat :=
  let line := b.getLine p.line
  indentAfter line (line.sliceTo (Text.posOfCol line p.col b.hint))

/-- Enter: splits the line at the cursor, indents the new line (`newlineIndent`) and indents the
right part again (its leading spaces are replaced). When the cursor is in the leading whitespace,
the left part becomes empty and the right part keeps the indent of the line.

The function finds the cursor in the line in the same way as the buffer edits do (`Text.posOfCol`
through the buffer hint). It reads and copies the two parts from the bytes of the line. Thus, an
Enter on a very long line makes no list of its characters. Without an indent, the copied right part
is the new line itself. It is not joined to an empty line, because a join copies it again.
`IdeilProofs.Edit.Indent.insertNewline_def` states this function on the characters of the line. -/
def insertNewline (b : Buffer) : Buffer :=
  let p := b.cur
  let line := b.getLine p.line
  let q := Text.posOfCol line p.col b.hint
  let left := line.sliceTo q
  let blankLeft := left.all (· == ' ')
  let n := if blankLeft then leadingSpaces line else indentAfter line left
  let l := if blankLeft then "" else left.copy
  let rest := ((line.sliceFrom q).dropWhile (· == ' ')).copy
  let r := if n = 0 then rest else spaces n ++ rest
  -- one copy of the line array at most (none when it is not shared), not three
  ({ b with lines := (b.lines.insertIdxIfInBounds (p.line + 1) r).set! p.line l }).setCursor
    ⟨p.line + 1, n⟩

/-- Backspace: in the leading whitespace (only spaces to the left of the cursor, not at column 0),
deletes back to the previous 2-column stop. In other positions, it is a plain backspace.

The function finds the part before the cursor in the same way as the buffer edits do
(`Text.posOfCol` through the buffer hint). It reads this part without a copy, and only up to its
first character that is not a space. Thus, a Backspace on a very long line makes no list of its
characters. -/
def backspace (b : Buffer) : Buffer :=
  let p := b.cur
  let line := b.getLine p.line
  if p.col > 0 && (line.sliceTo (Text.posOfCol line p.col b.hint)).all (· == ' ') then
    let stop := (p.col - 1) / unit * unit
    b.deleteRange ⟨p.line, stop⟩ p
  else b.backspace

/-- Tab: in the leading whitespace, indents to the next 2-column stop. In other positions, it
inserts two spaces. -/
def tab (b : Buffer) : Buffer :=
  let p := b.cur
  if ((b.getLine p.line).toList.take p.col).all (· == ' ') then
    b.insertInline (spaces (unit - p.col % unit))
  else b.insertInline (spaces unit)

end Ideil.Edit.Indent
