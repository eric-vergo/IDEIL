/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer
import Ideil.Core.Text

/-!
# Auto-indent

Indentation counts leading spaces (Lean source uses spaces;
a tab character is not indentation here). Enter keeps the line's indent and adds two after a
block opener; Backspace inside the leading whitespace removes back to the previous 2-column
stop; Tab in the leading whitespace indents to the next 2-column stop.
-/

namespace Ideil.Edit.Indent
open Ideil.Core

/-- Indent unit (columns). -/
def unit : Nat := 2

open Ideil.Core.Text (spaces leadingSpaces)

/-- Tokens after which the next line is indented one more unit. -/
def openers : List String := ["by", ":=", "where", "do", "=>", "then", "else", "(", "[", "{", "⟨"]

/-- A character that can continue an identifier (so `standby` does not end with `by`). -/
def identChar (c : Char) : Bool := Buffer.isWordChar c || c == '.'

/-- The text `l` with its trailing whitespace removed ends with an opener (`by`, `:=`, `where`,
`do`, `=>`, `then`, `else`, `(`, `[`, `{`, `⟨`), or is exactly `·` once its leading whitespace is
removed too. Word openers must not be the tail of a longer identifier. It reads `l` in place (no
copy and no list of its characters): from its end back over the trailing whitespace and at most an
opener and one character more, and from its start over the leading whitespace; the comparison with
`·` copies at most the two bytes of `·`. `IdeilProofs.Edit.Indent.sliceOpensBlock_eq` states it on
the list of `l`'s characters. -/
def sliceOpensBlock (l : String.Slice) : Bool :=
  let t := l.dropEndWhile Char.isWhitespace
  let u := t.dropWhile Char.isWhitespace
  if u.utf8ByteSize == "·".utf8ByteSize && u.copy == "·" then true else
  openers.any fun o =>
    let isWord := match o.toList.head? with | some c => c.isAlpha | none => false
    t.endsWith o && (!isWord || !(t.dropEnd o.length).endsWith identChar)

/-- `sliceOpensBlock` on the whole of `l`. -/
def opensBlock (l : String) : Bool := sliceOpensBlock l.toSlice

/-- The indent of a new line split from `line` after its part `left`: the line's indent, plus one
unit when `left` opens a block. -/
def indentAfter (line : String) (left : String.Slice) : Nat :=
  leadingSpaces line + (if sliceOpensBlock left then unit else 0)

/-- Indent of the line Enter creates at `p`: the line's indent, plus one unit when the text
before `p` opens a block. The text before `p` is found as the buffer's edits find it
(`Text.posOfCol` through the buffer's hint). -/
def newlineIndent (b : Buffer) (p : Pos) : Nat :=
  let line := b.getLine p.line
  indentAfter line (line.sliceTo (Text.posOfCol line p.col b.hint))

/-- Enter: split the line at the cursor, indent the new line (`newlineIndent`) and re-indent the
split-off right part (its leading spaces are replaced). With the cursor inside the leading
whitespace the left part becomes empty and the right part keeps the line's indent. The cursor's
place in the line is found as the buffer's edits find it (`Text.posOfCol` through the buffer's
hint) and the two parts are read and copied from the line's bytes, so an Enter on a very long line
builds no list of its characters; without an indent the copied right part is the new line itself,
not joined to an empty one (a join copies it again). `IdeilProofs.Edit.Indent.insertNewline_def`
states it on the line's characters. -/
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

/-- Backspace: inside the leading whitespace (only spaces left of the cursor, not at column 0)
delete back to the previous 2-column stop; otherwise a plain backspace. The part before the cursor
is found as the buffer's edits find it (`Text.posOfCol` through the buffer's hint) and read, without
a copy, only up to its first character that is not a space, so a Backspace on a very long line
builds no list of its characters. -/
def backspace (b : Buffer) : Buffer :=
  let p := b.cur
  let line := b.getLine p.line
  if p.col > 0 && (line.sliceTo (Text.posOfCol line p.col b.hint)).all (· == ' ') then
    let stop := (p.col - 1) / unit * unit
    b.deleteRange ⟨p.line, stop⟩ p
  else b.backspace

/-- Tab: in the leading whitespace indent to the next 2-column stop, else two spaces. -/
def tab (b : Buffer) : Buffer :=
  let p := b.cur
  if ((b.getLine p.line).toList.take p.col).all (· == ' ') then
    b.insertInline (spaces (unit - p.col % unit))
  else b.insertInline (spaces unit)

end Ideil.Edit.Indent
