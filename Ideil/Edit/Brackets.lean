/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer
import Ideil.Lang.Lex

/-!
# Bracket pairs

When the cursor is on a bracket of `()[]{}⟨⟩⦃⦄«»`, or directly after one, this module finds its
partner. The scan does not count brackets in comments, strings and char literals (at both ends). It
uses the lexer for this:

* For lines above the cursor, the lexer starts from the cached start state of each line. This state
  is `startOf`, the valid prefix of the highlight cache.
* For lines below the cursor, the lexer carries the state forward from the line of the cursor.

The scan reads at most `maxLines` lines in each direction. It counts only brackets of the same pair
(as VS Code does).

A line that is too long to tokenize (`Ideil.Core.Text.tooLongToLex`) has no comments or strings for
the scan. Every bracket on such a line counts, as in VS Code for a line that it does not tokenize.
On such a line, the scan reads at most `Ideil.Core.Text.tokenLimit` codepoints from where it enters
the line. The scan does not find a partner farther along the line, and it stops there. Thus, a key
costs no more on a line of millions of characters than on a line of twenty thousand.
-/

namespace Ideil.Edit.Brackets

open Ideil.Core Ideil.Lang

/-- The bracket pairs `(open, close)` that `matchAt` knows. -/
def pairs : Array (Char × Char) :=
  #[('(', ')'), ('[', ']'), ('{', '}'), ('⟨', '⟩'), ('⦃', '⦄'), ('«', '»')]

/-- The maximum number of lines that the scan reads in each direction. -/
def maxLines : Nat := 2000

/-- `(open, close, isOpen)` when `c` is a bracket. -/
def classify (c : Char) : Option (Char × Char × Bool) :=
  pairs.findSome? fun (o, cl) =>
    if c == o then some (o, cl, true) else if c == cl then some (o, cl, false) else none

/-- True if the brackets of a token of this lexer kind do not count: comments, doc comments,
strings and characters. -/
def inert : Lex.Kind → Bool
  | .comment | .docComment | .string | .char => true
  | _ => false

/-- True if column `col` of a line with spans `sp` is code (not a comment, a string or a char). -/
@[inline] def isCode (sp : Array Lex.Span) (col : Nat) : Bool := !inert (Lex.kindAt sp col)

/-- The codepoints `[a, b)` of `text` that the scan reads from column `a`, and a flag. If the line
is short enough to tokenize, the scan reads all of the codepoints. If not, it reads at most
`Ideil.Core.Text.tokenLimit` of them. The flag is true if the line continues after these codepoints
(the scan then stops). -/
def readFrom (text : String) (a b : Nat) : Array Char × Bool :=
  if !Text.tooLongToLex text then (((text.toList.toArray).extract a b), false) else
  let n := min (b - min b a) Text.tokenLimit
  ((Text.window text a n).toList.toArray, a + n < b)

/-- Scans forward from the position directly after `p` for the partner of the opening bracket `o`.
-/
private def scanForward (lines : Array String) (st0 : Lex.State) (o cl : Char) (p : Pos) :
    Option Pos := Id.run do
  let mut depth := 1
  let mut st := st0
  let last := min lines.size (p.line + maxLines + 1)
  for ln in [p.line:last] do
    let text := lines[ln]!
    let (sp, st') := Lex.scanLine st text
    st := st'
    let from_ := if ln == p.line then p.col + 1 else 0
    let (cs, more) := readFrom text from_ text.length
    for k in [0:cs.size] do
      let c := cs[k]!
      let j := from_ + k
      if (c == o || c == cl) && isCode sp j then
        if c == o then depth := depth + 1
        else
          depth := depth - 1
          if depth == 0 then return some ⟨ln, j⟩
    if more then return none
  return none

/-- Scans backward from the position directly before `p` for the partner of the closing bracket
`cl`. -/
private def scanBackward (lines : Array String) (startOf : Nat → Lex.State) (o cl : Char)
    (p : Pos) : Option Pos := Id.run do
  let mut depth := 1
  let stop := p.line - min p.line maxLines
  let mut ln := p.line
  repeat
    let text := lines[ln]!
    let sp := (Lex.scanLine (startOf ln) text).1
    let upTo := if ln == p.line then min p.col text.length else text.length
    -- the codepoints before `upTo` that the scan reads, `a` the column of the first
    let a := if Text.tooLongToLex text then upTo - min upTo Text.tokenLimit else 0
    let cs := (readFrom text a upTo).1
    let mut j := cs.size
    while j > 0 do
      j := j - 1
      let c := cs[j]!
      if (c == o || c == cl) && isCode sp (a + j) then
        if c == cl then depth := depth + 1
        else
          depth := depth - 1
          if depth == 0 then return some ⟨ln, a + j⟩
    if a > 0 then return none
    if ln == stop then break
    ln := ln - 1
  return none

/-- The bracket pair at `p`. The bracket directly before the cursor comes first, then the bracket
under the cursor. The result has the two positions in document order. `startOf l` is the lexer state
at the start of line `l`, and it must be exact for each line up to `p.line`. The function reads the
two codepoints around the cursor through `hint` (`Ideil.Core.Text.window`). The answer is the same
for each hint. -/
def matchAt (lines : Array String) (startOf : Nat → Lex.State) (p : Pos)
    (hint : Text.Hint := .none) : Option (Pos × Pos) := Id.run do
  if p.line ≥ lines.size then return none
  let text := lines[p.line]!
  let (sp, _) := Lex.scanLine (startOf p.line) text
  -- the two codepoints around the cursor only
  let a := p.col - min p.col 1
  let cs := (Text.window text a (p.col + 1 - a) hint).toList.toArray
  let cands := (if p.col > 0 then #[p.col - 1] else #[]) ++ #[p.col]
  for c in cands do
    if h : c - a < cs.size then
      if let some (o, cl, isOpen) := classify cs[c - a] then
        if isCode sp c then
          let here : Pos := ⟨p.line, c⟩
          if isOpen then
            if let some q := scanForward lines (startOf p.line) o cl here then return some (here, q)
          else
            if let some q := scanBackward lines startOf o cl here then return some (q, here)
  return none

end Ideil.Edit.Brackets
