/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Lang.ScanUtil

/-!
# Python line scanner

The scanner gives these kinds:

* keywords: `keyword`;
* the names after `def` and `class`: `function`;
* strings (prefixes `r b f u`, with triple-quoted strings carried across lines): `string`;
* `#`: `comment`;
* decorators `@x.y`: `attribute`;
* numbers: `number`.
-/

namespace Ideil.Lang.PythonLex

open Ideil.Lang.Lex (Span Kind)
open Ideil.Lang.ScanUtil

/-- The scanner state carried between lines: inside a triple-quoted string or not. -/
inductive State where
  /-- Not inside a triple-quoted string. -/
  | normal
  /-- Inside a triple-quoted string opened with `quote`. -/
  | triple (quote : Char)
deriving BEq, DecidableEq, Repr, Inhabited

/-- The Python keywords (and soft keywords `match`, `case`) highlighted as `keyword`. -/
def keywords : Array String := #["False", "None", "True", "and", "as", "assert", "async", "await",
  "break", "class", "continue", "def", "del", "elif", "else", "except", "finally", "for", "from",
  "global", "if", "import", "in", "is", "lambda", "nonlocal", "not", "or", "pass", "raise",
  "return", "try", "while", "with", "yield", "match", "case"]

private def tripleOf (q : Char) : String := String.ofList [q, q, q]

/-- A string prefix (`r`, `b`, `f`, `u`, `rb`, …) at `i` followed by a quote: the quote column. -/
private def prefixedQuote? (cs : Array Char) (i : Nat) : Option Nat := Id.run do
  let mut j := i
  while j < i + 2 && "rRbBfFuU".contains (at? cs j) do j := j + 1
  if j > i && (at? cs j == '"' || at? cs j == '\'') then return some j
  return none

/-- Scans one line that starts in state `st`. The result is the highlight spans (codepoint columns,
half-open, sorted, with no overlaps) and the state that the next line starts in. The function does
not scan a line of `Ideil.Core.Text.tokenLimit` codepoints or more (as
`editor.maxTokenizationLineLength` in VS Code). Such a line gets no spans, and the state does not
change. -/
def scanLine (st : State) (line : String) : Array Span × State := Id.run do
  if Ideil.Core.Text.tooLongToLex line then return (#[], st)
  let cs := chars line
  let n := cs.size
  let mut out : Array Span := #[]
  let mut i := 0
  if let .triple q := st then
    match closeEnd? cs 0 (tripleOf q) true with
    | some e => out := out.push ⟨0, e, .string⟩; i := e
    | none => return (push #[] 0 n .string, st)
  let first := skipWs cs i
  if i == 0 && at? cs first == '@' then
    let e := idEnd cs (first+1) (fun d => d == '.')
    out := out.push ⟨first, e, .attribute⟩; i := e
  let mut defNext := false
  while i < n do
    let c := cs[i]!
    if isWs c then i := i + 1; continue
    if c == '#' then out := out.push ⟨i, n, .comment⟩; break
    let q? := if c == '"' || c == '\'' then some i else prefixedQuote? cs i
    if let some qi := q? then
      let q := cs[qi]!
      if matchAt cs qi (tripleOf q) then
        match closeEnd? cs (qi+3) (tripleOf q) true with
        | some e => out := out.push ⟨i, e, .string⟩; i := e
        | none => out := out.push ⟨i, n, .string⟩; return (out, .triple q)
        continue
      let (e, _) := quotedEnd cs qi q
      out := out.push ⟨i, e, .string⟩; i := e; continue
    if isIdStart c then
      let e := idEnd cs i
      let w := strOf cs i e
      if defNext then out := out.push ⟨i, e, .function⟩; defNext := false
      else if keywords.contains w then
        out := out.push ⟨i, e, .keyword⟩
        if w == "def" || w == "class" then defNext := true
      i := e; continue
    if c.isDigit || (c == '.' && (at? cs (i+1)).isDigit) then
      let e := numEnd cs i
      out := out.push ⟨i, e, .number⟩; i := e; continue
    i := i + 1
  return (out, .normal)

end Ideil.Lang.PythonLex
