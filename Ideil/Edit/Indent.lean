/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer
import Ideil.Core.Text

/-!
# Auto-indent

`docs/plan2/editor.md` section 3. Indentation counts leading spaces (Lean source uses spaces;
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
private def identChar (c : Char) : Bool := Buffer.isWordChar c || c == '.'

/-- Trailing whitespace removed. -/
private def trimRight (l : String) : List Char :=
  (l.toList.reverse.dropWhile (·.isWhitespace)).reverse

/-- The trimmed line ends with an opener (`by`, `:=`, `where`, `do`, `=>`, `then`, `else`,
`(`, `[`, `{`, `⟨`), or is exactly `·`. Word openers must not be the tail of a longer
identifier. -/
def opensBlock (l : String) : Bool :=
  let t := trimRight l
  if t.dropWhile (·.isWhitespace) == ['·'] then true else
  openers.any fun o =>
    let oc := o.toList
    let n := oc.length
    let isWord := match oc.head? with | some c => c.isAlpha | none => false
    t.length ≥ n && t.drop (t.length - n) == oc &&
      (!isWord || match (t.take (t.length - n)).getLast? with
        | some c => !identChar c
        | none => true)

/-- Indent of the line Enter creates at `p`: the line's indent, plus one unit when the text
before `p` opens a block. -/
def newlineIndent (b : Buffer) (p : Pos) : Nat :=
  let line := b.getLine p.line
  let left := String.ofList (line.toList.take p.col)
  leadingSpaces line + (if opensBlock left then unit else 0)

/-- Enter: split the line at the cursor, indent the new line (`newlineIndent`) and re-indent the
split-off right part (its leading spaces are replaced). With the cursor inside the leading
whitespace the left part becomes empty and the right part keeps the line's indent. -/
def insertNewline (b : Buffer) : Buffer :=
  let p := b.cur
  let line := b.getLine p.line
  let cs := line.toList
  let left := cs.take p.col
  let right := (cs.drop p.col).dropWhile (· == ' ')
  let blankLeft := left.all (· == ' ')
  let n := if blankLeft then leadingSpaces line else newlineIndent b p
  let l := if blankLeft then "" else String.ofList left
  let r := spaces n ++ String.ofList right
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
