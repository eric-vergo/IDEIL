/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Lang.Lang
import Ideil.Lang.Scan
import Ideil.Core.LineDiff

/-!
# Math spans in comments, Markdown and Verso text

This module finds the TeX formulas that an editor line shows as rendered math (the inline math
preview, `docs/design/math-renderer.md`). It is pure and has no `Lean.*` import.

* **Lean** files: the module looks only in the `comment` and `docComment` spans of the lexer (line
  comments, block comments, docstrings, module docs). It never looks in strings or code. The
  delimiters are `$…$`, `$$…$$`, `\(…\)`, `\[…\]` and the Verso roles `` $`…` `` and `` $$`…` ``.
  Markdown code spans (backticks) and fenced blocks in a comment hold no math.
* **Markdown** files: the module looks outside code spans and fences (the `string` spans of
  `MarkdownLex`). The delimiters are `$…$`, `$$…$$`, `\(…\)` and `\[…\]`. A blank line ends an open
  display block.
* **Verso** text: the lines of a Lean file after its `#doc … =>` line. The delimiters are only the
  roles `` $`…` `` and `` $$`…` `` (a plain `$` is text there). The module looks outside code spans,
  fences and `%%%` blocks.

`\$` is an escape. A delimiter that does not close makes no span. Inline forms stay on one line.
Display forms (`$$`, `\[`, `` $$` ``) can continue over more than one line (the `MState` carries the
open block). Columns are codepoints. `start` and `stop` include the delimiters. `srcStart` and
`srcStop` cover the TeX body. For a span on more than one line, `srcStart` is on `line` and
`srcStop` is on `stopLine`.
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

/-- True if the delimiter is display math (a block below the line). -/
def Delim.display : Delim → Bool
  | .dollar2 | .bracket | .versoDisplay => true
  | _ => false

/-- One formula. -/
structure MathSpan where
  /-- First line of the span. -/
  line : Nat
  /-- Column of the first delimiter character, on `line` (0-based codepoints). -/
  start : Nat
  /-- The column directly after the last delimiter character, on `stopLine` (exclusive). -/
  stop : Nat
  /-- Column where the TeX body starts, on `line`. -/
  srcStart : Nat
  /-- The column directly after the TeX body, on `stopLine` (exclusive). -/
  srcStop : Nat
  /-- True if the span is display math (a block below the line), as `Delim.display` tells. -/
  display : Bool
  /-- The TeX body (lines joined with `\n`). -/
  tex : String
  /-- The delimiter the span was written with. -/
  delim : Delim
  /-- The last line of the span (`line`, unless a display block continues over more than one line).
  -/
  stopLine : Nat
deriving BEq, Repr, Inhabited

/-- True if the span is on one line. -/
def MathSpan.singleLine (sp : MathSpan) : Bool := sp.line == sp.stopLine

/-- What kind of text a document holds for the scanner. -/
inductive DocLang where
  /-- Lean source: comments, and Verso text after a `#doc … =>` line. -/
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

/-- A display block that opened on an earlier line and did not close yet. -/
structure OpenBlock where
  /-- The delimiter that opened it. -/
  delim : Delim
  /-- Backticks of a Verso role (0 otherwise). -/
  ticks : Nat := 0
  /-- The line it was opened on. -/
  line : Nat
  /-- The column of the opening delimiter, on `line`. -/
  start : Nat
  /-- Column where the TeX body starts, on `line`. -/
  srcStart : Nat
  /-- The TeX body collected so far (lines joined with `\n`). -/
  tex : String
deriving BEq, Repr, Inhabited

/-- The scanner state at the start of a line. -/
structure MState where
  /-- The display block that is still open at the start of the line, if there is one. -/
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

/-- The delimiters that a region permits. -/
structure Rules where
  /-- True if `$…$`, `$$…$$`, `\(…\)` and `\[…\]` are math. -/
  dollar : Bool
  /-- True if Verso's roles `` $`…` `` and `` $$`…` `` are math. -/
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

/-- Scans the region `[a, b)` of line `ln` (characters `cs`) with `open?` carried in. The result has
three parts:

* the spans found;
* the block that is still open at `b`;
* a flag that is true if `b` is in a formula that the user types now.

The flag is true when the earliest construct that is not closed at `b` is a formula. If that
construct is a code span (a run of backticks without a match), the flag is false. Such a formula is
an inline opener `$`, `\(` or `` $` `` with no closer, or a display block. -/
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

/-- `scanRegionT` without the flag for typed text. -/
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

/-- True if the line closes the fence `(c, k)`: it has only blanks around a run of `k` or more of
`c`. -/
private def closesFence (cs : Array Char) (from_ : Nat) (f : Char × Nat) : Bool :=
  let i := skipWs cs from_
  let k := runLen cs i f.1
  k ≥ f.2 && skipWs cs (i + k) == cs.size

/-- True if `line` is the `#doc (…) "…" =>` line that starts Verso text. -/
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

/-- The comment regions of a Lean line: maximal runs of comment spans that are next to each other.
-/
private def commentRegions (spans : Array Lex.Span) : Array (Nat × Nat) := Id.run do
  let mut out : Array (Nat × Nat) := #[]
  for s in spans do
    if s.kind == .comment || s.kind == .docComment then
      match out.back? with
      | some (a, b) =>
        if b == s.start then out := out.pop.push (a, s.stop) else out := out.push (s.start, s.stop)
      | none => out := out.push (s.start, s.stop)
  return out

/-- The column where the text of a comment region starts (after the opening dashes of the comment).
-/
private def bodyStart (cs : Array Char) (a : Nat) : Nat :=
  if matchAt cs a "/--" || matchAt cs a "/-!" then a + 3
  else if matchAt cs a "/-" || matchAt cs a "--" then a + 2 else a

/-- A Lean line. The function finds the comment regions. A block comment carries an open block and a
fence to the next line, but a line comment does not. The `#doc` line changes the mode to Verso text.
-/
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

/-- A Markdown line: all of the line except code (`string` spans). A blank line ends an open block.
-/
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

/-- Scans line `ln` (text `text`) of a document of kind `k`. The line starts in the math state `st`
and the editor scanner state `lexSt`. The result is the spans that end on this line and the state of
the next line. A line that is too long to tokenize (`Ideil.Core.Text.tooLongToLex`) holds no span
and keeps the state. -/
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

/-- The spans of all lines (each span is in the array of its `stopLine`). `lex` gives the start
state of the Lean lexer for each line (`Lex.LexCache.build lines` when it is not given). This
function lexes Markdown itself. -/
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

/-! ## Typed text in a formula -/

/-- True if the end of `cs` is in a formula. `cs` is the text of a line up to and with the text that
the user types. The formula is one of these:

* an inline opener with no closer yet;
* a display block that is still open (opened on this line or carried in by `st`).

The formula must be in a part of the line that holds math. That is a comment region of a Lean line,
Markdown outside code, or Verso text outside code, fences and metadata. -/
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

/-- True if text typed at column `col` of line `ln` goes into a formula. In that case, a typed `\`
is TeX, not a Unicode abbreviation. The line has the text `text` and the start states `lexSt` and
`st`. The text goes into a formula in these cases:

* it is in a span of the line;
* it is after an opener of a delimiter that does not close before `col`. This is the formula that
  the user types, on one line or on the inner lines of an open display block.

With `typed := "\\("` (or `"\\["`), the function tells if that opener starts a formula at this
place. The result is always false on a line that is too long to tokenize
(`Ideil.Core.Text.tooLongToLex`), because such a line holds no formula. -/
def inMathAt (k : DocLang) (lexSt : Scan.LineState) (st : MState) (ln : Nat) (text : String)
    (col : Nat) (typed : String := "\\") : Bool :=
  if k == .none || Ideil.Core.Text.tooLongToLex text then false else
  let pre := (chars text).extract 0 col ++ chars typed
  tailOpen k lexSt st ln pre (String.ofList pre.toList) ||
  (scanLine k lexSt st ln text).1.any fun sp =>
    (sp.line != ln || sp.srcStart ≤ col) && col ≤ sp.srcStop

/-! ## The per-document cache -/

/-- The spans of lines `[0, valid)`, and the scanner state at the start of each of lines
`[0, valid]`. This is `EditorDoc.math`, which `State.prepareFrame` fills from the lexer states of
the highlight cache. -/
structure Cache where
  /-- The document kind the cache was built for. -/
  kind : DocLang := .none
  /-- The highlight cache's `gen` the spans were computed for. -/
  gen : Nat := 0
  /-- The lines the spans describe. -/
  snap : Array String := #[]
  /-- The spans of each scanned line, with the index of the line they end on. The entries from
  `valid` on are from an earlier text. The cache keeps them, so that a scan writes only the entries
  that change. -/
  spans : Array (Array MathSpan) := #[]
  /-- The scanner state at the start of each scanned line, plus the next one (exact up to
  `valid`, as `spans`). -/
  starts : Array MState := #[{}]
  /-- Lines `[0, valid)` have their spans in `spans` and their start states in `starts`. -/
  valid : Nat := 0
  /-- The scanned lines on which display math ends, in ascending order. The scrollbar of the editor
  and its row arithmetic add up the block rows of these lines, and do not go through each line. -/
  display : Array Nat := #[]
  /-- The guessed window's first line (`provSpans[i]` holds line `provFrom + i`'s spans). -/
  provFrom : Nat := 0
  /-- The guessed window. It holds the spans of lines `[provFrom, provFrom + provSpans.size)`,
  scanned for the text of `provGen` from a guessed state at `provFrom` (`Cache.view`). A frame shows
  these lines past `valid` until the exact scan gets to them. -/
  provSpans : Array (Array MathSpan) := #[]
  /-- The scanner state at the start of each line of the window, plus the next one. -/
  provStarts : Array MState := #[]
  /-- The highlight generation that the window was scanned for. The window is used only when `gen`
  is that generation. -/
  provGen : Nat := 0
  /-- The input of the lexer states that the window was scanned with (`lexKey` of `Cache.view`). The
  window is extended only when this input does not change. -/
  provLex : Nat × Nat := (0, 0)
deriving Inhabited

/-- The spans that end on line `l`. These are the exact spans of a scanned line. If the line is not
scanned, they are the spans of the guessed window when it covers the line. If not, there are none.
-/
def Cache.on (c : Cache) (l : Nat) : Array MathSpan :=
  if l < c.valid then c.spans.getD l #[]
  else if c.provGen == c.gen && c.provFrom ≤ l then c.provSpans.getD (l - c.provFrom) #[]
  else #[]

/-- The scanner state at the start of line `l`. It is exact up to `valid`. After that, it is the
state of the guessed window when the window covers the line. If not, it is the first state of the
document. -/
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

/-- `xs` with `x` at index `i` (pushed at its end when `i = xs.size`). The function writes only when
the entry there is different. In the GUI, the arrays of the cache are shared with earlier states, so
a write copies the whole array. A keystroke usually does not change the spans of a line or its end
state. -/
@[inline] def setIfChanged {α : Type} [BEq α] (xs : Array α) (i : Nat) (x : α) : Array α :=
  if h : i < xs.size then (if xs[i] == x then xs else xs.set i x) else xs.push x

/-- Brings the cache to `lines` (highlight generation `gen`) and scans up to line `upTo`.
`lexStart l` is the start state of the editor scanner for line `l` (exact up to `upTo`). `diff?`,
when it is given, is the change from the lines of the cache to `lines` (`HighlightCache.diffSince`
of its `gen`). Thus, the function knows the first changed line and does not compare the lines before
it. -/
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

/-- The spans for the lines `[first, stop)` of `lines` (highlight generation `gen`, after `ensure`).
If all of these lines are scanned, the function has nothing to do. If not, it makes the guessed
window cover the lines past `valid`:

* The window can be for this text, start above the lines, and end at most `lookback` lines above
  them. Then the function extends it from its last state.
* If not, it scans a new window from `lookback` lines above the lines, but not above `lo`. `lo` is
  the first line whose lexer state `lexStart` knows past its exact states. The scan starts from the
  exact state at `valid` when the window starts there. If not, it starts from the first state of the
  document, with the Verso flag of the last exact state.

`lexKey` names the guesses that `lexStart` gives past its exact states (the `valid` and the window
start of the highlight cache). The function scans a window again if it was scanned with different
guesses. Thus, the spans shown always agree with the colors shown. The function returns the scanned
lines with the cache. -/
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
