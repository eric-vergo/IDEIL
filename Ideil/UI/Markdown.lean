/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Lang.MarkdownLex
import Ideil.Lang.Lex
import Ideil.UI.Infoview
import Ideil.UI.Theme
import Ideil.Lang.MathScan
import Ideil.Lang.TexUnicode
import Ideil.Core.Hex
import Ideil.Core.Text

/-!
# Markdown rendering

Pure. `parse` turns the lines of a Markdown file into `Block`s. It knows these blocks:

* ATX and setext headings;
* paragraphs;
* fenced and indented code;
* bullet and ordered lists, with nested lists;
* block quotes and rules;
* GFM tables;
* a paragraph that is a lone image.

`parse` skips HTML comments. The inline Markdown of a block is `MarkdownLex.inlines`, the tokenizer
of the highlighter, which also removes backslash escapes.

`render` lays out the blocks as `Infoview.Line`s. These are the collapsible lines of the infoview,
so `Infoview.layoutLines` wraps them and gives the toggles and link spans of each row:

* Headings are `▾ ` or `▸ ` and the text in `mdHeading`, with `toggle := some (.mdHeading i)` (`i`
  is the block index). A folded heading (`collapsed`) hides the blocks up to the next heading of the
  same or a higher level.
* Paragraphs wrap at spaces, with no continuation indent.
* Lists use `  • ` or `  1. ` (nested lists use `◦` and `▪`), with the marker width as continuation
  indent.
* Quotes are `│ ` in `mdQuote`. A rule is a row of `─` in `mdRule`.
* Fenced `lean` code goes through `Lex.scanLine` and `th.token`, and other code is `dim`. Both are
  indented by 2 cells.
* Tables are aligned with `│` borders and a bold header.
* Inline, code spans are in `mdCode`, and there are `**bold**` and `*em*` (`mdEmph`: italic and its
  color). Links are in `mdLink`, with a `spans` entry `kind := "link", name? := some url`.
* Images show as `[image: alt]`. HTML tags are removed (`<img alt=…>` shows `[image: alt]`), and
  entities are decoded.

Math: with a `MathLook` (the math preview is on), `MathScan` finds the formulas outside code spans
and fences. These formulas are taken out before the parse, and one private-use character replaces
each formula (`markMath`). Each formula then comes back as a `MathInl`:

* A drawn formula is that many no-break spaces with a `math` span. The span has the key, and the GUI
  lays the formula over the spaces. The formula also has the places where it can break
  (`Infoview.Line.breaks`).
* A rejected formula is its source in the error color, underlined.
* Any other formula is its Unicode approximation (`TexUnicode.approx`).

A paragraph that is one display formula is a block of the rows of the formula (`mathBlock`).

One blank row separates two blocks. `renderPlain` is the text of the wrapped rows, for tests, the
buffer of the preview tab and the hover box.

## References

* `docs/design/workspace-and-files.md`: the Markdown preview.
* `docs/design/math-renderer.md`: the math renderer.
-/

namespace Ideil.UI.Markdown

open Ideil.Term Ideil.Lang
open Ideil.Lang.MarkdownLex (Inline)

/-- A block of a Markdown document. -/
inductive Block where
  /-- A heading of `level` 1 … 6. -/
  | heading (level : Nat) (inl : Array Inline)
  /-- A paragraph. -/
  | para (inl : Array Inline)
  /-- A fenced or indented code block. `info` is the first word of the fence (`lean`), or `""` if
  there is no word. -/
  | code (info : String) (lines : Array String)
  /-- A list. `items` holds (nesting level, inlines) for each item. -/
  | list (ordered : Bool) (start : Nat) (items : Array (Nat × Array Inline))
  /-- A block quote: its paragraphs. -/
  | quote (paras : Array (Array Inline))
  /-- A horizontal rule. -/
  | rule
  /-- A GFM table: the header cells, the alignment of each column (`l`, `c`, `r` or ` `) and the
  rows. -/
  | table (header : Array (Array Inline)) (aligns : Array Char)
      (rows : Array (Array (Array Inline)))
  /-- A paragraph that is a lone image. -/
  | image (alt url : String)
deriving Repr, BEq, Inhabited

/-! ### Entities -/

private def entity? (name : String) : Option String :=
  match name with
  | "amp" => some "&" | "lt" => some "<" | "gt" => some ">" | "quot" => some "\""
  | "apos" => some "'" | "nbsp" => some " " | "mdash" => some "—" | "ndash" => some "–"
  | "hellip" => some "…" | "copy" => some "©" | "rarr" => some "→" | "larr" => some "←"
  | _ =>
    match name.toList with
    | '#' :: 'x' :: ds | '#' :: 'X' :: ds =>
      if ds.isEmpty || ds.length > 6 then none else
      (ds.foldlM (fun acc c => (Ideil.Core.Hex.hexVal? c).map (acc * 16 + ·)) 0).bind fun n =>
        if n == 0 || n > 0x10FFFF then none else some (String.singleton (Char.ofNat n))
    | '#' :: ds =>
      if ds.isEmpty || ds.length > 7 || !ds.all Char.isDigit then none else
      let n := (String.ofList ds).toNat!
      if n == 0 || n > 0x10FFFF then none else some (String.singleton (Char.ofNat n))
    | _ => none

/-- Decodes `&amp;`, `&lt;`, `&gt;`, `&quot;`, `&apos;`, `&nbsp;` (and some more), `&#NN;` and
`&#xHH;`. All other text stays as written. -/
def decodeEntities (s : String) : String := Id.run do
  if !s.contains '&' then return s
  let cs := s.toList.toArray
  let mut out := ""
  let mut i := 0
  while i < cs.size do
    let c := cs[i]!
    if c == '&' then
      let mut j := i + 1
      while j < cs.size && j < i + 10 && cs[j]! != ';' && cs[j]! != '&' &&
          cs[j]! != ' ' do j := j + 1
      if j < cs.size && cs[j]! == ';' then
        if let some r := entity? (String.ofList (cs.extract (i + 1) j).toList) then
          out := out ++ r
          i := j + 1
          continue
    out := out.push c
    i := i + 1
  return out

/-! ### Block parser -/

private def leadSpaces (l : String) : Nat :=
  (l.toList.takeWhile (· == ' ')).length + 4 * (l.toList.takeWhile (· == '\t')).length

private def isBlank (l : String) : Bool := l.toList.all fun c => c == ' ' || c == '\t'

private def trimS (l : String) : String := l.trimAscii.toString

/-- A `#`…`######` heading: (level, text without the closing `#` characters). -/
private def atx? (l : String) : Option (Nat × String) :=
  if leadSpaces l ≥ 4 then none else
  let t := l.toList.dropWhile (fun c => c == ' ' || c == '\t')
  let n := (t.takeWhile (· == '#')).length
  if n == 0 || n > 6 then none else
  match t.drop n with
  | [] => some (n, "")
  | c :: rest =>
    if c != ' ' && c != '\t' then none else
    let r := trimS (String.ofList rest)
    let r' := String.ofList (r.toList.reverse.dropWhile (· == '#')).reverse
    some (n, if r'.isEmpty || r'.endsWith " " then trimS r' else r)

/-- A fence opener: (marker, run length, info string). -/
private def fence? (l : String) : Option (Char × Nat × String) :=
  if leadSpaces l ≥ 4 then none else
  let t := l.toList.dropWhile (· == ' ')
  match t with
  | c :: _ =>
    if c != '`' && c != '~' then none else
    let k := (t.takeWhile (· == c)).length
    if k < 3 then none else some (c, k, trimS (String.ofList (t.drop k)))
  | [] => none

private def closesFence (l : String) (c : Char) (k : Nat) : Bool :=
  let t := (trimS l).toList
  !t.isEmpty && t.all (· == c) && t.length ≥ k

/-- True if `l` is a rule line: `---`, `***`, `___` (spaces allowed). -/
private def isRuleLine (l : String) : Bool :=
  if leadSpaces l ≥ 4 then false else
  let t := (l.toList.filter (fun c => c != ' ' && c != '\t'))
  match t with
  | c :: _ => (c == '-' || c == '*' || c == '_') && t.length ≥ 3 && t.all (· == c)
  | [] => false

/-- A list item: (indent, ordered, number, text after the marker). -/
private def listItem? (l : String) : Option (Nat × Bool × Nat × String) :=
  let lead := leadSpaces l
  let t := l.toList.dropWhile (fun c => c == ' ' || c == '\t')
  match t with
  | c :: rest =>
    if (c == '-' || c == '*' || c == '+') &&
        (rest.isEmpty || rest.head! == ' ' || rest.head! == '\t') then
      some (lead, false, 0, trimS (String.ofList rest))
    else
      let ds := t.takeWhile Char.isDigit
      let after := t.drop ds.length
      match after with
      | d :: rest' =>
        if !ds.isEmpty && ds.length ≤ 9 && (d == '.' || d == ')') &&
            (rest'.isEmpty || rest'.head! == ' ' || rest'.head! == '\t') then
          some (lead, true, (String.ofList ds).toNat!, trimS (String.ofList rest'))
        else none
      | [] => none
  | [] => none

/-- The marker kind of a list item line: the bullet, or the delimiter after the number. -/
private def markerKind (l : String) : Char :=
  let t := l.toList.dropWhile (fun c => c == ' ' || c == '\t')
  match t with
  | c :: _ => if c.isDigit then ((t.dropWhile Char.isDigit).headD '.') else c
  | [] => ' '

/-- True if `l` is a GFM table delimiter row (`| --- | :-: |`). -/
private def isDelimRow (l : String) : Bool :=
  let t := trimS l
  t.contains '|' && t.contains '-' && t.toList.all fun c =>
    c == '|' || c == ':' || c == '-' || c == ' ' || c == '\t'

/-- The cells of a table row (outer pipes dropped, `\|` kept as a pipe). -/
private def splitRow (l : String) : Array String := Id.run do
  let t := (trimS l).toList
  let t := if t.head? == some '|' then t.drop 1 else t
  let t := if t.getLast? == some '|' && !(t.length ≥ 2 && t[t.length - 2]! == '\\') then
    t.dropLast else t
  let mut cells : Array String := #[]
  let mut cur : List Char := []
  let mut prev := ' '
  let mut code := false
  for c in t do
    if c == '`' then code := !code
    if c == '|' && !code then
      if prev == '\\' then cur := '|' :: cur.drop 1
      else
        cells := cells.push (trimS (String.ofList cur.reverse))
        cur := []
    else cur := c :: cur
    prev := c
  return cells.push (trimS (String.ofList cur.reverse))

private def alignOf (cell : String) : Char :=
  let t := trimS cell
  let l := t.startsWith ":"
  let r := t.endsWith ":"
  if l && r then 'c' else if r then 'r' else if l then 'l' else ' '

/-- The lines of a paragraph as a block (a lone image is an `image` block). -/
private def paraBlock (ls : Array String) : Block :=
  let text := " ".intercalate (ls.map trimS).toList
  match MarkdownLex.inlines text with
  | #[.image alt url] => .image alt url
  | inl => .para inl

/-- The lines of a Markdown file as blocks. -/
def parse (lines : Array String) : Array Block := Id.run do
  let lines := lines.map fun l => if l.endsWith "\r" then String.ofList l.toList.dropLast else l
  let n := lines.size
  let mut out : Array Block := #[]
  let mut para : Array String := #[]
  let mut i := 0
  while i < n do
    let l := lines[i]!
    if isBlank l then
      if !para.isEmpty then out := out.push (paraBlock para); para := #[]
      i := i + 1; continue
    -- HTML comments
    if para.isEmpty && (trimS l).startsWith "<!--" then
      let mut j := i
      while j < n && ((lines[j]!).splitOn "-->").length < 2 do j := j + 1
      i := j + 1; continue
    -- fenced code
    if let some (c, k, info) := fence? l then
      if !para.isEmpty then out := out.push (paraBlock para); para := #[]
      let ind := leadSpaces l
      let mut body : Array String := #[]
      let mut j := i + 1
      while j < n && !closesFence lines[j]! c k do
        let x := lines[j]!
        body := body.push (String.ofList (x.toList.drop (min ind (leadSpaces x))))
        j := j + 1
      out := out.push (.code ((info.splitOn " ").headD "") body)
      i := j + 1; continue
    if let some (lv, t) := atx? l then
      if !para.isEmpty then out := out.push (paraBlock para); para := #[]
      out := out.push (.heading lv (MarkdownLex.inlines t))
      i := i + 1; continue
    -- setext headings
    let t := trimS l
    if !para.isEmpty && leadSpaces l < 4 && !t.isEmpty &&
        (t.toList.all (· == '=') || t.toList.all (· == '-')) then
      let lv := if t.startsWith "=" then 1 else 2
      out := out.push (.heading lv (MarkdownLex.inlines (" ".intercalate (para.map trimS).toList)))
      para := #[]
      i := i + 1; continue
    if isRuleLine l then
      if !para.isEmpty then out := out.push (paraBlock para); para := #[]
      out := out.push .rule
      i := i + 1; continue
    -- block quote
    if t.startsWith ">" && leadSpaces l < 4 then
      if !para.isEmpty then out := out.push (paraBlock para); para := #[]
      let mut paras : Array (Array Inline) := #[]
      let mut cur : Array String := #[]
      let mut j := i
      while j < n && (trimS lines[j]!).startsWith ">" do
        let x := (trimS lines[j]!).toList.drop 1
        let x := String.ofList (if x.head? == some ' ' then x.drop 1 else x)
        if isBlank x then
          if !cur.isEmpty then
            paras := paras.push (MarkdownLex.inlines (" ".intercalate (cur.map trimS).toList));
            cur := #[]
        else cur := cur.push x
        j := j + 1
      if !cur.isEmpty then
        paras := paras.push (MarkdownLex.inlines (" ".intercalate (cur.map trimS).toList))
      out := out.push (.quote paras)
      i := j; continue
    -- lists
    if let some (lead0, ord, num, _) := listItem? l then
      if !para.isEmpty then out := out.push (paraBlock para); para := #[]
      let mut items : Array (Nat × String) := #[]
      let mut stack : Array Nat := #[]
      let mut j := i
      let mut prevBlank := false
      while j < n do
        let x := lines[j]!
        if isBlank x then
          -- a blank line continues the list when an item or an indented line follows
          let mut k := j + 1
          while k < n && isBlank lines[k]! do k := k + 1
          let sameKind := k < n && (leadSpaces lines[k]! > lead0 + 1 ||
            markerKind lines[k]! == markerKind l)
          if k < n && sameKind && ((listItem? lines[k]!).isSome &&
              leadSpaces lines[k]! ≥ lead0 || leadSpaces lines[k]! > lead0 + 1) then
            j := k; prevBlank := true; continue
          break
        if let some (lead, _, _, text) := listItem? x then
          if isRuleLine x then break
          if lead < lead0 || (lead ≤ lead0 + 1 && markerKind x != markerKind l) then break
          while stack.size > 0 && stack.back! > lead do stack := stack.pop
          if stack.isEmpty || stack.back! < lead then stack := stack.push lead
          let text := if text.startsWith "[ ] " then "☐ " ++ String.ofList (text.toList.drop 4)
            else if text.startsWith "[x] " || text.startsWith "[X] " then
              "☑ " ++ String.ofList (text.toList.drop 4)
            else text
          items := items.push (stack.size - 1, text)
          j := j + 1; prevBlank := false; continue
        -- continuation: indented, or a lazy line right after an item line
        if (leadSpaces x > lead0 || !prevBlank) && (atx? x).isNone && (fence? x).isNone &&
            !(trimS x).startsWith ">" && !items.isEmpty then
          let (lv, t0) := items.back!
          items := items.pop.push (lv, t0 ++ " " ++ trimS x)
          j := j + 1; continue
        break
      out := out.push (.list ord num (items.map fun (lv, t) => (lv, MarkdownLex.inlines t)))
      i := j; continue
    -- tables
    if t.contains '|' && i + 1 < n && isDelimRow lines[i + 1]! then
      if !para.isEmpty then out := out.push (paraBlock para); para := #[]
      let header := splitRow l
      let aligns := (splitRow lines[i + 1]!).map alignOf
      let mut rows : Array (Array (Array Inline)) := #[]
      let mut j := i + 2
      while j < n && !isBlank lines[j]! && (lines[j]!).contains '|' do
        rows := rows.push ((splitRow lines[j]!).map MarkdownLex.inlines)
        j := j + 1
      out := out.push (.table (header.map MarkdownLex.inlines) aligns rows)
      i := j; continue
    -- indented code
    if para.isEmpty && leadSpaces l ≥ 4 then
      let mut body : Array String := #[]
      let mut j := i
      while j < n && (leadSpaces lines[j]! ≥ 4 || isBlank lines[j]!) do
        body := body.push (String.ofList ((lines[j]!).toList.drop 4))
        j := j + 1
      while !body.isEmpty && isBlank body.back! do body := body.pop
      out := out.push (.code "" body)
      i := j; continue
    para := para.push l
    i := i + 1
  if !para.isEmpty then out := out.push (paraBlock para)
  return out

/-! ### Math -/

/-- How the GUI draws a formula (`Infoview.MathAns`): its key, cells and rows, or the message of the
renderer. -/
abbrev MathLook := Infoview.MathLook

/-- One formula taken out of the text: its TeX, display or inline, its source with its delimiters,
and how the GUI draws it. -/
structure MathInl where
  /-- The TeX source, without delimiters. -/
  tex : String
  /-- True if the math is display math, false if it is inline math. -/
  display : Bool
  /-- The source as written, delimiters included (a rejected formula shows it). -/
  src : String := ""
  /-- How the GUI draws it (`pending`: not drawn, its approximation shows). -/
  ans : Infoview.MathAns := .pending
deriving Inhabited

/-- The first private-use code point, which marks formula 0. Formula `i` is `U+E000 + i`. -/
def mathMark0 : Nat := 0xE000

/-- Formula `i` of a marked line. -/
def mathIdx? (c : Char) : Option Nat :=
  if mathMark0 ≤ c.toNat && c.toNat < 0xF8FF then some (c.toNat - mathMark0) else none

/-- The formulas of a Markdown text (`MathScan`, outside code), in order. -/
def formulas (lines : Array String) : Array Ideil.Lang.MathScan.MathSpan :=
  (Ideil.Lang.MathScan.scanLines .markdown lines).flatten.qsort fun a b =>
    a.line < b.line || (a.line == b.line && a.start < b.start)

/-- The source of formula `sp` in `lines` as written, delimiters included. The lines that the
formula spans are joined by spaces. -/
def sourceOf (lines : Array String) (sp : Ideil.Lang.MathScan.MathSpan) : String :=
  let cs (i : Nat) : Array Char := (lines.getD i "").toList.toArray
  if sp.stopLine == sp.line then String.ofList ((cs sp.line).extract sp.start sp.stop).toList
  else
    let first := String.ofList ((cs sp.line).extract sp.start (cs sp.line).size).toList
    let mid := (List.range (sp.stopLine - sp.line - 1)).map fun k => lines.getD (sp.line + 1 + k) ""
    let last := String.ofList ((cs sp.stopLine).extract 0 sp.stop).toList
    " ".intercalate (first :: mid ++ [last])

/-- `lines`, with the mark `U+E000 + i` in place of formula `i` of `fs`. A formula over more than
one line joins the lines: its first line keeps the text after its end. -/
def markMath (lines : Array String) (fs : Array Ideil.Lang.MathScan.MathSpan) :
    Array String := Id.run do
  let mut out : Array String := #[]
  let mut k := 0
  let mut i := 0
  let mut acc := ""
  let mut col := 0
  while i < lines.size do
    let cs := lines[i]!.toList.toArray
    if h : k < fs.size then
      let sp := fs[k]
      if sp.line == i && sp.start ≥ col && k + mathMark0 < 0xF8FF then
        acc := acc ++ String.ofList (cs.extract col sp.start).toList |>.push
          (Char.ofNat (mathMark0 + k))
        k := k + 1
        if sp.stopLine == i then col := sp.stop
        else
          i := sp.stopLine
          col := sp.stop
        continue
      else if sp.line == i && sp.start < col then
        k := k + 1
        continue
    out := out.push (acc ++ String.ofList (cs.extract col cs.size).toList)
    acc := ""
    col := 0
    i := i + 1
  return out

/-! ### Inline rendering -/

/-- Styled segments and link spans of a line under construction (`off`: codepoints so far). -/
structure LB where
  /-- The styled text segments, left to right. -/
  segs : Array (String × Style) := #[]
  /-- The link and math spans: (start, end, target), codepoint offsets in the line. -/
  spans : Array (Nat × Nat × SpanRef) := #[]
  /-- The codepoints so far. -/
  off : Nat := 0
  /-- The places inside formula spans before which a formula can break (`Infoview.Line.breaks`). -/
  breaks : Array Nat := #[]
deriving Inhabited

/-- `b` with text `t` in style `st` appended. -/
def LB.add (b : LB) (t : String) (st : Style) : LB :=
  if t.isEmpty then b else { b with segs := b.segs.push (t, st), off := b.off + t.length }

/-- The text of the segments. -/
def LB.text (b : LB) : String := String.join (b.segs.map (·.1)).toList

/-- `alt="…"` of an `<img …>` tag. -/
private def imgAlt? (h : String) : Option String :=
  if !(h.toLower.startsWith "<img") then none else
  match h.splitOn "alt=\"" with
  | _ :: rest :: _ => some ((rest.splitOn "\"").headD "")
  | _ => some ""

/-- Formula `m` inline. These are the cases:

* A drawn formula: its cells as no-break spaces under a `math` span, with the places where it can
  break.
* A rejected formula: its source in the color of `fail`, underlined.
* Any other formula: its approximation. -/
def LB.math (b : LB) (m : MathInl) (base fail : Style) : LB :=
  match m.ans with
  | .drawn key n _ br =>
    let a := b.off
    let b' := b.add (Infoview.mathCells n) base
    let ref : SpanRef :=
      { goal := 0, part := default, line := 0, col := 0, kind := "math", name? := some key }
    { b' with spans := b'.spans.push (a, b'.off, ref),
              breaks := b'.breaks ++ Infoview.mathBreaksAt a n br }
  | .failed _ => b.add m.src { base with fg := fail.fg, underline := true }
  | .pending => b.add (Ideil.Lang.TexUnicode.approx m.tex) { base with italic := false }

/-- Text that can hold formula marks (`markMath`). The source of a rejected formula is in the color
of `fail`, underlined. -/
def LB.textMath (b : LB) (s : String) (base : Style) (fm : Array MathInl) (fail : Style := {}) :
    LB := Id.run do
  if fm.isEmpty || !s.any (mathIdx? · |>.isSome) then return b.add (decodeEntities s) base
  let mut b := b
  let mut run := ""
  for c in s.toList do
    match mathIdx? c >>= (fm[·]?) with
    | some m =>
      b := b.add (decodeEntities run) base
      run := ""
      b := b.math m base fail
    | none => run := run.push c
  return b.add (decodeEntities run) base

/-- Appends the inlines `xs` on `base`. The link spans use the block index `blk`, and `fm` holds the
formulas that the marks stand for. -/
partial def LB.inl (b : LB) (th : Theme) (base : Style) (blk : Nat) (xs : Array Inline)
    (fm : Array MathInl := #[]) : LB :=
  xs.foldl (init := b) fun b x =>
    match x with
    | .text s => b.textMath s base fm (Infoview.mathFailStyle th)
    | .code s =>
      b.add s { th.mdCode with bold := th.mdCode.bold || base.bold, underline := base.underline }
    | .bold s => b.inl th { base with bold := true } blk (MarkdownLex.inlines s) fm
    | .em s =>
      b.inl th { base with fg := if th.mdEmph.fg == .default then base.fg else th.mdEmph.fg,
                           italic := true }
        blk (MarkdownLex.inlines s) fm
    | .link t u =>
      let a := b.off
      let b' := b.inl th { th.mdLink with bold := base.bold || th.mdLink.bold } blk
        (MarkdownLex.inlines t) fm
      let b' := if b'.off == a then b'.add u { th.mdLink with bold := base.bold } else b'
      { b' with spans := b'.spans.push (a, b'.off,
          { goal := 0, part := default, line := blk, col := 0, kind := "link", name? := some u }) }
    | .image alt _ =>
      b.add s!"[image: {decodeEntities alt}]" { th.dim with underline := base.underline }
    | .html h =>
      match imgAlt? h with
      | some alt => b.add s!"[image: {decodeEntities alt}]" th.dim
      | none => if h.toLower.startsWith "<br" then b.add " " base else b

/-- The plain text of inlines (heading anchors). -/
def plainOf (xs : Array Inline) : String := (LB.inl {} {} {} 0 xs).text

/-- GitHub's heading anchor: lower case, spaces to `-`, punctuation other than `-`/`_` dropped. -/
def slug (t : String) : String :=
  String.ofList (t.toLower.toList.filterMap fun c =>
    if c == ' ' then some '-' else
      if c.isAlphanum || c == '-' || c == '_' || c.toNat > 127 then some c else none)

/-! ### Block rendering -/

private def lineOf (b : LB) (indent : Nat := 0) (toggle : Option Infoview.Toggle := none) :
    Infoview.Line :=
  { segs := if b.segs.isEmpty then #[("", {})] else b.segs, indent, toggle, spans := b.spans,
    breaks := b.breaks }

private def blank : Infoview.Line := { segs := #[("", {})], indent := 0 }

/-- A code line through the Lean lexer: (segments, next state). -/
def leanSegs (th : Theme) (st : Lex.State) (line : String) : Array (String × Style) × Lex.State :=
  let (sp, st') := Lex.scanLine st line
  let cs := line.toList.toArray
  let segs := Id.run do
    let mut out : Array (String × Style) := #[]
    let mut run := ""
    let mut k : Lex.Kind := .text
    for h : j in [0:cs.size] do
      let k' := Lex.kindAt sp j
      if k' != k && !run.isEmpty then
        out := out.push (run, th.token k)
        run := ""
      k := k'
      run := run.push cs[j]
    if !run.isEmpty then out := out.push (run, th.token k)
    return out
  (segs, st')

private abbrev pad := Ideil.Core.Text.spaces

/-- The lines of block `b`, with block index `bi`. `folded` means that `b` is a collapsed heading.
-/
def blockLines (th : Theme) (width : Nat) (bi : Nat) (b : Block) (folded : Bool)
    (fm : Array MathInl := #[]) : Array Infoview.Line :=
  match b with
  | .heading _ inl =>
    let lb := (LB.add {} (if folded then "▸ " else "▾ ") th.mdHeading).inl th th.mdHeading bi inl fm
    #[lineOf lb 2 (some (.mdHeading bi))]
  | .para inl =>
    -- a paragraph that is one display formula: a block of its laid-out rows
    let lone : Option MathInl := match inl with
      | #[.text t] => match (t.trimAscii.toString.toList) with
        | [c] => (mathIdx? c >>= (fm[·]?)).filter (·.display)
        | _ => none
      | _ => none
    match lone with
    | some { ans := .drawn key n rows _, .. } =>
      let lb := (LB.add {} "  " {}).add (String.ofList (List.replicate n '\u00A0')) {}
      let ref : SpanRef :=
        { goal := 0, part := default, line := rows, col := 0, kind := "mathBlock",
          name? := some key }
      let lb := { lb with spans := #[(2, 2 + n, ref)] }
      #[lineOf lb] ++ (Array.replicate (rows - 1) blank)
    | some { ans := .failed _, src, .. } =>
      #[lineOf ((LB.add {} "  " {}).add src (Infoview.mathFailStyle th))]
    | some m => #[lineOf (LB.add {} ("  " ++ Ideil.Lang.TexUnicode.approx m.tex) {})]
    | none =>
    let lb := LB.inl {} th {} bi inl fm
    if lb.text.trimAscii.isEmpty then #[] else #[lineOf lb]
  | .image alt _ => #[lineOf (LB.add {} s!"[image: {decodeEntities alt}]" th.dim)]
  | .rule => #[lineOf (LB.add {} (String.ofList (List.replicate (max 8 width) '─')) th.mdRule)]
  | .code info ls =>
    let lang := info.toLower
    if lang == "lean" || lang == "lean4" then Id.run do
      let mut st := Lex.State.normal
      let mut out : Array Infoview.Line := #[]
      for x in ls do
        let (segs, st') := leanSegs th st x
        st := st'
        out := out.push { segs := #[("  ", {})] ++ segs, indent := 2 }
      return out
    else ls.map fun x => { segs := #[("  ", {}), (x, th.dim)], indent := 2 }
  | .list ordered start items => Id.run do
    let mut out : Array Infoview.Line := #[]
    let mut k := 0
    for (lv, inl) in items do
      let marker := if lv == 0 then (if ordered then s!"{start + k}. " else "• ")
        else if lv % 2 == 1 then "◦ " else "▪ "
      if lv == 0 then k := k + 1
      let lead := pad (2 + 2 * lv)
      let lb := ((LB.add {} lead {}).add marker {}).inl th {} bi inl fm
      out := out.push (lineOf lb (lead.length + marker.length))
    return out
  | .quote paras => Id.run do
    let mut out : Array Infoview.Line := #[]
    for p in paras do
      if !out.isEmpty then out := out.push (lineOf (LB.add {} "│" th.mdQuote))
      out := out.push (lineOf ((LB.add {} "│ " th.mdQuote).inl th th.mdQuote bi p fm) 2)
    return out
  | .table header aligns rows => Id.run do
    let ncols := rows.foldl (fun m r => max m r.size) header.size
    let cell (base : Style) (xs : Array Inline) : LB := LB.inl {} th base bi xs fm
    let hdr := (Array.range ncols).map fun c => cell { bold := true } (header.getD c #[])
    let body := rows.map fun r => (Array.range ncols).map fun c => cell {} (r.getD c #[])
    let w (b : LB) : Nat := Ideil.Term.listWidth b.text.toList
    let widths := (Array.range ncols).map fun c =>
      body.foldl (fun m r => max m (w r[c]!)) (w hdr[c]!)
    -- a table wider than the pane: the last column is not padded and has no closing border, so
    -- its cells wrap (continuation rows indented to the column) instead of the borders
    let total := widths.foldl (fun a x => a + x + 3) 1
    let wide := total > max 8 width
    let lastX := 2 + (widths.extract 0 (ncols - 1)).foldl (fun a x => a + x + 3) 0
    let row (cells : Array LB) : Infoview.Line := Id.run do
      let mut lb : LB := {}
      for c in [0:ncols] do
        lb := lb.add (if c == 0 then "│ " else " │ ") th.mdRule
        let x := cells[c]!
        let gap := if wide && c + 1 == ncols then 0 else widths[c]! - w x
        let (l, r) := match aligns.getD c ' ' with
          | 'r' => (gap, 0) | 'c' => (gap / 2, gap - gap / 2) | _ => (0, gap)
        lb := lb.add (pad l) {}
        lb := { lb with segs := lb.segs ++ x.segs, off := lb.off + x.off,
                        spans := lb.spans ++
                          x.spans.map fun (a, z, r) => (a + lb.off, z + lb.off, r),
                        breaks := lb.breaks ++ x.breaks.map (· + lb.off) }
        lb := lb.add (pad r) {}
      return if wide then lineOf lb lastX else lineOf (lb.add " │" th.mdRule)
    let sep := "├" ++
      "┼".intercalate (widths.map fun x => String.ofList (List.replicate (x + 2) '─')).toList ++
        "┤"
    let sep := if wide then String.ofList (sep.toList.take (max 8 width)) else sep
    return #[row hdr, lineOf (LB.add {} sep th.mdRule)] ++ body.map row

/-- The rendered logical lines of `text` (`collapsed`: the block indices of folded headings). -/
def render (text : String) (width : Nat) (th : Theme) (collapsed : Array Nat := #[])
    (look : Option MathLook := none) : Array Infoview.Line := Id.run do
  let lines := (text.splitOn "\n").toArray
  -- the formulas out of the text (marks), back as `MathInl`s
  let (lines, fm) := match look with
    | none => (lines, #[])
    | some f =>
      let fs := formulas lines
      (markMath lines fs, fs.map fun sp =>
        ({ tex := sp.tex, display := sp.display, src := sourceOf lines sp,
           ans := f sp.tex sp.display } : MathInl))
  let blocks := parse lines
  let mut out : Array Infoview.Line := #[]
  let mut hide : Option Nat := none
  for h : bi in [0:blocks.size] do
    let b := blocks[bi]
    if let .heading lv _ := b then
      if let some fl := hide then
        if lv ≤ fl then hide := none
    if hide.isSome then continue
    let folded := collapsed.contains bi
    let ls := blockLines th width bi b folded fm
    if ls.isEmpty then continue
    if !out.isEmpty then out := out.push blank
    out := out ++ ls
    if let .heading lv _ := b then
      if folded then hide := some lv
  return out

/-- The rows of `render` as text, with the blanks at the end of each row removed. -/
def renderPlain (text : String) (width : Nat) : Array String :=
  Infoview.rowStrings (Infoview.layoutLines (render text width {}) width).rows

/-- The block indices of the heading lines in `ls`. -/
def headingToggles (ls : Array Infoview.Line) : Array Nat :=
  ls.filterMap fun l => match l.toggle with | some (.mdHeading i) => some i | _ => none

/-- The logical line of each wrapped row of `ls` at `width`. -/
def rowLines (ls : Array Infoview.Line) (width : Nat) : Array Nat := Id.run do
  let mut out : Array Nat := #[]
  for h : j in [0:ls.size] do
    out := out ++ Array.replicate (Infoview.wrapLineCellsSpans ls[j] width).1.size j
  return out

/-- The block index of the heading with the anchor (`slug`) `anchor`, without `#`. -/
def anchorBlock? (text anchor : String) : Option Nat :=
  let blocks := parse (text.splitOn "\n").toArray
  (Array.range blocks.size).find? fun i =>
    match blocks[i]! with
    | .heading _ inl => slug (plainOf inl) == anchor.toLower
    | _ => false

/-- (block index, level) of each heading of `text`, for the lines that the GUI draws under H1 and
H2. -/
def headingLevels (text : String) : Array (Nat × Nat) :=
  let blocks := parse (text.splitOn "\n").toArray
  (Array.range blocks.size).filterMap fun i =>
    match blocks[i]! with
    | .heading lv _ => some (i, lv)
    | _ => none

end Ideil.UI.Markdown
