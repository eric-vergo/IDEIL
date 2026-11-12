/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Lang.ScanUtil

/-!
# Markdown line scanner

ATX headings → `keyword` (whole line); `**bold**` → `attribute`; `*em*` / `_em_` → `variable`;
code spans → `string`; links `[t](u)`: `[t]` → `function`, `(u)` → `comment`; `> ` quotes →
`comment`; list markers and rules → `symbol`; fenced blocks: a ```` ```lean ```` block is lexed by
`Lex.scanLine` with the inner `Lex.State` carried, other fences → `string`; HTML tags →
`comment`. TeX `$…$` stays plain text.

`inlines` exposes the same inline tokenizer as values (the preview renderer uses it, so
highlighting and preview agree).
-/

namespace Ideil.Lang.MarkdownLex

open Ideil.Lang.Lex (Span Kind)
open Ideil.Lang.ScanUtil

/-- The scanner state carried between lines: in ordinary text, or inside a fenced code block. -/
inductive State where
  /-- Ordinary text, outside any fence. -/
  | text
  /-- Inside a fenced block opened by `len` × `marker`; `inner` is the Lean lexer state when the
  info string is `lean` / `lean4`. -/
  | fence (info : String) (marker : Char) (len : Nat) (inner : Option Lex.State)
deriving BEq, DecidableEq, Repr, Inhabited

/-- One inline Markdown element, with its decoded text. -/
inductive Inline where
  /-- Plain text, backslash escapes resolved. -/
  | text (s : String)
  /-- A code span: its body, without the backticks. -/
  | code (s : String)
  /-- Strong emphasis (`**s**` or `__s__`): the text inside. -/
  | bold (s : String)
  /-- Emphasis (`*s*` or `_s_`): the text inside. -/
  | em (s : String)
  /-- A link, `[text](url)` or an autolink `<url>`. -/
  | link (text url : String)
  /-- An image, `![alt](url)`. -/
  | image (alt url : String)
  /-- An HTML tag, verbatim. -/
  | html (s : String)
deriving BEq, DecidableEq, Repr, Inhabited

/-- One inline token: columns `[start, stop)`, `mid` splits a link into `[text]` / `(url)`. -/
structure Tok where
  /-- The 0-based codepoint column where the token starts. -/
  start : Nat
  /-- The column just after the token (exclusive). -/
  stop : Nat
  /-- For a link or image, the column where its `(url)` part starts (just after the `]`; the
  token's `stop` for an autolink); otherwise 0. -/
  mid : Nat := 0
  /-- The element. -/
  inl : Inline
deriving Inhabited

/-- CommonMark autolink text: `scheme:rest` (a scheme of 2+ letters, digits, `+.-`,
no spaces or `<`) or an e-mail address `a@b.c`. -/
def isAutolink (t : String) : Bool :=
  let cs := t.toList
  if cs.isEmpty || cs.any (fun c => c == ' ' || c == '<' || c == '>') then false else
  match t.splitOn ":" with
  | sch :: _ :: _ =>
    sch.length ≥ 2 && (sch.toList.headD ' ').isAlpha &&
      sch.toList.all (fun c => c.isAlphanum || c == '+' || c == '.' || c == '-')
  | _ =>
    match t.splitOn "@" with
    | [a, b] => !a.isEmpty && b.contains '.' && !b.startsWith "." && !b.endsWith "."
    | _ => false

private def isPunct (c : Char) : Bool :=
  "!\"#$%&'()*+,-./:;<=>?@[\\]^_`{|}~".contains c

/-- `[ … ]( … )` starting at `i` (the `[`): (`]` column, `)` column). -/
private def linkAt? (cs : Array Char) (i : Nat) : Option (Nat × Nat) := Id.run do
  let n := cs.size
  let mut j := i + 1
  let mut d := 1
  while j < n do
    let c := cs[j]!
    if c == '\\' then j := j + 2; continue
    if c == '[' then d := d + 1
    else if c == ']' then
      d := d - 1
      if d == 0 then break
    j := j + 1
  if j ≥ n || at? cs (j+1) != '(' then return none
  let mut k := j + 2
  let mut p := 1
  while k < n do
    let c := cs[k]!
    if c == '(' then p := p + 1
    else if c == ')' then
      p := p - 1
      if p == 0 then return some (j, k)
    k := k + 1
  return none

/-- Closing delimiter `d` (1 or 2 copies of `c`) for emphasis opened at `i`. -/
private def emphClose? (cs : Array Char) (i : Nat) (c : Char) (k : Nat) : Option Nat := Id.run do
  let n := cs.size
  let s := i + k
  if s ≥ n || isWs cs[s]! || cs[s]! == c then return none
  let mut j := s + 1
  while j + k ≤ n do
    if cs[j]! == '\\' then j := j + 2; continue
    if cs[j]! == '`' then
      -- do not close inside a code span
      let (e, ok) := quotedEnd cs j '`' false
      if ok then j := e; continue
    let hit := (List.range k).all fun t => at? cs (j+t) == c
    if hit && !isWs cs[j-1]! && (k == 2 || at? cs (j+1) != c) then
      if c == '_' && (at? cs (j+k)).isAlphanum then j := j + 1; continue
      return some (j + k)
    j := j + 1
  return none

/-- Tokenize inline Markdown in `cs[from:]`. Text runs are merged. -/
def inlineToks (cs : Array Char) (from_ : Nat := 0) : Array Tok := Id.run do
  let n := cs.size
  let mut out : Array Tok := #[]
  let mut txtStart := from_
  let mut txt := ""
  let mut i := from_
  -- flush pending text before a token at `i`
  let flush (out : Array Tok) (a b : Nat) (t : String) : Array Tok :=
    if t.isEmpty then out else out.push { start := a, stop := b, inl := .text t }
  while i < n do
    let c := cs[i]!
    if c == '\\' && i + 1 < n && isPunct cs[i+1]! then
      if txt.isEmpty then txtStart := i
      txt := txt.push cs[i+1]!; i := i + 2; continue
    if c == '`' then
      let mut k := i
      while k < n && cs[k]! == '`' do k := k + 1
      let run := k - i
      -- find a closing run of exactly `run` backticks
      let mut j := k
      let mut found : Option Nat := none
      while j < n do
        if cs[j]! == '`' then
          let mut e := j
          while e < n && cs[e]! == '`' do e := e + 1
          if e - j == run then found := some j; break
          j := e
        else j := j + 1
      match found with
      | some jc =>
        out := flush out txtStart i txt; txt := ""
        let body := strOf cs k jc
        let body := if body.length ≥ 2 && body.startsWith " " && body.endsWith " " then
          strOf cs (k+1) (jc-1) else body
        out := out.push { start := i, stop := jc + run, inl := .code body }
        i := jc + run; continue
      | none =>
        if txt.isEmpty then txtStart := i
        txt := txt ++ strOf cs i k; i := k; continue
    if (c == '[') || (c == '!' && at? cs (i+1) == '[') then
      let b := if c == '!' then i + 1 else i
      if let some (rb, rp) := linkAt? cs b then
        out := flush out txtStart i txt; txt := ""
        let t := strOf cs (b+1) rb
        let u := (strOf cs (rb+2) rp).trimAscii.toString
        let inl := if c == '!' then Inline.image t u else Inline.link t u
        out := out.push { start := i, stop := rp + 1, mid := rb + 1, inl }
        i := rp + 1; continue
    if c == '*' || c == '_' then
      let left := if i == 0 then ' ' else cs[i-1]!
      let k := if at? cs (i+1) == c then 2 else 1
      if !(c == '_' && left.isAlphanum) then
        if let some e := emphClose? cs i c k then
          out := flush out txtStart i txt; txt := ""
          let body := strOf cs (i+k) (e-k)
          out := out.push { start := i, stop := e, inl := if k == 2 then .bold body else .em body }
          i := e; continue
    if c == '<' then
      let d := at? cs (i+1)
      if d.isAlpha || d == '/' || d == '!' then
        if let some e := findSeq cs (i+1) ">" then
          out := flush out txtStart i txt; txt := ""
          -- an autolink `<https://…>` / `<a@b.c>` is a link, not HTML
          let inner := strOf cs (i+1) e
          out := out.push (if isAutolink inner then
              { start := i, stop := e + 1, mid := e + 1, inl := .link inner inner }
            else { start := i, stop := e + 1, inl := .html (strOf cs i (e+1)) })
          i := e + 1; continue
    if txt.isEmpty then txtStart := i
    txt := txt.push c; i := i + 1
  return flush out txtStart n txt

/-- The inline Markdown of `s` as values (shared with the preview renderer). -/
def inlines (s : String) : Array Inline := (inlineToks (chars s)).map (·.inl)

/-- Spans of the inline tokens. -/
private def inlineSpans (out : Array Span) (toks : Array Tok) : Array Span := Id.run do
  let mut out := out
  for t in toks do
    match t.inl with
    | .text _ => pure ()
    | .code _ => out := out.push ⟨t.start, t.stop, .string⟩
    | .bold _ => out := out.push ⟨t.start, t.stop, .attribute⟩
    | .em _ => out := out.push ⟨t.start, t.stop, .variable⟩
    | .html _ => out := out.push ⟨t.start, t.stop, .comment⟩
    | .link .. | .image .. =>
      out := out.push ⟨t.start, t.mid, .function⟩
      out := push out t.mid t.stop .comment
  return out

/-- A fence opener at `i`: marker and run length (≥ 3 backticks or tildes). -/
private def fenceRun (cs : Array Char) (i : Nat) : Option (Char × Nat) := Id.run do
  let c := at? cs i
  if c != '`' && c != '~' then return none
  let mut j := i
  while j < cs.size && cs[j]! == c do j := j + 1
  if j - i ≥ 3 then return some (c, j - i) else return none

/-- A thematic break: ≥ 3 of one of `- * _`, spaces allowed, nothing else. -/
private def isRule (cs : Array Char) (i : Nat) : Bool := Id.run do
  let c := at? cs i
  if c != '-' && c != '*' && c != '_' then return false
  let mut k := 0
  for j in [i:cs.size] do
    let d := cs[j]!
    if d == c then k := k + 1
    else if !isWs d then return false
  return k ≥ 3

/-- A list marker at `i` (`- * +` or `1.` / `1)` followed by a blank): its end. -/
private def listMarker? (cs : Array Char) (i : Nat) : Option Nat := Id.run do
  let c := at? cs i
  if (c == '-' || c == '*' || c == '+') && (isWs (at? cs (i+1)) || i + 1 == cs.size) then
    return some (i + 1)
  let mut j := i
  while j < cs.size && cs[j]!.isDigit do j := j + 1
  if j > i && j - i ≤ 9 && (at? cs j == '.' || at? cs j == ')') &&
      (isWs (at? cs (j+1)) || j + 1 == cs.size) then return some (j + 1)
  return none

/-- Scan one line of Markdown starting in state `st`: the highlight spans (codepoint columns,
half-open) and the state the next line starts in. -/
def scanLine (st : State) (line : String) : Array Span × State := Id.run do
  let cs := chars line
  let n := cs.size
  let i := skipWs cs 0
  match st with
  | .fence info m len inner =>
    if let some (c, k) := fenceRun cs i then
      if c == m && k ≥ len && skipWs cs (i + k) == n then
        return (push #[] 0 n .string, .text)
    match inner with
    | some ist =>
      let (sp, ist') := Lex.scanLine ist line
      return (sp, .fence info m len (some ist'))
    | none => return (push #[] 0 n .string, st)
  | .text =>
    if i ≥ n then return (#[], .text)
    if i < 4 then
      if let some (c, k) := fenceRun cs i then
        let info := (strOf cs (i + k) n).trimAscii.toString
        let lang := ((info.splitOn " ").headD "").toLower
        let inner := if lang == "lean" || lang == "lean4" then some Lex.State.normal else none
        return (push #[] i n .string, .fence info c k inner)
      if cs[i]! == '#' then
        let mut j := i
        while j < n && cs[j]! == '#' do j := j + 1
        if j - i ≤ 6 && (j == n || isWs cs[j]!) then return (#[⟨i, n, .keyword⟩], .text)
      if cs[i]! == '>' then return (#[⟨i, n, .comment⟩], .text)
      if isRule cs i then return (#[⟨i, n, .symbol⟩], .text)
    let mut out : Array Span := #[]
    let mut start := i
    if let some e := listMarker? cs i then
      out := out.push ⟨i, e, .symbol⟩
      start := e
    return (inlineSpans out (inlineToks cs start), .text)

end Ideil.Lang.MarkdownLex
