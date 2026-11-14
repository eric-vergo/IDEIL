/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Lang.Lang
import Ideil.Lang.Scan
import Ideil.Core.LineDiff

/-!
# Math spans in comments, Markdown and Verso text

Finds the TeX formulas an editor line shows as rendered math (inline math preview,
`docs/decisions/WP6-M1-display-map.md`). Pure, no `Lean.*` import.

* **Lean** files: only inside the lexer's `comment` / `docComment` spans (line comments, block
  comments, docstrings, module docs), never in strings or code. Delimiters `$…$`, `$$…$$`,
  `\(…\)`, `\[…\]` and Verso's roles `` $`…` `` / `` $$`…` ``; Markdown code spans (backticks) and
  fenced blocks inside a comment hold no math.
* **Markdown** files: outside code spans and fences (`MarkdownLex`'s `string` spans); `$…$`,
  `$$…$$`, `\(…\)`, `\[…\]`; a blank line ends an open display block.
* **Verso** text: a Lean file's lines after its `#doc … =>` line; the roles `` $`…` `` and
  `` $$`…` `` only (a plain `$` is text there), outside code spans, fences and `%%%` blocks.

`\$` is an escape; an unclosed delimiter is no span. Inline forms stay on one line; display forms
(`$$`, `\[`, `` $$` ``) may span lines (the `MState` carries the open block). Columns are
codepoints; `start`/`stop` cover the delimiters, `srcStart`/`srcStop` the TeX body (for a
multi-line span `srcStart` is on `line` and `srcStop` on `stopLine`).
-/

namespace Ideil.Lang.MathScan

open Ideil.Lang.ScanUtil

/-- The delimiter a span was written with. -/
inductive Delim where
  /-- `$…$` -/
  | dollar
  /-- `$$…$$` -/
  | dollar2
  /-- `\(…\)` -/
  | paren
  /-- `\[…\]` -/
  | bracket
  /-- Verso `` $`…` `` -/
  | versoInline
  /-- Verso `` $$`…` `` -/
  | versoDisplay
deriving BEq, DecidableEq, Repr, Inhabited

/-- Whether the delimiter is display math (a block below the line). -/
def Delim.display : Delim → Bool
  | .dollar2 | .bracket | .versoDisplay => true
  | _ => false

/-- One formula. -/
structure MathSpan where
  /-- First line of the span. -/
  line : Nat
  /-- Column of the first delimiter character, on `line` (0-based codepoints). -/
  start : Nat
  /-- Column just after the last delimiter character, on `stopLine` (exclusive). -/
  stop : Nat
  /-- Column where the TeX body starts, on `line`. -/
  srcStart : Nat
  /-- Column just after the TeX body, on `stopLine` (exclusive). -/
  srcStop : Nat
  /-- Whether it is display math (a block below the line), as `Delim.display` says. -/
  display : Bool
  /-- The TeX body (lines joined with `\n`). -/
  tex : String
  /-- The delimiter the span was written with. -/
  delim : Delim
  /-- Last line of the span (`line` unless a display block spans lines). -/
  stopLine : Nat
deriving BEq, Repr, Inhabited

/-- Whether the span sits on one line. -/
def MathSpan.singleLine (sp : MathSpan) : Bool := sp.line == sp.stopLine

/-- What kind of text a document holds for the scanner. -/
inductive DocLang where
  /-- Lean source: comments; Verso text after a `#doc … =>` line. -/
  | lean
  /-- Markdown: everything outside code spans and fences. -/
  | markdown
  /-- Verso document text from the first line. -/
  | verso
  /-- No math (every other language). -/
  | none
deriving BEq, DecidableEq, Repr, Inhabited

/-- The scanner's document kind for an editor language. -/
def DocLang.ofLang : Lang → DocLang
  | .lean => .lean
  | .markdown => .markdown
  | _ => .none

/-- A display block opened on an earlier line and not yet closed. -/
structure OpenBlock where
  /-- The delimiter that opened it. -/
  delim : Delim
  /-- Backticks of a Verso role (0 otherwise). -/
  ticks : Nat := 0
  /-- The line it was opened on. -/
  line : Nat
  /-- Column of the opening delimiter, on `line`. -/
  start : Nat
  /-- Column where the TeX body starts, on `line`. -/
  srcStart : Nat
  /-- The TeX body collected so far (lines joined with `\n`). -/
  tex : String
deriving BEq, Repr, Inhabited

/-- The scanner state at the start of a line. -/
structure MState where
  /-- The display block still open at the start of the line, if any. -/
  open? : Option OpenBlock := none
  /-- Inside a fenced block (marker, run length) of a comment or of Verso text. -/
  fence : Option (Char × Nat) := none
  /-- Inside a Verso `%%%` metadata block. -/
  inMeta : Bool := false
  /-- Past the `#doc … =>` line: Verso document text. -/
  verso : Bool := false
deriving BEq, Repr, Inhabited

/-- The first state of a document of kind `k`. -/
def MState.init : DocLang → MState
  | .verso => { verso := true }
  | _ => {}

/-! ## The inline scanner -/

/-- Which delimiters a region allows. -/
structure Rules where
  /-- `$…$`, `$$…$$`, `\(…\)` and `\[…\]` are math. -/
  dollar : Bool
  /-- Verso's roles `` $`…` `` and `` $$`…` `` are math. -/
  verso : Bool

/-- Length of the run of `c` at `i`. -/
private def runLen (cs : Array Char) (i : Nat) (c : Char) : Nat := Id.run do
  let mut j := i
  while j < cs.size && cs[j]! == c do j := j + 1
  return j - i

/-- The closer of `d` (`ticks` backticks for a Verso role) in `[i, b)`: its column. -/
private def closer? (cs : Array Char) (i b : Nat) (d : Delim) (ticks : Nat) :
    Option Nat := Id.run do
  let mut j := i
  while j < b do
    let c := cs[j]!
    match d with
    | .versoInline | .versoDisplay =>
      if c == '`' then
        let k := runLen cs j '`'
        if k == ticks then return some j
        j := j + k
      else j := j + 1
    | _ =>
      if c == '\\' then
        if d == .paren && at? cs (j+1) == ')' then return some j
        if d == .bracket && at? cs (j+1) == ']' then return some j
        j := j + 2
      else if c == '$' then
        if d == .dollar2 then
          if at? cs (j+1) == '$' then return some j
          j := j + 1
        else if d == .dollar then
          -- a closing `$`: not after a blank, not before a digit
          if j > i && !isWs cs[j-1]! && !(at? cs (j+1)).isDigit then return some j
          j := j + 1
        else j := j + 1
      else j := j + 1
  return none

/-- The closer's length. -/
private def closerLen (d : Delim) (ticks : Nat) : Nat :=
  match d with
  | .dollar => 1
  | .dollar2 | .paren | .bracket => 2
  | .versoInline | .versoDisplay => ticks

/-- Scan the region `[a, b)` of line `ln` (characters `cs`) with `open?` carried in: the spans
found, the block still open at `b`, and whether `b` is inside a formula being typed: the
earliest construct left unclosed at `b` is a formula (an inline opener `$`, `\(`, `` $` `` with no
closer, or a display block) rather than a code span (an unmatched backtick run). -/
def scanRegionT (cs : Array Char) (ln a b : Nat) (r : Rules) (open? : Option OpenBlock) :
    Array MathSpan × Option OpenBlock × Bool := Id.run do
  let mut out : Array MathSpan := #[]
  let mut i := a
  let mut first : Option Bool := none
  if let some ob := open? then
    match closer? cs a b ob.delim ob.ticks with
    | some j =>
      let tex := ob.tex ++ "\n" ++ strOf cs a j
      out := out.push
        { line := ob.line, start := ob.start, stop := j + closerLen ob.delim ob.ticks,
          srcStart := ob.srcStart, srcStop := j, display := true, tex, delim := ob.delim,
          stopLine := ln }
      i := j + closerLen ob.delim ob.ticks
    | none => return (out, some { ob with tex := ob.tex ++ "\n" ++ strOf cs a b }, true)
  while i < b do
    let c := cs[i]!
    if c == '\\' then
      let d := at? cs (i+1)
      if r.dollar && (d == '(' || d == '[') then
        let delim := if d == '(' then Delim.paren else .bracket
        match closer? cs (i+2) b delim 0 with
        | some j =>
          if j > i + 2 then
            out := out.push
              { line := ln, start := i, stop := j + 2, srcStart := i + 2, srcStop := j,
                display := delim.display, tex := strOf cs (i+2) j, delim, stopLine := ln }
          i := j + 2; continue
        | none =>
          if delim == .bracket then
            return (out, some { delim, line := ln, start := i, srcStart := i + 2,
                                tex := strOf cs (i+2) b }, first.getD true)
          if first.isNone then first := some true
          i := i + 2; continue
      i := i + 2; continue
    if c == '$' then
      let n := runLen cs i '$'
      -- Verso roles: `$` / `$$` then a backtick run
      if r.verso && n ≤ 2 && at? cs (i+n) == '`' then
        let ticks := runLen cs (i+n) '`'
        let s := i + n + ticks
        let delim := if n == 2 then Delim.versoDisplay else .versoInline
        match closer? cs s b delim ticks with
        | some j =>
          out := out.push { line := ln, start := i, stop := j + ticks, srcStart := s, srcStop := j,
                            display := delim.display, tex := strOf cs s j, delim, stopLine := ln }
          i := j + ticks; continue
        | none =>
          if delim == .versoDisplay then
            return (out, some { delim, ticks, line := ln, start := i, srcStart := s,
                                tex := strOf cs s b }, first.getD true)
          if first.isNone then first := some true
          i := s; continue
      if !r.dollar then i := i + n; continue
      if n == 2 then
        match closer? cs (i+2) b .dollar2 0 with
        | some j =>
          if j > i + 2 then
            out := out.push
              { line := ln, start := i, stop := j + 2, srcStart := i + 2, srcStop := j,
                display := true, tex := strOf cs (i+2) j, delim := .dollar2, stopLine := ln }
          i := j + 2; continue
        | none =>
          return (out, some { delim := .dollar2, line := ln, start := i, srcStart := i + 2,
                              tex := strOf cs (i+2) b }, first.getD true)
      if n == 1 && i + 1 < b && !isWs cs[i+1]! then
        match closer? cs (i+1) b .dollar 0 with
        | some j =>
          out := out.push
            { line := ln, start := i, stop := j + 1, srcStart := i + 1, srcStop := j,
              display := false, tex := strOf cs (i+1) j, delim := .dollar, stopLine := ln }
          i := j + 1; continue
        | none =>
          if first.isNone then first := some true
          i := i + 1; continue
      i := i + n; continue
    if c == '`' then
      -- a code span (no math inside); an unmatched run is text
      let k := runLen cs i '`'
      let mut j := i + k
      let mut found := false
      while j < b do
        if cs[j]! == '`' then
          let e := runLen cs j '`'
          if e == k then found := true; j := j + e; break
          j := j + e
        else j := j + 1
      if !found && first.isNone then first := some false
      i := if found then j else i + k; continue
    i := i + 1
  return (out, none, first.getD false)

/-- `scanRegionT` without the typing flag. -/
def scanRegion (cs : Array Char) (ln a b : Nat) (r : Rules) (open? : Option OpenBlock) :
    Array MathSpan × Option OpenBlock :=
  let (sp, o, _) := scanRegionT cs ln a b r open?
  (sp, o)

/-! ## Lines -/

/-- A fence marker (≥ 3 backticks or tildes) at `i`. -/
private def fenceAt? (cs : Array Char) (i : Nat) : Option (Char × Nat) :=
  let c := at? cs i
  if c != '`' && c != '~' then none else
  let k := runLen cs i c
  if k ≥ 3 then some (c, k) else none

/-- Whether the line closes the fence `(c, k)`: only blanks around a run of ≥ `k` of `c`. -/
private def closesFence (cs : Array Char) (from_ : Nat) (f : Char × Nat) : Bool :=
  let i := skipWs cs from_
  let k := runLen cs i f.1
  k ≥ f.2 && skipWs cs (i + k) == cs.size

/-- The `#doc (…) "…" =>` line that starts Verso text. -/
def isDocLine (line : String) : Bool :=
  let t := line.trimAscii.toString
  t.startsWith "#doc" && t.endsWith "=>"

/-- Verso text: fences, `%%%` blocks, then the roles. -/
private def scanVerso (cs : Array Char) (ln : Nat) (st : MState) : Array MathSpan × MState :=
  let i := skipWs cs 0
  if st.inMeta then
    (#[], if matchAt cs i "%%%" then { st with inMeta := false } else st)
  else if let some f := st.fence then
    (#[], if closesFence cs 0 f then { st with fence := none } else st)
  else if st.open?.isNone && matchAt cs i "%%%" then (#[], { st with inMeta := true })
  else if let (some f, none) := (fenceAt? cs i, st.open?) then (#[], { st with fence := some f })
  else if i ≥ cs.size then (#[], { st with open? := none })  -- a blank line ends an open block
  else
    let (sp, o) := scanRegion cs ln 0 cs.size { dollar := false, verso := true } st.open?
    (sp, { st with open? := o })

/-- The comment regions of a Lean line: maximal runs of adjacent comment spans. -/
private def commentRegions (spans : Array Lex.Span) : Array (Nat × Nat) := Id.run do
  let mut out : Array (Nat × Nat) := #[]
  for s in spans do
    if s.kind == .comment || s.kind == .docComment then
      match out.back? with
      | some (a, b) =>
        if b == s.start then out := out.pop.push (a, s.stop) else out := out.push (s.start, s.stop)
      | none => out := out.push (s.start, s.stop)
  return out

/-- Where a comment region's text starts (after the comment's opening dashes). -/
private def bodyStart (cs : Array Char) (a : Nat) : Nat :=
  if matchAt cs a "/--" || matchAt cs a "/-!" then a + 3
  else if matchAt cs a "/-" || matchAt cs a "--" then a + 2 else a

/-- A Lean line: the comment regions (a block comment carries an open block and a fence to the
next line; a line comment does not); the `#doc` line switches to Verso text. -/
private def scanLean (cs : Array Char) (ln : Nat) (st : MState) (lexSt : Lex.State)
    (text : String) : Array MathSpan × MState := Id.run do
  let (spans, lexEnd) := Lex.scanLine lexSt text
  let carry := match lexEnd with | .blockComment .. => true | _ => false
  let mut out : Array MathSpan := #[]
  let mut open? := st.open?
  let mut fence := st.fence
  let regions := commentRegions spans
  if regions.isEmpty && !(match lexSt with | .blockComment .. => true | _ => false) then
    open? := none; fence := none
  for (a, b) in regions do
    -- a region not continued from the previous line starts fresh
    if a > 0 || !(match lexSt with | .blockComment .. => true | _ => false) then
      open? := none; fence := none
    let body := if a == 0 && (match lexSt with | .blockComment .. => true | _ => false) then 0
      else bodyStart cs a
    let i := skipWs cs body
    if let some f := fence then
      if runLen cs i f.1 ≥ f.2 then fence := none
      continue
    if open?.isNone then
      if let some f := fenceAt? cs i then
        fence := some f; continue
    let (sp, o) := scanRegion cs ln body b { dollar := true, verso := true } open?
    out := out ++ sp
    open? := o
  -- what stays open only survives inside a block comment that goes on
  let lastEnds := match regions.back? with | some (_, b) => b ≥ cs.size | none => false
  if !(carry && lastEnds) then open? := none; fence := none
  let verso := lexSt == .normal && isDocLine text
  return (out, { st with open?, fence, verso := st.verso || verso })

/-- A Markdown line: everything but code (`string` spans); a blank line ends an open block. -/
private def scanMarkdown (cs : Array Char) (ln : Nat) (st : MState) (mdSt : MarkdownLex.State)
    (text : String) : Array MathSpan × MState := Id.run do
  if skipWs cs 0 ≥ cs.size then return (#[], { st with open? := none })
  let (spans, _) := MarkdownLex.scanLine mdSt text
  let mut out : Array MathSpan := #[]
  let mut open? := st.open?
  let mut a := 0
  let rules : Rules := { dollar := true, verso := false }
  for s in spans do
    if s.kind == .string then
      if s.start > a then
        let (sp, o) := scanRegion cs ln a s.start rules open?
        out := out ++ sp; open? := o
      -- code ends an open block
      if s.start == 0 && s.stop ≥ cs.size then open? := none
      a := max a s.stop
  if a < cs.size then
    let (sp, o) := scanRegion cs ln a cs.size rules open?
    out := out ++ sp; open? := o
  return (out, { st with open? })

/-- Scan line `ln` (text `text`) of a document of kind `k`, starting in math state `st` and
editor-scanner state `lexSt`: the spans that end on this line and the next line's state. A line
too long to tokenise (`Ideil.Core.Text.tooLongToLex`) holds no span and keeps the state. -/
def scanLine (k : DocLang) (lexSt : Scan.LineState) (st : MState) (ln : Nat) (text : String) :
    Array MathSpan × MState :=
  if Ideil.Core.Text.tooLongToLex text then (#[], st) else
  let cs := chars text
  match k with
  | .none => (#[], st)
  | .markdown =>
    let mdSt := match lexSt with | .markdown s => s | _ => .text
    scanMarkdown cs ln st mdSt text
  | .lean | .verso =>
    if st.verso then scanVerso cs ln st else
    let lx := match lexSt with | .lean s => s | _ => .normal
    scanLean cs ln st lx text

/-- Every line's spans (each span in the array of its `stopLine`). `lex` gives the Lean lexer's
start state per line (`Lex.LexCache.build lines` when omitted); Markdown is lexed here. -/
def scanLines (kind : DocLang) (lines : Array String)
    (lex : Lex.LexCache := Lex.LexCache.build lines) : Array (Array MathSpan) := Id.run do
  let mut st := MState.init kind
  let mut md : MarkdownLex.State := .text
  let mut out : Array (Array MathSpan) := Array.mkEmpty lines.size
  for h : i in [0:lines.size] do
    let text := lines[i]
    let lexSt : Scan.LineState := match kind with
      | .markdown => .markdown md
      | _ => .lean (lex.starts.getD i .normal)
    let (sp, st') := scanLine kind lexSt st i text
    out := out.push sp
    st := st'
    if kind == .markdown then md := (MarkdownLex.scanLine md text).2
  return out

/-! ## Typing into a formula -/

/-- Whether the end of `cs` (a line's text up to and including what is being typed) is inside a
formula: an inline opener with no closer yet, or a display block still open (opened on this line
or carried in by `st`), in a part of the line that holds math (a comment region of a Lean line,
Markdown outside code, Verso text outside code, fences and metadata). -/
private def tailOpen (k : DocLang) (lexSt : Scan.LineState) (st : MState) (ln : Nat)
    (cs : Array Char) (text : String) : Bool := Id.run do
  let n := cs.size
  match k with
  | .none => return false
  | .markdown =>
    let mdSt := match lexSt with | .markdown s => s | _ => .text
    let (spans, _) := MarkdownLex.scanLine mdSt text
    let rules : Rules := { dollar := true, verso := false }
    let mut open? := st.open?
    let mut a := 0
    for s in spans do
      if s.kind == .string then
        if s.start > a then open? := (scanRegion cs ln a s.start rules open?).2
        if s.start == 0 && s.stop ≥ n then open? := none
        a := max a s.stop
    if a ≥ n then return false
    let (_, _, tl) := scanRegionT cs ln a n rules open?
    return tl
  | .lean | .verso =>
    if st.verso then
      let i := skipWs cs 0
      if st.inMeta || st.fence.isSome then return false
      if st.open?.isNone && (matchAt cs i "%%%" || (fenceAt? cs i).isSome) then return false
      let (_, _, tl) := scanRegionT cs ln 0 n { dollar := false, verso := true } st.open?
      return tl
    let lx := match lexSt with | .lean s => s | _ => .normal
    let inBlock := match lx with | .blockComment .. => true | _ => false
    let (spans, _) := Lex.scanLine lx text
    let mut open? := st.open?
    let mut fence := st.fence
    let mut res := false
    for (a, b) in commentRegions spans do
      res := false
      if a > 0 || !inBlock then open? := none; fence := none
      let body := if a == 0 && inBlock then 0 else bodyStart cs a
      let i := skipWs cs body
      if let some f := fence then
        if runLen cs i f.1 ≥ f.2 then fence := none
        continue
      if open?.isNone then
        if let some f := fenceAt? cs i then
          fence := some f; continue
      let (_, o, tl) := scanRegionT cs ln body b { dollar := true, verso := true } open?
      open? := o
      res := b ≥ n && tl
    return res

/-- Whether text typed at column `col` of line `ln` (`text`, start states `lexSt` / `st`) lands
inside a formula, so that a typed `\` is TeX and not a Unicode abbreviation: inside a span of the
line, or after an opener of any delimiter not closed before `col` (the formula the user is typing,
on one line or the inner lines of an open display block). With `typed := "\\("` (or `"\\["`) it
answers whether that opener starts a formula here. Never on a line too long to tokenise
(`Ideil.Core.Text.tooLongToLex`), which holds no formula. -/
def inMathAt (k : DocLang) (lexSt : Scan.LineState) (st : MState) (ln : Nat) (text : String)
    (col : Nat) (typed : String := "\\") : Bool :=
  if k == .none || Ideil.Core.Text.tooLongToLex text then false else
  let pre := (chars text).extract 0 col ++ chars typed
  tailOpen k lexSt st ln pre (String.ofList pre.toList) ||
  (scanLine k lexSt st ln text).1.any fun sp =>
    (sp.line != ln || sp.srcStart ≤ col) && col ≤ sp.srcStop

/-! ## The per-document cache -/

/-- Spans of lines `[0, valid)` and the scanner state at the start of each of lines `[0, valid]`
(`EditorDoc.math`, filled by `State.prepareFrame` from the highlight cache's lexer states). -/
structure Cache where
  /-- The document kind the cache was built for. -/
  kind : DocLang := .none
  /-- The highlight cache's `gen` the spans were computed for. -/
  gen : Nat := 0
  /-- The lines the spans describe. -/
  snap : Array String := #[]
  /-- The spans of each scanned line, indexed by the line they end on (entries from `valid` on
  are left from an earlier text: kept so that a rescan writes only the entries that change). -/
  spans : Array (Array MathSpan) := #[]
  /-- The scanner state at the start of each scanned line, plus the next one (exact up to
  `valid`, as `spans`). -/
  starts : Array MState := #[{}]
  /-- Lines `[0, valid)` have their spans in `spans` and their start states in `starts`. -/
  valid : Nat := 0
  /-- The scanned lines on which display math ends, ascending: the lines whose block rows the
  editor's scrollbar and its row arithmetic add up, without visiting every line. -/
  display : Array Nat := #[]
  /-- The guessed window's first line (`provSpans[i]` holds line `provFrom + i`'s spans). -/
  provFrom : Nat := 0
  /-- The guessed window: the spans of lines `[provFrom, provFrom + provSpans.size)`, scanned for
  the text of `provGen` from a guessed state at `provFrom` (`Cache.view`); lines a frame shows past
  `valid` until the exact scan reaches them. -/
  provSpans : Array (Array MathSpan) := #[]
  /-- The scanner state at the start of each line of the window, plus the next one. -/
  provStarts : Array MState := #[]
  /-- The highlight generation the window was scanned for (it is used only while `gen` is that). -/
  provGen : Nat := 0
  /-- What the lexer states the window was scanned with depend on (`Cache.view`'s `lexKey`): a
  window is extended only while that is the same. -/
  provLex : Nat × Nat := (0, 0)
deriving Inhabited

/-- The spans that end on line `l`: the exact ones of a scanned line, else the guessed window's
when it covers the line (none otherwise). -/
def Cache.on (c : Cache) (l : Nat) : Array MathSpan :=
  if l < c.valid then c.spans.getD l #[]
  else if c.provGen == c.gen && c.provFrom ≤ l then c.provSpans.getD (l - c.provFrom) #[]
  else #[]

/-- The scanner state at the start of line `l`: exact up to `valid`, else the guessed window's
when it covers the line, else the document's first state. -/
def Cache.startAt (c : Cache) (l : Nat) : MState :=
  if l ≤ c.valid then c.starts.getD l (MState.init c.kind)
  else if c.provGen == c.gen && c.provFrom ≤ l && l < c.provFrom + c.provStarts.size then
    c.provStarts[l - c.provFrom]!
  else MState.init c.kind

/-- `xs` without its elements from index `n` on. -/
def dropFrom {α : Type} (xs : Array α) (n : Nat) : Array α := Id.run do
  let mut xs := xs
  while xs.size > n do xs := xs.pop
  return xs

/-- The cache with only lines `[0, a)` valid (the arrays keep their entries). -/
def Cache.truncate (c : Cache) (a : Nat) : Cache := Id.run do
  if c.valid ≤ a then return c
  let display := c.display
  let c := { c with display := #[] }
  let mut display := display
  while display.back?.any (· ≥ a) do display := display.pop
  return { c with valid := a, display }

/-- `xs` with `x` at index `i` (pushed at its end when `i = xs.size`), written only when the entry
there differs: the cache's arrays are shared with earlier states in the GUI (so a write copies the
whole array), and a keystroke rarely changes a line's spans or its end state. -/
@[inline] def setIfChanged {α : Type} [BEq α] (xs : Array α) (i : Nat) (x : α) : Array α :=
  if h : i < xs.size then (if xs[i] == x then xs else xs.set i x) else xs.push x

/-- Bring the cache to `lines` (highlight generation `gen`) and scan up to line `upTo`.
`lexStart l` is the editor scanner's start state of line `l` (exact up to `upTo`). `diff?`, when
given, is the change from the cache's lines to `lines` (`HighlightCache.diffSince` of its `gen`),
so the first changed line is known without comparing the lines before it. -/
def Cache.ensure (c : Cache) (kind : DocLang) (gen : Nat) (lines : Array String)
    (lexStart : Nat → Scan.LineState) (upTo : Nat) (diff? : Option Ideil.Core.LineDiff := none)
    (budget : Nat := lines.size + 1) : Cache := Id.run do
  let fresh := c.kind != kind
  let mut c := if fresh then { kind } else c
  if kind == .none then return c
  if c.gen != gen || c.snap.size != lines.size then
    -- the first changed line: everything before it is still exact
    let old := c.snap
    let m := min old.size lines.size
    let d := match diff? with
      | some df => if fresh then (Ideil.Core.LineDiff.of old lines).pre else min df.pre m
      | none => (Ideil.Core.LineDiff.of old lines).pre
    let a := if old.size == lines.size && d == m then c.valid else min d c.valid
    -- the guessed window keeps the lines above the first changed one (`d`), now for `gen`
    let keep := if c.provGen == c.gen && !fresh && d ≥ c.provFrom then d - c.provFrom else 0
    let c' := if keep == 0 then { c with provSpans := #[], provStarts := #[] } else
      { c with provSpans := c.provSpans.extract 0 (min keep c.provSpans.size),
               provStarts := c.provStarts.extract 0 (min (keep + 1) c.provStarts.size),
               provGen := gen }
    c := { c'.truncate a with gen, snap := lines }
  if c.starts.isEmpty then c := { c with starts := #[MState.init kind] }
  let stop := min (upTo + 1) lines.size
  -- (a frame's `budget`: lines farther down are shown from the guessed window, `Cache.view`)
  let stop := if stop > c.valid + budget then c.valid else stop
  let mut spans := c.spans
  let mut starts := c.starts
  let mut display := c.display
  c := { c with spans := #[], starts := #[], display := #[] }  -- (the arrays above unshared)
  -- entries past the text (a shorter text than the last one) go
  if spans.size > lines.size then
    spans := dropFrom spans lines.size; starts := dropFrom starts (lines.size + 1)
  let mut i := c.valid
  while i < stop do
    let st := starts.getD i (MState.init kind)
    let (sp, st') := scanLine kind (lexStart i) st i lines[i]!
    if sp.any (·.display) then display := display.push i
    spans := setIfChanged spans i sp
    starts := setIfChanged starts (i + 1) st'
    i := i + 1
  return { c with spans, starts, display, valid := max c.valid i }

/-- Spans for the lines `[first, stop)` of `lines` (highlight generation `gen`, after `ensure`):
nothing to do when they are all scanned; otherwise the guessed window is made to cover the lines
past `valid`, extended from its last state when it is for this text, starts above them and ends
at most `lookback` lines above, else scanned anew `lookback` lines above them (not above `lo`, the
first line whose lexer state `lexStart` knows past its exact ones), from the exact state at
`valid` when that is where it starts, else from the document's first state with the Verso flag of
the last exact state. `lexKey` names the guesses `lexStart` gives past its exact states (the
highlight cache's `valid` and window start): a window scanned with other guesses is scanned anew,
so that the spans shown always follow the colours shown. The lines scanned are returned with the
cache. -/
def Cache.view (c : Cache) (kind : DocLang) (gen : Nat) (lines : Array String)
    (lexStart : Nat → Scan.LineState) (first stop lookback lo : Nat) (windowMax : Nat := 4000)
    (lexKey : Nat × Nat := (0, 0)) : Cache × Nat := Id.run do
  let stop := min stop lines.size
  if kind == .none || c.kind != kind || stop ≤ c.valid then return (c, 0)
  let need := max first c.valid
  let mine := c.provGen == gen && c.provLex == lexKey && !c.provStarts.isEmpty
  let wEnd := c.provFrom + c.provSpans.size
  if mine && c.provFrom ≤ need && stop ≤ wEnd then return (c, 0)
  let extend := mine && c.provFrom ≤ need && need ≤ wEnd + lookback &&
    stop - c.provFrom ≤ windowMax
  let w0 := max c.valid (max (need - min need lookback) lo)
  let guess : MState := { MState.init kind with verso := (c.starts.getD c.valid {}).verso }
  let (w0, spans, starts) :=
    if extend then (c.provFrom, c.provSpans, c.provStarts)
    else (w0, #[], #[if w0 == c.valid then c.starts.getD c.valid guess else guess])
  let c := { c with provSpans := #[], provStarts := #[] }  -- (the window's arrays unshared)
  let mut spans := spans
  let mut starts := starts
  let mut i := w0 + spans.size
  let mut count := 0
  while i < stop do
    let (sp, st') := scanLine kind (lexStart i) starts.back! i lines[i]!
    spans := spans.push sp
    starts := starts.push st'
    i := i + 1
    count := count + 1
  return ({ c with provFrom := w0, provSpans := spans, provStarts := starts, provGen := gen,
                   provLex := lexKey }, count)

end Ideil.Lang.MathScan
