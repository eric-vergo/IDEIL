/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Lang.ScanUtil

/-!
# JSON line scanner (round 4 C1)

Object keys → `property`; other strings → `string`; numbers → `number`; `true false null` →
`keyword`; `{ } [ ]` → `symbol`. Stateless (JSON strings cannot span lines).
-/

namespace Ideil.Lang.JsonLex

open Ideil.Lang.Lex (Span Kind)
open Ideil.Lang.ScanUtil

inductive State where
  | normal
deriving BEq, DecidableEq, Repr, Inhabited

def scanLine (st : State) (line : String) : Array Span × State := Id.run do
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
