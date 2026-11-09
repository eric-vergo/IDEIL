/-!
# Tolerant HTML reader for the blueprint pages (round 4 B2)

The Verso blueprint site (`lake exe vbp build` → `_out/site/html-multi/<chapter>/index.html`) is
read into a small block model the reader tab (`Ideil/UI/Blueprint.lean`) lays out as text:

* `HBlock`: headings, paragraphs, lists, code, theorem boxes (`div|details.bp_wrapper` with a
  `.bp_heading` and a `.bp_content`), `<details>`, tables, rules.
* `HInline`: text, `<em>`, `<strong>`, `<code>`, links and math (`span.bp_math.inline|display`,
  the TeX kept as text; `texToUnicode` makes it readable without KaTeX).
* `parse` is a tolerant tokenizer + tree builder: unknown tags are looked through, unmatched
  closing tags ignored, `<script>`, `<style>`, `<nav>`, `<header>`, `<footer>`, `<svg>` (and
  `<head>`, `<template>`) dropped whole, entities decoded (`&amp; &lt; &gt; &quot; &#39; &nbsp;
  &#NN; &#xHH;` and the common named ones).
* `tocLinks` lists the chapter links of the index page (relative directory links, in order).

Plain string code with no `Lean.*` import, so the UI may import it (`Ideil/UI` stays free of
`Lean.*`). The manifest is the source of truth for nodes (`Ideil/Project/Blueprint.lean`); the
HTML only supplies the prose, so a page the parser cannot make sense of degrades to fewer blocks,
never to an error.
-/

namespace Ideil.Project.Html

/-- An inline piece of a paragraph, heading or table cell. -/
inductive HInline where
  | text (s : String)
  | em (s : String)
  | strong (s : String)
  | code (s : String)
  | link (href text : String)
  /-- `display`: its own centred line; the TeX source as written. -/
  | math (display : Bool) (tex : String)
deriving Repr, BEq, Inhabited

/-- A block of a page. -/
inductive HBlock where
  | heading (lvl : Nat) (inl : Array HInline)
  | para (inl : Array HInline)
  | list (ordered : Bool) (items : Array (Array HBlock))
  | code (text : String)
  /-- A Verso blueprint box (`.bp_wrapper`): `kindCss` from `bp_kind_<k>_wrapper` (`theorem`,
  `lemma`, `definition`, `proof`, …), its heading row's inlines, whether it is folded (a
  `<details>` without `open`), its `.bp_content` blocks; `label` is the wrapper's `title`
  attribute (the node label), else its `id` (B2 deviation: the manifest nodes are matched by it). -/
  | box (kindCss : String) (heading : Array HInline) (folded : Bool) (body : Array HBlock) (label : String := "")
  | details (summary : Array HInline) («open» : Bool) (body : Array HBlock)
  | table (rows : Array (Array String))
  | rule
deriving Repr, BEq, Inhabited

/-! ## Entities -/

private def namedEntity? : String → Option String
  | "amp" => some "&" | "lt" => some "<" | "gt" => some ">" | "quot" => some "\"" | "apos" => some "'"
  | "nbsp" => some " " | "ensp" => some " " | "emsp" => some " " | "thinsp" => some " "
  | "ndash" => some "–" | "mdash" => some "—" | "hellip" => some "…" | "laquo" => some "«" | "raquo" => some "»"
  | "lsquo" => some "‘" | "rsquo" => some "’" | "ldquo" => some "“" | "rdquo" => some "”"
  | "copy" => some "©" | "reg" => some "®" | "trade" => some "™" | "deg" => some "°" | "middot" => some "·"
  | "times" => some "×" | "divide" => some "÷" | "plusmn" => some "±" | "minus" => some "−"
  | "le" => some "≤" | "ge" => some "≥" | "ne" => some "≠" | "infin" => some "∞" | "sum" => some "∑"
  | "prod" => some "∏" | "rarr" => some "→" | "larr" => some "←" | "harr" => some "↔" | "forall" => some "∀"
  | "exist" => some "∃" | "isin" => some "∈" | "notin" => some "∉" | "sub" => some "⊂" | "sube" => some "⊆"
  | "alpha" => some "α" | "beta" => some "β" | "gamma" => some "γ" | "delta" => some "δ" | "epsilon" => some "ε"
  | "lambda" => some "λ" | "mu" => some "μ" | "pi" => some "π" | "sigma" => some "σ" | "omega" => some "ω"
  | "shy" => some "" | "zwj" => some "" | "zwnj" => some ""
  | _ => none

private def hexVal? (s : String) : Option Nat :=
  s.toList.foldl (init := some 0) fun acc c => do
    let v ← acc
    let d ← if c.isDigit then some (c.toNat - '0'.toNat)
      else if 'a' ≤ c.toLower && c.toLower ≤ 'f' then some (c.toLower.toNat - 'a'.toNat + 10) else none
    return v * 16 + d

/-- One entity body (between `&` and `;`): its text, or `none` when unknown. -/
def entity? (e : String) : Option String :=
  if e.startsWith "#x" || e.startsWith "#X" then
    (hexVal? (e.drop 2).toString).bind fun n => if n > 0 && n < 0x110000 then some (String.singleton (Char.ofNat n)) else none
  else if e.startsWith "#" then
    (e.drop 1).toString.toNat?.bind fun n => if n > 0 && n < 0x110000 then some (String.singleton (Char.ofNat n)) else none
  else namedEntity? e

/-- Decode the entities of `s` (unknown ones are kept as written). -/
def decodeEntities (s : String) : String := Id.run do
  if !s.contains '&' then return s
  let cs := s.toList.toArray
  let mut out := ""
  let mut i := 0
  while i < cs.size do
    let c := cs[i]!
    if c == '&' then
      let mut j := i + 1
      while j < cs.size && j < i + 12 && cs[j]! != ';' && cs[j]! != '&' && cs[j]! != ' ' && cs[j]! != '<' do j := j + 1
      if j < cs.size && cs[j]! == ';' then
        if let some r := entity? (String.ofList (cs.extract (i + 1) j).toList) then
          out := out ++ r
          i := j + 1
          continue
    out := out.push c
    i := i + 1
  return out

/-! ## Tokenizer -/

/-- A token of the markup. -/
inductive Tok where
  | «open» (tag : String) (attrs : Array (String × String)) (selfClosing : Bool)
  | close (tag : String)
  | text (s : String)
deriving Repr, BEq, Inhabited

private def isNameChar (c : Char) : Bool := c.isAlphanum || c == '-' || c == '_' || c == ':'

/-- Elements whose content is raw text up to their closing tag. -/
private def rawText : List String := ["script", "style", "textarea", "title"]

/-- Elements with no content and no closing tag. -/
def voidTag (t : String) : Bool :=
  ["br", "hr", "img", "input", "meta", "link", "source", "wbr", "area", "base", "col", "embed", "param", "track"].contains t

/-- Find `needle` in `cs` from `from`; `cs.size` when absent. Case-insensitive on ASCII letters. -/
private def findFrom (cs : Array Char) (from_ : Nat) (needle : String) : Nat := Id.run do
  let n := needle.toList.toArray.map Char.toLower
  let mut i := from_
  while i + n.size ≤ cs.size do
    let mut ok := true
    for k in [0:n.size] do
      if cs[i + k]!.toLower != n[k]! then ok := false; break
    if ok then return i
    i := i + 1
  return cs.size

/-- The tokens of `html` (text runs raw; entities are decoded when the tree is built). -/
partial def tokenize (html : String) : Array Tok := Id.run do
  let cs := html.toList.toArray
  let n := cs.size
  let mut out : Array Tok := #[]
  let mut i := 0
  let mut text := ""
  let flush (out : Array Tok) (text : String) : Array Tok := if text.isEmpty then out else out.push (.text text)
  while i < n do
    let c := cs[i]!
    if c != '<' then
      text := text.push c
      i := i + 1
      continue
    -- `<` : a comment, a doctype / processing instruction, a tag, or a stray `<`
    if i + 3 < n && cs[i+1]! == '!' && cs[i+2]! == '-' && cs[i+3]! == '-' then
      let j := findFrom cs (i + 4) "-->"
      i := min n (j + 3)
      continue
    if i + 1 < n && (cs[i+1]! == '!' || cs[i+1]! == '?') then
      let j := findFrom cs (i + 2) ">"
      i := min n (j + 1)
      continue
    let closing := i + 1 < n && cs[i+1]! == '/'
    let mut j := if closing then i + 2 else i + 1
    let nameStart := j
    while j < n && isNameChar cs[j]! do j := j + 1
    if j == nameStart then
      -- not a tag: literal `<`
      text := text.push '<'
      i := i + 1
      continue
    let tag := (String.ofList (cs.extract nameStart j).toList).toLower
    out := flush out text
    text := ""
    -- attributes up to `>`
    let mut attrs : Array (String × String) := #[]
    let mut selfClosing := false
    while j < n && cs[j]! != '>' do
      let c := cs[j]!
      if c == '/' then selfClosing := true; j := j + 1; continue
      if c.isWhitespace then j := j + 1; continue
      -- attribute name
      let a0 := j
      while j < n && cs[j]! != '=' && cs[j]! != '>' && cs[j]! != '/' && !cs[j]!.isWhitespace do j := j + 1
      let aname := (String.ofList (cs.extract a0 j).toList).toLower
      -- optional value
      let mut k := j
      while k < n && cs[k]!.isWhitespace do k := k + 1
      if k < n && cs[k]! == '=' then
        k := k + 1
        while k < n && cs[k]!.isWhitespace do k := k + 1
        if k < n && (cs[k]! == '"' || cs[k]! == '\'') then
          let q := cs[k]!
          let v0 := k + 1
          let mut v := v0
          while v < n && cs[v]! != q do v := v + 1
          attrs := attrs.push (aname, decodeEntities (String.ofList (cs.extract v0 v).toList))
          j := min n (v + 1)
        else
          let v0 := k
          let mut v := v0
          while v < n && cs[v]! != '>' && !cs[v]!.isWhitespace do v := v + 1
          attrs := attrs.push (aname, decodeEntities (String.ofList (cs.extract v0 v).toList))
          j := v
      else
        if !aname.isEmpty then attrs := attrs.push (aname, "")
        j := k
    i := min n (j + 1)
    if closing then
      out := out.push (.close tag)
    else
      out := out.push (.open tag attrs (selfClosing || voidTag tag))
      if rawText.contains tag && !selfClosing then
        let e := findFrom cs i s!"</{tag}"
        let raw := String.ofList (cs.extract i e).toList
        if tag == "title" || tag == "textarea" then out := out.push (.text raw)
        else out := out.push (.text "")  -- script / style content dropped
        let gt := findFrom cs e ">"
        i := min n (gt + 1)
        out := out.push (.close tag)
  return flush out text

/-! ## Tree -/

/-- A node of the tolerant DOM. -/
inductive Node where
  | elem (tag : String) (attrs : Array (String × String)) (children : Array Node)
  | text (s : String)
deriving Repr, BEq, Inhabited

namespace Node

def attr? (n : Node) (name : String) : Option String :=
  match n with
  | .elem _ attrs _ => (attrs.find? (·.1 == name)).map (·.2)
  | .text _ => none

def tag (n : Node) : String := match n with | .elem t _ _ => t | .text _ => ""

def classes (n : Node) : List String := ((n.attr? "class").getD "").splitOn " " |>.filter (!·.isEmpty)

def hasClass (n : Node) (c : String) : Bool := n.classes.contains c

/-- The concatenated text (entities decoded, whitespace as written). -/
partial def textOf : Node → String
  | .text s => s
  | .elem _ _ cs => cs.foldl (fun acc c => acc ++ textOf c) ""

end Node

/-- Tags that implicitly close an open `<p>` / `<li>` when they start. -/
private def closesP (t : String) : Bool :=
  ["p", "div", "ul", "ol", "li", "h1", "h2", "h3", "h4", "h5", "h6", "pre", "table", "section", "article",
   "details", "summary", "blockquote", "hr", "nav", "header", "footer", "main", "aside", "figure"].contains t

/-- Build the tree: open tags push, a close tag pops to the nearest matching open tag (ignored
when none is open), `</p>`-less paragraphs close when a block starts, `<li>` closes `<li>`. -/
partial def build (toks : Array Tok) : Array Node := Id.run do
  -- the stack: (tag, attrs, children so far)
  let mut stack : Array (String × Array (String × String) × Array Node) := #[("", #[], #[])]
  let push (stack : Array (String × Array (String × String) × Array Node)) (n : Node) :=
    let (t, a, cs) := stack.back!
    stack.pop.push (t, a, cs.push n)
  let popOne (stack : Array (String × Array (String × String) × Array Node)) :=
    if stack.size ≤ 1 then stack else
    let (t, a, cs) := stack.back!
    push stack.pop (.elem t a cs)
  for tok in toks do
    match tok with
    | .text s => stack := push stack (.text (decodeEntities s))
    | .open tag attrs selfClosing =>
      if closesP tag then
        -- an unclosed <p> (or <li> before another <li>) ends here
        if stack.back!.1 == "p" then stack := popOne stack
        if tag == "li" && stack.back!.1 == "li" then stack := popOne stack
        if (tag == "dt" || tag == "dd") && (stack.back!.1 == "dd" || stack.back!.1 == "dt") then stack := popOne stack
      if selfClosing then stack := push stack (.elem tag attrs #[])
      else stack := stack.push (tag, attrs, #[])
    | .close tag =>
      -- the nearest open element with that tag (never the root)
      let k? := (List.range stack.size).reverse.find? fun k => k > 0 && (stack[k]!).1 == tag
      match k? with
      | some k => while stack.size > k do stack := popOne stack
      | none => pure ()
  while stack.size > 1 do stack := popOne stack
  return stack.back!.2.2

/-! ## Blocks -/

private def dropped (t : String) : Bool :=
  ["script", "style", "nav", "header", "footer", "svg", "head", "template", "button", "noscript", "iframe", "canvas"].contains t

/-- Elements of the Verso pages that carry no prose: the heading extras (relation chips,
buttons, JSON data), relation / preview panels, hidden elements, templates, the permalink
`🔗`, the duplicate `narrow-only` signature. -/
private def droppedNode (n : Node) : Bool :=
  match n with
  | .text _ => false
  | .elem t _ _ =>
    dropped t || t == "template" || t == "aside" || (n.attr? "hidden").isSome ||
    n.hasClass "bp_extras" || n.hasClass "bp_relation_panel" || n.hasClass "permalink-widget" ||
    n.hasClass "narrow-only" || n.hasClass "bp_code_summary_indicator" || n.hasClass "prev-next-buttons" ||
    n.hasClass "toc" || (n.attr? "id") == some "toc"

private def isBlockTag (t : String) : Bool :=
  ["p", "div", "ul", "ol", "li", "h1", "h2", "h3", "h4", "h5", "h6", "pre", "table", "section", "article",
   "details", "summary", "blockquote", "hr", "main", "aside", "figure", "figcaption", "body", "html", "dl",
   "dt", "dd", "form", "fieldset", "address", "center"].contains t

/-- HTML whitespace, including the no-break and typographic spaces Verso writes between a
number and a title (`1.&nbsp;Introduction`). -/
def isSpace (c : Char) : Bool :=
  c.isWhitespace || c == '\u00A0' || ('\u2000' ≤ c && c ≤ '\u200B') || c == '\u202F' || c == '\u3000' || c == '\uFEFF'

/-- Whitespace runs collapsed to one space (HTML text). -/
def collapseWs (s : String) : String := Id.run do
  let mut out := ""
  let mut sp := false
  for c in s.toList do
    if isSpace c then
      if !sp then out := out.push ' '
      sp := true
    else
      out := out.push c
      sp := false
  return out

/-- The `bp_kind_<k>_wrapper` kind of a box's classes (`""` when none). -/
def boxKind (classes : List String) : String :=
  (classes.findSome? fun c =>
    if c.startsWith "bp_kind_" && c.endsWith "_wrapper" then some ((c.drop 8).dropEnd 8).toString else none).getD ""

/-- F-2 (QA7-208): form controls and labels render as their own boxes in a browser, so their
text never runs into a neighbour's even without whitespace in the source
(`<label>View</label><select><option>Full Graph</option>…` is `View Full Graph`). -/
def isAtomTag (t : String) : Bool :=
  ["label", "select", "option", "optgroup", "button", "input", "textarea", "output"].contains t

/-- Final fix round (QA7-402): the Blueprint Summary card's parts. The blueprint stylesheet lays
`.bp_summary_card` out as a flex column, so its label, value and status spans are separate boxes
in a browser, though the source has no whitespace between them
(`<span class="bp_summary_label">Total entries</span><span class="bp_summary_value">58</span>…`).
A class rule, not every adjacent `span` (Verso splits code into glued spans). -/
def atomClasses : List String := ["bp_summary_label", "bp_summary_value", "bp_summary_status"]

/-- An element whose text is its own box (`isAtomTag`, `atomClasses`). -/
def Node.isAtom (n : Node) : Bool :=
  match n with
  | .elem t _ _ => isAtomTag t || atomClasses.any n.hasClass
  | .text _ => false

/-- Inline content of a node (the inlines of a paragraph-like element). -/
partial def inlinesOf (ns : Array Node) : Array HInline := Id.run do
  let mut out : Array HInline := #[]
  for n in ns do
    match n with
    | .text s => out := out.push (.text s)
    | .elem t _ cs =>
      if droppedNode n then continue
      if n.isAtom then  -- final fix round (QA7-402): `Node.isAtom`
        -- a space on each side; `tidyInlines` collapses doubles and trims the ends
        out := (out.push (.text " ")) ++ inlinesOf cs
        out := out.push (.text " ")
        continue
      if n.hasClass "bp_math" || n.hasClass "math" || t == "math" then
        let display := n.hasClass "display" || (n.attr? "display") == some "block"
        out := out.push (.math display (Node.textOf n).trimAscii.toString)
        continue
      match t with
      | "em" | "i" | "var" | "cite" => out := out.push (.em (collapseWs (Node.textOf n)))
      | "strong" | "b" => out := out.push (.strong (collapseWs (Node.textOf n)))
      | "code" | "kbd" | "samp" | "tt" => out := out.push (.code (Node.textOf n))
      | "a" => out := out.push (.link ((n.attr? "href").getD "") (collapseWs (Node.textOf n)))
      | "br" => out := out.push (.text " ")
      | "img" => out := out.push (.text s!"[image: {(n.attr? "alt").getD ""}]")
      | _ => out := out ++ inlinesOf cs
  return out

/-- Merge adjacent text runs, collapse whitespace, trim the ends. -/
def tidyInlines (inl : Array HInline) : Array HInline := Id.run do
  let mut out : Array HInline := #[]
  for i in inl do
    match i, out.back? with
    | .text a, some (.text b) => out := out.pop.push (.text (b ++ a))
    | .text a, _ => out := out.push (.text a)
    | x, _ => out := out.push x
  -- collapse whitespace inside text runs
  out := out.map fun | .text s => .text (collapseWs s) | x => x
  -- trim the leading / trailing space of the run
  match out[0]? with
  | some (HInline.text s) => out := out.set! 0 (HInline.text s.trimAsciiStart.toString)
  | _ => pure ()
  match out.back? with
  | some (HInline.text s) => out := out.pop.push (HInline.text s.trimAsciiEnd.toString)
  | _ => pure ()
  return out.filter fun | .text s => !s.isEmpty | _ => true

/-- Blocks of a node list. Inline content between blocks becomes paragraphs. -/
partial def blocksOf (ns : Array Node) : Array HBlock := Id.run do
  let mut out : Array HBlock := #[]
  let mut run : Array Node := #[]  -- pending inline nodes
  let flush (out : Array HBlock) (run : Array Node) : Array HBlock :=
    let inl := tidyInlines (inlinesOf run)
    if inl.isEmpty then out else out.push (.para inl)
  for n in ns do
    match n with
    | .text _ => run := run.push n
    | .elem t _ cs =>
      if droppedNode n then continue
      if !isBlockTag t then run := run.push n; continue
      out := flush out run
      run := #[]
      match t with
      | "h1" | "h2" | "h3" | "h4" | "h5" | "h6" =>
        let inl := tidyInlines (inlinesOf cs)
        if !inl.isEmpty then out := out.push (.heading ((t.drop 1).toString.toNat?.getD 1) inl)
      | "p" | "figcaption" | "address" | "center" | "dt" | "dd" | "summary" =>
        let inl := tidyInlines (inlinesOf cs)
        if !inl.isEmpty then out := out.push (.para inl)
      | "ul" | "ol" =>
        let items := cs.filterMap fun c => match c with
          | .elem "li" _ ccs => some (blocksOf ccs)
          | .text s => if s.trimAscii.isEmpty then none else some #[HBlock.para #[.text (collapseWs s).trimAscii.toString]]
          | other => let b := blocksOf #[other]; if b.isEmpty then none else some b
        out := out.push (.list (t == "ol") items)
      | "li" => out := out ++ blocksOf cs
      | "pre" =>
        let txt := Node.textOf n
        let txt := if txt.startsWith "\n" then (txt.drop 1).toString else txt
        out := out.push (.code txt.trimAsciiEnd.toString)
      | "hr" => out := out.push .rule
      | "table" =>
        let mut rows : Array (Array String) := #[]
        let rec walkRows (ns : Array Node) (rows : Array (Array String)) : Array (Array String) := Id.run do
          let mut rows := rows
          for c in ns do
            match c with
            | .elem "tr" _ cells =>
              rows := rows.push (cells.filterMap fun cell => match cell with
                | .elem "td" _ _ | .elem "th" _ _ => some (collapseWs (Node.textOf cell)).trimAscii.toString
                | _ => none)
            | .elem _ _ inner => rows := walkRows inner rows
            | _ => pure ()
          return rows
        rows := walkRows cs rows
        if !rows.isEmpty then out := out.push (.table rows)
      | "details" | "div" | "section" | "article" | "main" | "aside" | "blockquote" | "figure" | "body" | "html" | "dl" | "form" | "fieldset" =>
        if n.hasClass "bp_wrapper" then
          let label := ((n.attr? "title").orElse fun _ => n.attr? "id").getD ""
          let heading := cs.find? fun c => c.hasClass "bp_heading"
          let content := cs.find? fun c => c.hasClass "bp_content"
          -- the heading row: `.bp_heading_title_row` (caption + number), else the whole heading
          let headNodes := match heading with
            | some (.elem _ _ hcs) =>
              match hcs.find? (·.hasClass "bp_heading_title_row") with
              | some (.elem _ _ tcs) => tcs
              | _ => hcs
            | _ => #[]
          let headInl := tidyInlines (inlinesOf headNodes)
          let body := match content with
            | some (.elem _ _ ccs) => blocksOf ccs
            | _ => blocksOf (cs.filter fun c => !c.hasClass "bp_heading")
          let folded := t == "details" && (n.attr? "open").isNone
          let kind := if n.hasClass "bp_code_panel_wrapper" then "code" else boxKind n.classes
          out := out.push (.box kind headInl folded body label)
        else if t == "details" then
          let summary := cs.find? (·.tag == "summary")
          let sumInl := match summary with
            | some (.elem _ _ scs) => tidyInlines (inlinesOf scs)
            | _ => #[.text "Details"]
          let body := blocksOf (cs.filter (·.tag != "summary"))
          out := out.push (.details sumInl (n.attr? "open").isSome body)
        else if t == "blockquote" then
          out := out ++ blocksOf cs
        else
          out := out ++ blocksOf cs
      | _ => out := out ++ blocksOf cs
  return flush out run

/-- The blocks of an HTML page or fragment. -/
def parse (html : String) : Array HBlock := blocksOf (build (tokenize html))

/-- The text of the first `tag` element among `ns` (depth first). -/
partial def findTag? (ns : Array Node) (tag : String) : Option String := ns.findSome? fun n =>
  match n with
  | .elem t _ cs => if t == tag then some (collapseWs (Node.textOf n)).trimAscii.toString else findTag? cs tag
  | _ => none

/-- The page title: `<title>`, else the first `<h1>`. -/
def title? (html : String) : Option String :=
  let nodes := build (tokenize html)
  match findTag? nodes "title" with
  | some t => if t.isEmpty then findTag? nodes "h1" else some t
  | none => findTag? nodes "h1"

private partial def tocWalk (ns : Array Node) (out : Array (String × String)) : Array (String × String) := Id.run do
    let mut out := out
    for n in ns do
      match n with
      | .elem "a" _ _ =>
        let href := ((n.attr? "href").getD "").trimAscii.toString
        let href := if href.startsWith "./" then (href.drop 2).toString else href
        let href := (href.splitOn "#").headD href
        let lower := href.toLower
        let dirLike := href.endsWith "/" || href.endsWith "/index.html"
        if !href.isEmpty && !href.startsWith "#" && !href.startsWith "/" && !lower.startsWith "http:" &&
            !lower.startsWith "https:" && !lower.startsWith "mailto:" && !href.startsWith "-verso-data" && dirLike then
          let dir := if href.endsWith "/index.html" then (href.dropEnd 11).toString else (href.dropEnd 1).toString
          if !dir.isEmpty && !dir.startsWith "-" && !out.any (·.1 == dir) then
            out := out.push (dir, (collapseWs (Node.textOf n)).trimAscii.toString)
      | .elem _ _ cs => out := tocWalk cs out
      | _ => pure ()
    return out

/-- The chapter links of the index page: `(href, text)` of every relative directory link
(`chap/`, `chap/index.html`, `./chap/`), in document order, each href once. -/
def tocLinks (indexHtml : String) : Array (String × String) :=
  tocWalk (build (tokenize indexHtml)) #[]

/-! ## TeX → readable text -/

private def greek : List (String × String) := [
  ("alpha", "α"), ("beta", "β"), ("gamma", "γ"), ("delta", "δ"), ("epsilon", "ε"), ("varepsilon", "ε"),
  ("zeta", "ζ"), ("eta", "η"), ("theta", "θ"), ("vartheta", "ϑ"), ("iota", "ι"), ("kappa", "κ"),
  ("lambda", "λ"), ("mu", "μ"), ("nu", "ν"), ("xi", "ξ"), ("pi", "π"), ("varpi", "ϖ"), ("rho", "ρ"),
  ("varrho", "ϱ"), ("sigma", "σ"), ("varsigma", "ς"), ("tau", "τ"), ("upsilon", "υ"), ("phi", "φ"),
  ("varphi", "φ"), ("chi", "χ"), ("psi", "ψ"), ("omega", "ω"),
  ("Gamma", "Γ"), ("Delta", "Δ"), ("Theta", "Θ"), ("Lambda", "Λ"), ("Xi", "Ξ"), ("Pi", "Π"), ("Sigma", "Σ"),
  ("Upsilon", "Υ"), ("Phi", "Φ"), ("Psi", "Ψ"), ("Omega", "Ω"), ("ell", "ℓ"), ("hbar", "ℏ"), ("aleph", "ℵ")]

private def symbols : List (String × String) := [
  ("le", "≤"), ("leq", "≤"), ("ge", "≥"), ("geq", "≥"), ("ne", "≠"), ("neq", "≠"), ("in", "∈"), ("notin", "∉"),
  ("ni", "∋"), ("subset", "⊂"), ("subseteq", "⊆"), ("supset", "⊃"), ("supseteq", "⊇"), ("cup", "∪"), ("cap", "∩"),
  ("setminus", "∖"), ("emptyset", "∅"), ("varnothing", "∅"), ("sum", "∑"), ("prod", "∏"), ("int", "∫"),
  ("infty", "∞"), ("to", "→"), ("rightarrow", "→"), ("leftarrow", "←"), ("Rightarrow", "⇒"), ("Leftarrow", "⇐"),
  ("iff", "⇔"), ("Leftrightarrow", "⇔"), ("leftrightarrow", "↔"), ("mapsto", "↦"), ("implies", "⇒"),
  ("cdot", "·"), ("cdots", "⋯"), ("ldots", "…"), ("dots", "…"), ("vdots", "⋮"), ("times", "×"), ("pm", "±"),
  ("mp", "∓"), ("mid", "∣"), ("nmid", "∤"), ("equiv", "≡"), ("approx", "≈"), ("sim", "∼"), ("simeq", "≃"),
  ("cong", "≅"), ("ll", "≪"), ("gg", "≫"), ("forall", "∀"), ("exists", "∃"), ("nexists", "∄"), ("neg", "¬"),
  ("lnot", "¬"), ("land", "∧"), ("wedge", "∧"), ("lor", "∨"), ("vee", "∨"), ("oplus", "⊕"), ("otimes", "⊗"),
  ("circ", "∘"), ("ast", "∗"), ("star", "⋆"), ("partial", "∂"), ("nabla", "∇"), ("angle", "∠"), ("perp", "⊥"),
  ("top", "⊤"), ("bot", "⊥"), ("vdash", "⊢"), ("models", "⊨"), ("langle", "⟨"), ("rangle", "⟩"),
  ("lceil", "⌈"), ("rceil", "⌉"), ("lfloor", "⌊"), ("rfloor", "⌋"), ("prime", "′"), ("degree", "°"),
  ("lvert", "|"), ("rvert", "|"), ("vert", "|"), ("lVert", "‖"), ("rVert", "‖"), ("Vert", "‖"), ("colon", ":"),
  ("quad", "  "), ("qquad", "    "), ("backslash", "\\"), ("log", "log"), ("ln", "ln"), ("exp", "exp"),
  ("sin", "sin"), ("cos", "cos"), ("tan", "tan"), ("min", "min"), ("max", "max"), ("gcd", "gcd"), ("lcm", "lcm"),
  ("deg", "deg"), ("dim", "dim"), ("ker", "ker"), ("det", "det"), ("lim", "lim"), ("sup", "sup"), ("inf", "inf"),
  ("limsup", "lim sup"), ("liminf", "lim inf"), ("arg", "arg"), ("mod", " mod "), ("bmod", " mod ")]

private def blackboard : String → Option String
  | "R" => some "ℝ" | "N" => some "ℕ" | "Z" => some "ℤ" | "Q" => some "ℚ" | "C" => some "ℂ" | "P" => some "ℙ"
  | "F" => some "𝔽" | "E" => some "𝔼" | "H" => some "ℍ" | "A" => some "𝔸"
  | _ => none

private def superscript : Char → Option Char
  | '0' => some '⁰' | '1' => some '¹' | '2' => some '²' | '3' => some '³' | '4' => some '⁴' | '5' => some '⁵'
  | '6' => some '⁶' | '7' => some '⁷' | '8' => some '⁸' | '9' => some '⁹' | '+' => some '⁺' | '-' => some '⁻'
  | '−' => some '⁻' | '(' => some '⁽' | ')' => some '⁾' | 'n' => some 'ⁿ' | 'i' => some 'ⁱ' | '=' => some '⁼'
  | ' ' => some ' '
  | 'a' => some 'ᵃ' | 'b' => some 'ᵇ' | 'c' => some 'ᶜ' | 'd' => some 'ᵈ' | 'e' => some 'ᵉ' | 'f' => some 'ᶠ'
  | 'g' => some 'ᵍ' | 'h' => some 'ʰ' | 'j' => some 'ʲ' | 'k' => some 'ᵏ' | 'l' => some 'ˡ' | 'm' => some 'ᵐ'
  | 'o' => some 'ᵒ' | 'p' => some 'ᵖ' | 'r' => some 'ʳ' | 's' => some 'ˢ' | 't' => some 'ᵗ' | 'u' => some 'ᵘ'
  | 'v' => some 'ᵛ' | 'w' => some 'ʷ' | 'x' => some 'ˣ' | 'y' => some 'ʸ' | 'z' => some 'ᶻ'
  | _ => none

private def subscript : Char → Option Char
  | '0' => some '₀' | '1' => some '₁' | '2' => some '₂' | '3' => some '₃' | '4' => some '₄' | '5' => some '₅'
  | '6' => some '₆' | '7' => some '₇' | '8' => some '₈' | '9' => some '₉' | '+' => some '₊' | '-' => some '₋'
  | '−' => some '₋' | '(' => some '₍' | ')' => some '₎' | '=' => some '₌' | 'a' => some 'ₐ' | 'e' => some 'ₑ'
  | 'h' => some 'ₕ' | 'i' => some 'ᵢ' | 'j' => some 'ⱼ' | 'k' => some 'ₖ' | 'l' => some 'ₗ' | 'm' => some 'ₘ'
  | 'n' => some 'ₙ' | 'o' => some 'ₒ' | 'p' => some 'ₚ' | 'r' => some 'ᵣ' | 's' => some 'ₛ' | 't' => some 'ₜ'
  | 'u' => some 'ᵤ' | 'v' => some 'ᵥ' | 'x' => some 'ₓ' | ' ' => some ' '
  | _ => none

/-- Map every character with `f`; `none` when some character has no form. -/
private def mapAll (f : Char → Option Char) (s : String) : Option String :=
  s.toList.foldl (init := some "") fun acc c => do let a ← acc; let d ← f c; return a.push d

/-- The brace group starting at `i` (`cs[i] = '{'`): its content and the index after `}`. A
missing `}` takes the rest. -/
private def braceGroup (cs : Array Char) (i : Nat) : String × Nat := Id.run do
  let mut depth := 0
  let mut j := i
  let mut out := ""
  while j < cs.size do
    let c := cs[j]!
    if c == '\\' && j + 1 < cs.size then
      out := out.push c
      out := out.push cs[j+1]!
      j := j + 2
      continue
    if c == '{' then
      depth := depth + 1
      if depth > 1 then out := out.push c
    else if c == '}' then
      depth := depth - 1
      if depth == 0 then return (out, j + 1)
      out := out.push c
    else out := out.push c
    j := j + 1
  return (out, j)

/-- The argument after a macro at `i`: a brace group, or the next single token (a macro or one
character). `(text, next index)`. -/
private def argAt (cs : Array Char) (i : Nat) : String × Nat := Id.run do
  let mut i := i
  while i < cs.size && cs[i]! == ' ' do i := i + 1
  if i ≥ cs.size then return ("", i)
  if cs[i]! == '{' then return braceGroup cs i
  if cs[i]! == '\\' then
    let mut j := i + 1
    while j < cs.size && cs[j]!.isAlpha do j := j + 1
    if j == i + 1 then j := min cs.size (j + 1)
    return (String.ofList (cs.extract i j).toList, j)
  return (String.singleton cs[i]!, i + 1)

private def wrapIfLong (s : String) : String :=
  if s.length ≤ 1 then s else s!"({s})"

/-- TeX made readable with Unicode: Greek letters and the common relations / operators,
`\sum \prod \infty \to \times \pm \mid \equiv`, `\pmod{n}` → `(mod n)`, `\frac{a}{b}` → `a/b`,
`\sqrt{x}` → `√x`, super- and subscripts of digits (`x^{2}` → `x²`, `a_1` → `a₁`; other
exponents keep `^`), `\mathbb{R}` → `ℝ`, `\text{…}` / `\mathrm{…}` / `\operatorname{…}` → their
text, `\left \right \displaystyle \, \; \! \{ \}` handled; unknown macros are kept as written. -/
partial def texToUnicode (tex : String) : String := Id.run do
  let cs := tex.toList.toArray
  let n := cs.size
  let mut out := ""
  let mut i := 0
  while i < n do
    let c := cs[i]!
    if c == '\\' then
      if i + 1 ≥ n then out := out.push c; i := i + 1; continue
      let c1 := cs[i+1]!
      if !c1.isAlpha then
        -- `\{` `\}` `\,` `\;` `\!` `\ ` `\\` `\|`
        match c1 with
        | '{' | '}' | '|' | '_' | '#' | '%' | '&' | '$' => out := out.push c1
        | ',' | ';' | ' ' | ':' => out := out.push ' '
        | '!' => pure ()
        | '\\' => out := out.push ' '
        | _ => out := out.push '\\'; out := out.push c1
        i := i + 2
        continue
      let mut j := i + 1
      while j < n && cs[j]!.isAlpha do j := j + 1
      let name := String.ofList (cs.extract (i + 1) j).toList
      -- an optional `*`
      if j < n && cs[j]! == '*' then j := j + 1
      match name with
      | "frac" | "dfrac" | "tfrac" =>
        let (a, j1) := argAt cs j
        let (b, j2) := argAt cs j1
        out := out ++ wrapIfLong (texToUnicode a) ++ "/" ++ wrapIfLong (texToUnicode b)
        i := j2
      | "sqrt" =>
        let (a, j1) := argAt cs j
        let a' := texToUnicode a
        out := out ++ "√" ++ (if a'.length ≤ 1 then a' else s!"({a'})")
        i := j1
      | "pmod" =>
        let (a, j1) := argAt cs j
        out := out ++ s!" (mod {texToUnicode a})"
        i := j1
      | "text" | "mathrm" | "textrm" | "operatorname" | "mathit" | "textit" | "textbf" | "mathbf" | "mathsf" | "mathcal" | "mathfrak" | "boldsymbol" | "emph" =>
        let (a, j1) := argAt cs j
        out := out ++ (if name == "text" || name == "textrm" || name == "textit" || name == "textbf" || name == "emph" then a else texToUnicode a)
        i := j1
      | "mathbb" =>
        let (a, j1) := argAt cs j
        out := out ++ (blackboard a).getD a
        i := j1
      | "left" | "right" | "big" | "Big" | "bigg" | "Bigg" | "bigl" | "bigr" | "Bigl" | "Bigr" | "displaystyle" | "textstyle" | "nonumber" | "limits" | "nolimits" =>
        -- `\left(` → `(`; `\left.` → nothing
        if j < n && cs[j]! == '.' && (name == "left" || name == "right") then i := j + 1 else i := j
      | "label" | "tag" =>
        let (_, j1) := argAt cs j
        i := j1
      | "overline" | "bar" | "hat" | "tilde" | "vec" | "dot" | "widehat" | "widetilde" | "underline" =>
        let (a, j1) := argAt cs j
        let a' := texToUnicode a
        out := out ++ (match name with
          | "overline" | "bar" => a' ++ "̄"
          | "hat" | "widehat" => a' ++ "̂"
          | "tilde" | "widetilde" => a' ++ "̃"
          | "vec" => a' ++ "⃗"
          | "dot" => a' ++ "̇"
          | _ => a')
        i := j1
      | "binom" =>
        let (a, j1) := argAt cs j
        let (b, j2) := argAt cs j1
        out := out ++ s!"C({texToUnicode a}, {texToUnicode b})"
        i := j2
      | _ =>
        match (greek.lookup name).orElse fun _ => symbols.lookup name with
        | some u => out := out ++ u; i := j
        | none =>
          -- unknown: kept as written, brace arguments included
          out := out ++ "\\" ++ name
          i := j
          while i < n && cs[i]! == '{' do
            let (a, j1) := braceGroup cs i
            out := out ++ "{" ++ a ++ "}"
            i := j1
      -- eat a space after a word macro when the next char is a letter (`\alpha x` → `αx`? keep the space)
      continue
    if c == '^' || c == '_' then
      let (a, j1) := argAt cs (i + 1)
      let a' := (texToUnicode a).trimAscii.toString
      match mapAll (if c == '^' then superscript else subscript) a' with
      | some u => out := out ++ u
      | none => out := out ++ (if c == '^' then "^" else "_") ++ wrapIfLong a'
      i := j1
      continue
    if c == '{' || c == '}' then i := i + 1; continue
    if c == '~' then out := out.push ' '; i := i + 1; continue
    out := out.push c
    i := i + 1
  return out

/-- The plain text of inlines (math made readable), for tests and the row buffer. -/
def inlinesText (inl : Array HInline) : String :=
  inl.foldl (init := "") fun acc i => acc ++ match i with
    | .text s | .em s | .strong s | .code s => s
    | .link _ t => t
    | .math _ tex => texToUnicode tex

end Ideil.Project.Html
