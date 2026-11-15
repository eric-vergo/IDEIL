/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer
import Ideil.Lang.Lex

/-!
# Matching bracket pair

`docs/plan2/editor.md` section 1, layer 8. With the cursor on or just after a bracket of
`()[]{}⟨⟩⦃⦄«»`, find its partner. Brackets inside comments, strings and char literals are
skipped (on both ends), using the lexer: lines above the cursor are lexed from their cached
start state (`startOf`, the highlight cache's valid prefix), lines below carry the state forward
from the cursor line. The scan is bounded to `maxLines` lines either way. Only brackets of the
same pair are counted (as VS Code does).

A line too long to tokenise (`Ideil.Core.Text.tooLongToLex`) has no comments or strings for the
scan (every bracket on it counts, as VS Code's brackets on a line it does not tokenise), and the
scan reads at most `Ideil.Core.Text.tokenLimit` of its codepoints from where it enters the line:
a partner farther along such a line is not found, and the scan ends there. So a key costs no more
on a line of millions of characters than on one of twenty thousand.
-/

namespace Ideil.Edit.Brackets

open Ideil.Core Ideil.Lang

/-- The bracket pairs `(open, close)` that `matchAt` recognises. -/
def pairs : Array (Char × Char) :=
  #[('(', ')'), ('[', ']'), ('{', '}'), ('⟨', '⟩'), ('⦃', '⦄'), ('«', '»')]

/-- Lines scanned at most in either direction. -/
def maxLines : Nat := 2000

/-- `(open, close, isOpen)` when `c` is a bracket. -/
def classify (c : Char) : Option (Char × Char × Bool) :=
  pairs.findSome? fun (o, cl) =>
    if c == o then some (o, cl, true) else if c == cl then some (o, cl, false) else none

/-- Lexer kinds whose brackets do not count. -/
def inert : Lex.Kind → Bool
  | .comment | .docComment | .string | .char => true
  | _ => false

/-- Whether column `col` of a line with spans `sp` is code (not comment / string / char). -/
@[inline] def isCode (sp : Array Lex.Span) (col : Nat) : Bool := !inert (Lex.kindAt sp col)

/-- The codepoints `[a, b)` of `text` the scan reads, from column `a`: all of them on a line short
enough to tokenise, else at most `Ideil.Core.Text.tokenLimit`; and whether the line goes on past
them (the scan then stops). -/
def readFrom (text : String) (a b : Nat) : Array Char × Bool :=
  if !Text.tooLongToLex text then (((text.toList.toArray).extract a b), false) else
  let n := min (b - min b a) Text.tokenLimit
  ((Text.window text a n).toList.toArray, a + n < b)

/-- Scan forward from just after `p` for the partner of the opening bracket `o`. -/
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

/-- Scan backward from just before `p` for the partner of the closing bracket `cl`. -/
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

/-- The bracket pair at `p`: the bracket just before the cursor first, then the one under it.
Returns the two positions in document order. `startOf l` is the lexer state at the start of
line `l` (it must be exact for every line up to `p.line`). The two codepoints around the cursor are
read through `hint` (`Ideil.Core.Text.window`; the same answer whatever the hint). -/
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
