/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Lang.ScanUtil

/-!
# JSON line scanner

The scanner gives these kinds:

* object keys: `property`
* other strings: `string`
* numbers: `number`
* `true false null`: `keyword`
* `{ } [ ]`: `symbol`.

The scanner has no state, because a JSON string cannot continue on the next line.
-/

namespace Ideil.Lang.JsonLex

open Ideil.Lang.Lex (Span Kind)
open Ideil.Lang.ScanUtil

/-- JSON has no multi-line tokens, so the state never changes. -/
inductive State where
  /-- The only state. -/
  | normal
deriving BEq, DecidableEq, Repr, Inhabited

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
  while i < n do
    let c := cs[i]!
    if c == '"' then
      let (e, _) := quotedEnd cs i '"'
      let isKey := at? cs (skipWs cs e) == ':'
      out := out.push ⟨i, e, if isKey then .property else .string⟩; i := e; continue
    if c == '{' || c == '}' || c == '[' || c == ']' then
      out := out.push ⟨i, i+1, .symbol⟩; i := i + 1; continue
    if c.isDigit || (c == '-' && (at? cs (i+1)).isDigit) then
      let e := numEnd cs i
      out := out.push ⟨i, e, .number⟩; i := e; continue
    if c.isAlpha then
      let e := idEnd cs i
      let w := strOf cs i e
      if w == "true" || w == "false" || w == "null" then out := out.push ⟨i, e, .keyword⟩
      i := e; continue
    i := i + 1
  return (out, st)

end Ideil.Lang.JsonLex
