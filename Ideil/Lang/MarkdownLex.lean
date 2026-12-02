/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Lang.ScanUtil
import Std.Data.HashMap

/-!
# Markdown line scanner

The scanner gives these kinds:

* ATX headings: `keyword` (the whole line);
* `**bold**`: `attribute`;
* `*em*` and `_em_`: `variable`;
* code spans: `string`;
* links `[t](u)`: `function` for `[t]`, and `comment` for `(u)`;
* `> ` quotes: `comment`;
* list markers and rules: `symbol`;
* fenced blocks: `Lex.scanLine` lexes a ```` ```lean ```` block, with the inner `Lex.State` carried.
  Other fences are `string`;
* HTML tags: `comment`.

TeX `$…$` stays plain text.

`inlines` gives access to the same inline tokenizer as values. The preview renderer uses it, so the
highlighting and the preview agree.
-/

namespace Ideil.Lang.MarkdownLex

open Ideil.Lang.Lex (Span Kind)
open Ideil.Lang.ScanUtil

/-- The scanner state carried between lines: in ordinary text, or inside a fenced code block. -/
inductive State where
  /-- Ordinary text, outside any fence. -/
  | text
  /-- In a fenced block opened by `len` × `marker`. `inner` is the Lean lexer state when the info
  string is `lean` or `lean4`. -/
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
  /-- The column directly after the token (exclusive). -/
  stop : Nat
  /-- For a link or an image, the column where its `(url)` part starts. This is directly after the
  `]`, or the `stop` of the token for an autolink. For other tokens, it is 0. -/
  mid : Nat := 0
  /-- The element. -/
  inl : Inline
deriving Inhabited

/-- True if `t` is CommonMark autolink text: `scheme:rest` (a scheme of 2+ letters, digits, `+.-`,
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

/-- The closers of the brackets of a line. Each kind is found in one pass. Thus, the search for the
closer of each `[` of a line costs time linear in the line. (A scan to the end of the line for each
`[` costs time quadratic in the `[` that have no closer.) Both arrays have one entry for each
column, and `cs.size` means "no closer". -/
structure Closers where
  /-- For a `[` at column `i`, the `]` that a scan from `i + 1` gets to at depth zero. The scan
  counts `[` and `]`, and skips the character after each backslash. -/
  bracket : Array Nat
  /-- For a `(` at column `i`, the `)` that closes it. The scan counts parentheses (there are no
  escapes). -/
  paren : Array Nat

/-- The `Closers` of `cs[from_:]`.

A scan that skips the character after each backslash goes to each column that follows a column that
is not a backslash. Thus, the scans from all the `[` of the line go along one chain of columns, and
one pass over that chain finds each closer. A `[` that the chain skips (an escaped one) still has
its own scan from the next column. It waits on the same stack for the depth below the current depth.
The targets of the stack never decrease towards its top. Thus, a `]` finds its openers from the top.
-/
def closers (cs : Array Char) (from_ : Nat := 0) : Closers := Id.run do
  let n := cs.size
  let mut bracket := Array.replicate n n
  let mut paren := Array.replicate n n
  -- openers not closed yet, each with the depth whose return closes it
  let mut wait : Array (Nat × Int) := #[]
  let mut d : Int := 0
  let mut j := from_
  while j < n do
    let c := cs[j]!
    if c == '\\' then
      if at? cs (j+1) == '[' then wait := wait.push (j + 1, d - 1)
      j := j + 2; continue
    if c == '[' then wait := wait.push (j, d); d := d + 1
    else if c == ']' then
      d := d - 1
      let mut more := true
      while more do
        match wait.back? with
        | some (o, t) =>
          if t == d then bracket := bracket.set! o j; wait := wait.pop else more := false
        | none => more := false
    j := j + 1
  let mut open_ : Array Nat := #[]
  for k in [from_:n] do
    let c := cs[k]!
    if c == '(' then open_ := open_.push k
    else if c == ')' then
      if let some o := open_.back? then paren := paren.set! o k; open_ := open_.pop
  return { bracket, paren }

/-- `[ … ]( … )` that starts at `i` (the `[`). The result is the `]` column and the `)` column. -/
def linkAt? (cl : Closers) (i : Nat) : Option (Nat × Nat) :=
  let j := cl.bracket.getD i cl.bracket.size
  let k := cl.paren.getD (j + 1) cl.paren.size
  if j + 1 < cl.paren.size && k < cl.paren.size then some (j, k) else none

/-- True if `k` copies of `c` at column `j` (`j ≥ 1`) close emphasis. The conditions are:

* the copies are not after a blank;
* when `k` is 1, a third `c` does not follow them;
* for `_`, a letter or a digit does not follow. -/
def emphCloses (cs : Array Char) (j : Nat) (c : Char) (k : Nat) : Bool :=
  (List.range k).all (fun t => at? cs (j+t) == c) && !isWs (at? cs (j-1)) &&
    (k == 2 || at? cs (j+1) != c) && !(c == '_' && (at? cs (j+k)).isAlphanum)

/-- For emphasis of `k` copies of `c`, a table with one entry for each column `j`. The entry is the
first column of a closer (`emphCloses`) that a scan from `j` gets to (`cs.size` when there is none).
The scan skips the character after a backslash, and a `` `…` `` span. The step of each column goes
forward. Thus, the function fills the table from the end of the line in one pass, and emphasis stays
linear in the line. (A scan for each opener costs time quadratic in the openers that have no
closer.) -/
def emphClosers (cs : Array Char) (c : Char) (k : Nat) : Array Nat := Id.run do
  let n := cs.size
  -- column `n` and `n + 1` stand for "past the end"
  let mut ans := Array.replicate (n + 2) n
  let mut nextTick := n
  let mut j := n
  while j > 0 do
    j := j - 1
    let x := cs[j]!
    let v :=
      if x == '\\' then ans[j + 2]!
      else if x == '`' && nextTick < n then ans[nextTick + 1]!
      else if j ≥ 1 && j + k ≤ n && emphCloses cs j c k then j
      else ans[j + 1]!
    ans := ans.set! j v
    if x == '`' then nextTick := j
  return ans

/-- The end of the closer for emphasis of `k` copies of `c` opened at `i`, given
`emphClosers cs c k`. -/
def emphCloseIn (cs : Array Char) (tbl : Array Nat) (i : Nat) (c : Char) (k : Nat) :
    Option Nat :=
  let s := i + k
  if s ≥ cs.size || isWs cs[s]! || cs[s]! == c then none
  else
    let j := tbl.getD (s + 1) cs.size
    if j < cs.size then some (j + k) else none

/-- The whole runs of backticks of a line by their length: for each length, the columns where
the runs of that length start, in order. A code span's closer is the first run of its opener's
length after the opener, so one table serves every opener of the line. -/
def tickRuns (cs : Array Char) : Std.HashMap Nat (Array Nat) := Id.run do
  let n := cs.size
  let mut out : Std.HashMap Nat (Array Nat) := {}
  let mut j := 0
  while j < n do
    if cs[j]! == '`' then
      let mut e := j
      while e < n && cs[e]! == '`' do e := e + 1
      -- taken out of the map first, so that the push does not copy the array
      let starts := out.getD (e - j) #[]
      out := (out.erase (e - j)).insert (e - j) (starts.push j)
      j := e
    else j := j + 1
  return out

/-- Tokenizes inline Markdown in `cs[from:]`. The function merges text runs. It is linear in the
line. Each search for a closer uses a table that the function makes one time for the line
(`closers`, `emphClosers`, `tickRuns`). Thus, a line of openers without closers costs no more than a
different line. -/
def inlineToks (cs : Array Char) (from_ : Nat := 0) : Array Tok := Id.run do
  let n := cs.size
  let mut out : Array Tok := #[]
  let mut txtStart := from_
  let mut txt := ""
  let mut i := from_
  -- the line's bracket closers, found at the first `[`
  let mut cl : Option Closers := none
  -- the first `>` at or after `gtFrom` (`n` when none): every `<` after it but not past it
  -- shares the answer, so the line is searched for `>` once in all
  let mut gtFrom := n + 1
  let mut gt := n
  -- the emphasis closer tables (`*`, `**`, `_`, `__`), each made at its first opener
  let mut emph : Array (Option (Array Nat)) := #[none, none, none, none]
  -- the backtick runs by length (made at the first backtick), and for each length the index
  -- of the first run that a later search can still use: the searches move forward only
  let mut ticks : Option (Std.HashMap Nat (Array Nat)) := none
  let mut tickAt : Std.HashMap Nat Nat := {}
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
      -- find a closing run of exactly `run` backticks: the first such run that starts at or
      -- after `k` (`cs[k]` is not a backtick, so every run after it is a whole run)
      let tk ← match ticks with
        | some t => pure t
        | none => pure (tickRuns cs)
      let starts := tk.getD run #[]
      let mut at_ := tickAt.getD run 0
      while h : at_ < starts.size do
        if starts[at_] ≥ k then break
        at_ := at_ + 1
      ticks := some tk
      tickAt := tickAt.insert run at_
      match starts[at_]? with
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
      let cl' ← match cl with
        | some x => pure x
        | none => pure (closers cs from_)
      cl := some cl'
      if let some (rb, rp) := linkAt? cl' b then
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
        let slot := (if c == '*' then 0 else 2) + (k - 1)
        let tbl ← match emph[slot]! with
          | some t => pure t
          | none => pure (emphClosers cs c k)
        emph := emph.set! slot (some tbl)
        if let some e := emphCloseIn cs tbl i c k then
          out := flush out txtStart i txt; txt := ""
          let body := strOf cs (i+k) (e-k)
          out := out.push { start := i, stop := e, inl := if k == 2 then .bold body else .em body }
          i := e; continue
    if c == '<' then
      let d := at? cs (i+1)
      if d.isAlpha || d == '/' || d == '!' then
        if !(gtFrom ≤ i + 1 && i + 1 ≤ gt) then
          gtFrom := i + 1; gt := (findSeq cs (i+1) ">").getD n
        if gt < n then
          let e := gt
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

/-- A thematic break: 3 or more of one of `- * _`, with spaces permitted and nothing else. -/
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

/-- Scans one line of Markdown that starts in state `st`. The result is the highlight spans
(codepoint columns, half-open) and the state that the next line starts in. The function does not
scan a line of `Ideil.Core.Text.tokenLimit` codepoints or more (as
`editor.maxTokenizationLineLength` in VS Code). Such a line gets no spans, and the state does not
change. -/
def scanLine (st : State) (line : String) : Array Span × State := Id.run do
  if Ideil.Core.Text.tooLongToLex line then return (#[], st)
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
