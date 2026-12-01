/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Lang.ScanUtil

/-!
# TOML line scanner

The scanner gives these kinds:

* `[table]` and `[[array]]` headers: `keyword`;
* keys before `=`: `property`;
* strings (basic, literal, and multi-line strings carried across lines): `string`;
* numbers and dates: `number`;
* `true false`: `keyword`;
* `#`: `comment`.
-/

namespace Ideil.Lang.TomlLex

open Ideil.Lang.Lex (Span Kind)
open Ideil.Lang.ScanUtil

/-- The scanner state carried between lines: inside a multi-line string or not. -/
inductive State where
  /-- Not inside a multi-line string. -/
  | normal
  /-- Inside a `"""` (`basic`) or `'''` string. -/
  | mlString (basic : Bool)
deriving BEq, DecidableEq, Repr, Inhabited

/-- A key (bare, dotted or quoted) that starts at `i` and is followed by `=`. The result is its end
(before blanks). -/
private def keyEnd? (cs : Array Char) (i : Nat) : Option Nat := Id.run do
  let n := cs.size
  let mut j := i
  let mut last := i
  while j < n do
    let c := cs[j]!
    if c == '"' || c == '\'' then
      let (e, ok) := quotedEnd cs j c (c == '"')
      if !ok then return none
      j := e; last := e
    else if isAsciiIdRest c || c == '-' || c == '.' then j := j + 1; last := j
    else if isWs c then j := j + 1
    else if c == '=' then return if last > i then some last else none
    else return none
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
  let mut st := st
  if let .mlString basic := st then
    let close := if basic then "\"\"\"" else "'''"
    match closeEnd? cs 0 close basic with
    | some e =>
      -- `""""` closes with an extra quote inside the string
      let e := if at? cs e == (if basic then '"' else '\'') then e + 1 else e
      out := push out 0 e .string; i := e; st := .normal
    | none => return (push #[] 0 n .string, st)
  else
    i := skipWs cs 0
    if at? cs i == '[' then
      let dbl := at? cs (i+1) == '['
      let close := if dbl then "]]" else "]"
      let e := match closeEnd? cs i close false with | some e => e | none => n
      out := out.push ⟨i, e, .keyword⟩; i := e
    else if let some e := keyEnd? cs i then
      out := out.push ⟨i, e, .property⟩; i := e
  while i < n do
    let c := cs[i]!
    if isWs c then i := i + 1; continue
    if c == '#' then out := out.push ⟨i, n, .comment⟩; i := n; continue
    if c == '"' || c == '\'' then
      let basic := c == '"'
      if matchAt cs i (if basic then "\"\"\"" else "'''") then
        match closeEnd? cs (i+3) (if basic then "\"\"\"" else "'''") basic with
        | some e => out := out.push ⟨i, e, .string⟩; i := e
        | none => out := out.push ⟨i, n, .string⟩; return (out, .mlString basic)
        continue
      let (e, _) := quotedEnd cs i c basic
      out := out.push ⟨i, e, .string⟩; i := e; continue
    if numStart cs i then
      let e := numEnd cs i
      out := out.push ⟨i, e, .number⟩; i := e; continue
    if isIdStart c then
      let e := idEnd cs i (fun d => d == '-')
      let w := strOf cs i e
      if w == "true" || w == "false" then out := out.push ⟨i, e, .keyword⟩
      else if w == "inf" || w == "nan" then out := out.push ⟨i, e, .number⟩
      else if keyEnd? cs i |>.isSome then
        -- a key inside an inline table `{ a = 1 }`
        let k := (keyEnd? cs i).getD e
        out := out.push ⟨i, k, .property⟩; i := k; continue
      i := e; continue
    i := i + 1
  return (out, .normal)

end Ideil.Lang.TomlLex
