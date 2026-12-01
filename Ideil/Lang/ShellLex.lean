/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Lang.ScanUtil

/-!
# Shell line scanner

The scanner gives these kinds:

* keywords: `keyword`;
* `$VAR`, `${…}`, `$1`, `$@`: `variable` (also in double quotes);
* strings: `string`;
* `#` comments: `comment`;
* `name()` and `function name`: `function`;
* numbers: `number`.

The scanner has no state.
-/

namespace Ideil.Lang.ShellLex

open Ideil.Lang.Lex (Span Kind)
open Ideil.Lang.ScanUtil

/-- The scanner is stateless: the state never changes. -/
inductive State where
  /-- The only state. -/
  | normal
deriving BEq, DecidableEq, Repr, Inhabited

/-- The shell keywords highlighted as `keyword`. -/
def keywords : Array String := #["if", "then", "else", "elif", "fi", "for", "in", "do", "done",
  "case", "esac", "while", "until", "function", "export", "local", "return", "readonly", "set",
  "unset", "shift", "exit", "break", "continue", "source", "declare", "select"]

/-- A variable reference at `i` (`$` there): its end, if any. -/
private def varEnd? (cs : Array Char) (i : Nat) : Option Nat :=
  let c := at? cs (i+1)
  if c == '{' then
    match findSeq cs (i+2) "}" with
    | some e => some (e + 1)
    | none => some cs.size
  else if isIdStart c then some (idEnd cs (i+1))
  else if c.isDigit || "@*#?$!-".contains c then some (i + 2)
  else none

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
  let mut afterFunction := false
  while i < n do
    let c := cs[i]!
    if isWs c then i := i + 1; continue
    if c == '#' && (i == 0 || isWs cs[i-1]! || cs[i-1]! == ';') then
      out := out.push ⟨i, n, .comment⟩; break
    if c == '$' then
      if let some e := varEnd? cs i then
        out := out.push ⟨i, e, .variable⟩; i := e; continue
    if c == '\'' then
      let (e, _) := quotedEnd cs i '\'' false
      out := out.push ⟨i, e, .string⟩; i := e; continue
    if c == '"' then
      -- a double-quoted string with variables cut out of it
      let mut j := i + 1
      let mut segStart := i

      while j < n do
        let d := cs[j]!
        if d == '\\' then j := j + 2; continue
        if d == '"' then j := j + 1; break
        if d == '$' then
          if let some e := varEnd? cs j then
            out := push out segStart j .string
            out := out.push ⟨j, e, .variable⟩
            j := e; segStart := e; continue
        j := j + 1
      let jEnd := min j n
      out := push out segStart jEnd .string
      i := jEnd; continue
    if isIdStart c then
      let e := idEnd cs i (fun d => d == '-')
      let w := strOf cs i e
      if afterFunction then
        out := out.push ⟨i, e, .function⟩; afterFunction := false
      else if matchAt cs (skipWs cs e) "()" then out := out.push ⟨i, e, .function⟩
      else if keywords.contains w then
        out := out.push ⟨i, e, .keyword⟩
        if w == "function" then afterFunction := true
      i := e; continue
    if c.isDigit then
      let e := idEnd cs i
      if e ≥ n || !isAsciiIdRest (at? cs e) then out := out.push ⟨i, e, .number⟩
      i := e; continue
    i := i + 1
  return (out, st)

end Ideil.Lang.ShellLex
