/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Lang.ScanUtil

/-!
# YAML line scanner

The scanner gives these kinds:

* `key:`: `property`;
* sequence markers `- ` and document markers: `symbol`;
* quoted strings: `string`;
* `|` and `>` block scalars: `string`. The state continues for the lines that are indented deeper
  than the key (or are blank);
* `#`: `comment`;
* anchors and aliases `&x *x`: `variable`;
* `true false null ~`: `keyword`;
* numbers: `number`.
-/

namespace Ideil.Lang.YamlLex

open Ideil.Lang.Lex (Span Kind)
open Ideil.Lang.ScanUtil

/-- The scanner state carried between lines: inside a block scalar or not. -/
inductive State where
  /-- Not inside a block scalar. -/
  | normal
  /-- Inside a block scalar whose key sits at column `indent`. -/
  | blockScalar (indent : Nat)
deriving BEq, DecidableEq, Repr, Inhabited

/-- A plain or quoted key at `i` followed by `:` and a blank (or the end): the key's end. -/
private def keyEnd? (cs : Array Char) (i : Nat) : Option Nat := Id.run do
  let n := cs.size
  let c := at? cs i
  if c == '"' || c == '\'' then
    let (e, ok) := quotedEnd cs i c (c == '"')
    if ok && at? cs e == ':' && (e + 1 == n || isWs (at? cs (e+1))) then return some e
    return none
  if c == '-' || c == '#' || c == '[' || c == '{' || c == '&' || c == '*' || c == '!' ||
     c == '|' || c == '>' || isWs c || i ≥ n then return none
  let mut j := i
  while j < n do
    if cs[j]! == ':' && (j + 1 == n || isWs cs[j+1]!) then return some j
    if cs[j]! == '#' && j > 0 && isWs cs[j-1]! then return none
    j := j + 1
  return none

/-- A block scalar indicator (`|`, `>`, with `+ -` / digit modifiers) at `i`, followed only by
blanks or a comment. -/
private def blockIndicator (cs : Array Char) (i : Nat) : Option Nat := Id.run do
  let c := at? cs i
  if c != '|' && c != '>' then return none
  let mut j := i + 1
  while j < cs.size && (cs[j]! == '+' || cs[j]! == '-' || cs[j]!.isDigit) do j := j + 1
  let k := skipWs cs j
  if k == cs.size || at? cs k == '#' then return some j else return none

private def scanValue (cs : Array Char) (i0 : Nat) (out : Array Span) (keyCol : Nat) :
    Array Span × State := Id.run do
  let n := cs.size
  let mut out := out
  let mut i := i0
  while i < n do
    let c := cs[i]!
    if isWs c then i := i + 1; continue
    if c == '#' && (i == 0 || isWs cs[i-1]!) then return (out.push ⟨i, n, .comment⟩, .normal)
    if let some e := blockIndicator cs i then
      out := out.push ⟨i, e, .string⟩
      let k := skipWs cs e
      if k < n then out := out.push ⟨k, n, .comment⟩
      return (out, .blockScalar keyCol)
    if c == '"' || c == '\'' then
      let (e, _) := quotedEnd cs i c (c == '"')
      out := out.push ⟨i, e, .string⟩; i := e; continue
    if (c == '&' || c == '*') && isAsciiIdRest (at? cs (i+1)) then
      let e := idEnd cs (i+1) (fun d => d == '-' || d == '.')
      out := out.push ⟨i, e, .variable⟩; i := e; continue
    if c == '!' then
      let mut e := i + 1
      while e < n && !isWs cs[e]! do e := e + 1
      out := out.push ⟨i, e, .attribute⟩; i := e; continue
    if c == '{' || c == '}' || c == '[' || c == ']' || c == ',' then
      out := out.push ⟨i, i+1, .symbol⟩; i := i + 1; continue
    -- a plain scalar to the end of the line (or a comment / flow delimiter)
    let mut e := i
    while e < n && !(cs[e]! == '#' && e > 0 && isWs cs[e-1]!) &&
        !(cs[e]! == ',' || cs[e]! == ']' || cs[e]! == '}') do e := e + 1
    let mut t := e
    while t > i && isWs cs[t-1]! do t := t - 1
    let w := strOf cs i t
    if #["true", "false", "null", "~", "yes", "no", "True", "False", "Null"].contains w then
      out := out.push ⟨i, t, .keyword⟩
    else if numStart cs i && numEnd cs i ≥ t then out := out.push ⟨i, t, .number⟩
    i := e
  return (out, .normal)

/-- Scans one line that starts in state `st`. The result is the highlight spans (codepoint columns,
half-open, sorted, with no overlaps) and the state that the next line starts in. The function does
not scan a line of `Ideil.Core.Text.tokenLimit` codepoints or more (as
`editor.maxTokenizationLineLength` in VS Code). Such a line gets no spans, and the state does not
change. -/
def scanLine (st : State) (line : String) : Array Span × State := Id.run do
  if Ideil.Core.Text.tooLongToLex line then return (#[], st)
  let cs := chars line
  let n := cs.size
  let i := skipWs cs 0
  if let .blockScalar k := st then
    if i ≥ n then return (#[], st)
    if i > k then return (#[⟨i, n, .string⟩], st)
  if i ≥ n then return (#[], .normal)
  if cs[i]! == '#' then return (#[⟨i, n, .comment⟩], .normal)
  if i == 0 && (matchAt cs 0 "---" || matchAt cs 0 "...") && skipWs cs 3 == n then
    return (#[⟨0, 3, .symbol⟩], .normal)
  let mut out : Array Span := #[]
  let mut j := i
  while at? cs j == '-' && (j + 1 == n || isWs (at? cs (j+1))) do
    out := out.push ⟨j, j+1, .symbol⟩
    j := skipWs cs (j+1)
  let keyCol := if j < n then j else i
  if let some e := keyEnd? cs j then
    out := out.push ⟨j, e, .property⟩
    return scanValue cs (e + 1) out keyCol
  return scanValue cs j out keyCol

end Ideil.Lang.YamlLex
