/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean.Data.Json
import Ideil.Project.AutoBlueprint
import Ideil.Project.CodeSiteTex
import Ideil.Project.Workspace
import Ideil.Project.BlueprintManifest
import Ideil.Core.Hex
import Ideil.Project.JsonCap

/-!
# The informal statements of a generated blueprint site

A site generated from the compiled code (`Ideil.Project.CodeSite`) shows the informal statement
of a declaration next to its Lean side. This occurs when the project has such a statement.
`gather` looks in four places, in this order of trust. It takes the first place that has a
statement for a declaration:

1. **The blueprint manifest** of a built Verso blueprint, in the `-verso-data` folder of its site.
   There, `blueprint-manifest.json` names the Lean declarations of each node, and
   `blueprint-html-cache.json` holds its rendered statement and proof. IDEiL reads the HTML back to
   Markdown with math (`htmlToMarkdown`). It keeps these parts:
   * paragraphs, lists, emphasis, code and web links;
   * formulas left to KaTeX;
   * formulas typeset when the site was built, by their copyable source;
   * references to formulas kept in the templates of a page, by the source that they carry.

   It drops scripts, styles, pictures and each attribute other than the target of a web link. It
   reads the TeX prelude of the written blueprint from its front page.
2. **A leanblueprint folder** (`latexBlueprintAt?`): the statement environments of its TeX files
   (`CodeSiteTex.nodes`, matched to declarations by their `\lean{…}` names). The TeX macros of
   those files are the prelude (`CodeSiteTex.prelude`). The files are those that the LaTeX
   blueprint detection lists (`texFilesIn`), and the files that they `\input` or `\include`. Only
   files inside the blueprint folder count (real paths compared, symbolic links resolved). IDEiL
   records what it read (`Gathered.read`), so a generated site is stale after one of these files
   changes.
3. **A docstring inside an attribute**: the `@[blueprint (statement := /-- … -/)]` of
   LeanArchitect (with its `proof` and `title`), read from the source text of the declaration
   (`attrStatement?`).
4. **A docstring with math**: the docstring of the declaration itself, when it has a formula
   (`$…$`, `$$…$$`, `\(…\)`, `\[…\]`). IDEiL uses it as it is, because docstrings are already
   Markdown.

All the text read here is text of the project, and thus untrusted. It is data for the site
generator, which reads it as Markdown and shows raw HTML as text. Nothing is run or followed
outside the project, and each file and text has a size limit. Indexing is checked (`a[i]?`). The
scanners are `while` loops over an index that each pass makes larger. Thus each scanner ends in
the length of its input (`decodeEntities` is a `for` loop). The scanners are not in the
structural form that `docs/STYLE.md` ("Pure code") asks of new pure code. A proof about them must
have that form first.
-/

namespace Ideil.Project.CodeSiteStatements

open Ideil.Project.CodeSiteTex (chAt)

open Lean (Json)
open Ideil.Project.AutoBlueprint (Entry)

/-- Where a statement was found (the data's `source` field). -/
inductive Source where
  /-- A built Verso blueprint's manifest. -/
  | manifest
  /-- A leanblueprint folder's TeX. -/
  | tex
  /-- A docstring inside an attribute (LeanArchitect's `blueprint`). -/
  | attr
  /-- The declaration's docstring, with math. -/
  | docstring
  deriving BEq, Repr, Inhabited

/-- The name of `s` in the data. -/
def Source.name : Source → String
  | .manifest => "blueprint" | .tex => "tex" | .attr => "attribute"
  | .docstring => "docstring"

/-- A declaration's informal statement: Markdown with TeX math (see the fork's
`Informal.CodeSite.Statement`). -/
structure Statement where
  /-- The statement. -/
  text : String
  /-- The informal proof. -/
  proof : Option String := none
  /-- A short name for it. -/
  title : Option String := none
  /-- Where it was found. -/
  source : Source
  deriving BEq, Repr, Inhabited

/-- The JSON of `s` in the fork's input format. -/
def Statement.toJson (s : Statement) : Json :=
  Json.mkObj <| [("text", Json.str s.text), ("source", Json.str s.source.name)] ++
    (s.proof.map fun p => [("proof", Json.str p)]).getD [] ++
    (s.title.map fun t => [("title", Json.str t)]).getD []

/-- How many declarations got a statement from each source, and how many have none. -/
structure Counts where
  /-- From the blueprint manifest. -/
  manifest : Nat := 0
  /-- From TeX. -/
  tex : Nat := 0
  /-- From an attribute's docstring. -/
  attr : Nat := 0
  /-- From a docstring with math. -/
  docstring : Nat := 0
  /-- Without one. -/
  missing : Nat := 0
  deriving BEq, Repr, Inhabited

/-- `c` with one more declaration from `s?` (`none`: without a statement). -/
def Counts.add (c : Counts) : Option Source → Counts
  | some .manifest => { c with manifest := c.manifest + 1 }
  | some .tex => { c with tex := c.tex + 1 }
  | some .attr => { c with attr := c.attr + 1 }
  | some .docstring => { c with docstring := c.docstring + 1 }
  | none => { c with missing := c.missing + 1 }

/-- The counts for the message line. -/
def Counts.line (c : Counts) : String :=
  let parts := [(c.manifest, "from the blueprint"), (c.tex, "from TeX"),
    (c.attr, "from attributes"), (c.docstring, "from docstrings")].filter (·.1 > 0)
  let found := if parts.isEmpty then "no informal statements"
    else "statements " ++ ", ".intercalate (parts.map fun (n, w) => s!"{n} {w}")
  s!"{found}, {c.missing} without"

/-- The longest text read from one place (an HTML fragment, a docstring). -/
def maxText : Nat := 256 * 1024

/-- `t` cut to `maxText` characters. -/
def bound (t : String) : String := if t.length ≤ maxText then t else (t.take maxText).toString

/-! ### Docstrings inside attributes -/

/-- What LeanArchitect's `blueprint` attribute says about a declaration. -/
structure AttrStatement where
  /-- `statement := /-- … -/`. -/
  statement : String
  /-- `proof := /-- … -/`. -/
  proof : Option String := none
  /-- `title := "…"`. -/
  title : Option String := none
  deriving BEq, Repr, Inhabited

/-- The index after the block comment that starts at `i` (nested ones counted), or
`cs.size`. -/
def skipBlockComment (cs : Array Char) (i : Nat) : Nat := Id.run do
  let mut depth := 0
  let mut j := i
  while j + 1 < cs.size do
    if chAt cs j == '/' && chAt cs (j + 1) == '-' then depth := depth + 1; j := j + 2; continue
    if chAt cs j == '-' && chAt cs (j + 1) == '/' then
      depth := depth - 1
      j := j + 2
      if depth == 0 then return j
      continue
    j := j + 1
  return cs.size

/-- The index after the string literal that starts at `i`, and its decoded text. -/
def readString (cs : Array Char) (i : Nat) : Nat × String := Id.run do
  let mut j := i + 1
  let mut out := ""
  while h : j < cs.size do
    let c := cs[j]
    if c == '"' then return (j + 1, out)
    if c == '\\' then
      match cs[j + 1]? with
      | some 'n' => out := out.push '\n'
      | some 't' => out := out.push '\t'
      | some d => out := out.push d
      | none => pure ()
      j := j + 2
      continue
    out := out.push c
    j := j + 1
  return (cs.size, out)

/-- The index after the line comment that starts at `i`. -/
def skipLine (cs : Array Char) (i : Nat) : Nat := Id.run do
  let mut j := i
  while h : j < cs.size do
    if cs[j] == '\n' then return j + 1
    j := j + 1
  return cs.size

/-- True if `c` can be part of an identifier. -/
def identChar (c : Char) : Bool := c.isAlphanum || c == '_' || c == '.' || c == '\'' || c == '!' ||
  c == '?'

/-- The named arguments `(name := value)` of an attribute's text `cs[i:stop]` at its top level:
docstring values (`/-- … -/`, without the delimiters) and string values, by name. -/
def namedArgs (cs : Array Char) (i stop : Nat) : Array (String × String) := Id.run do
  let mut out := #[]
  let mut j := i
  let mut depth := 0
  while j < stop do
    let c := chAt cs j
    if c == '"' then j := (readString cs j).1; continue
    if c == '/' && cs[j + 1]? == some '-' then j := skipBlockComment cs j; continue
    if c == '-' && cs[j + 1]? == some '-' then j := skipLine cs j; continue
    if c == '(' || c == '[' || c == '{' then
      depth := depth + 1
      if c == '(' && depth == 1 then
        -- `(name := value)`
        let mut k := j + 1
        while k < stop && (chAt cs k).isWhitespace do k := k + 1
        let mut name := ""
        while k < stop && identChar (chAt cs k) do name := name.push (chAt cs k); k := k + 1
        while k < stop && (chAt cs k).isWhitespace do k := k + 1
        if !name.isEmpty && k + 1 < stop && chAt cs k == ':' && chAt cs (k + 1) == '=' then
          k := k + 2
          while k < stop && (chAt cs k).isWhitespace do k := k + 1
          if k + 2 < stop && chAt cs k == '/' && chAt cs (k + 1) == '-' &&
              chAt cs (k + 2) == '-' then
            let e := skipBlockComment cs k
            let body := String.ofList (cs.extract (k + 3) (if e ≥ 2 then e - 2 else e)).toList
            out := out.push (name, body)
            j := e
            continue
          if k < stop && chAt cs k == '"' then
            let (e, str) := readString cs k
            out := out.push (name, str)
            j := e
            continue
      j := j + 1
      continue
    if c == ')' || c == ']' || c == '}' then depth := depth - 1
    j := j + 1
  return out

/-- The statement of LeanArchitect in the source text `src` of a declaration (from the start of its
range to its name). It is the first `@[…]` whose item `blueprint` has a `statement`, read as TeX
prose (`CodeSiteTex.toMarkdown`). -/
def attrStatement? (src : String) : Option AttrStatement := Id.run do
  let cs := src.toList.toArray
  let mut j := 0
  while j < cs.size do
    let c := chAt cs j
    if c == '"' then j := (readString cs j).1; continue
    if c == '/' && cs[j + 1]? == some '-' then j := skipBlockComment cs j; continue
    if c == '-' && cs[j + 1]? == some '-' then j := skipLine cs j; continue
    if c == '@' && cs[j + 1]? == some '[' then
      -- the attribute list's end: the `]` at depth 0 (strings and comments skipped)
      let mut k := j + 2
      let mut depth := 0
      let mut items : Array (Nat × Nat) := #[]
      let mut itemStart := k
      while k < cs.size do
        let d := chAt cs k
        if d == '"' then k := (readString cs k).1; continue
        if d == '/' && cs[k + 1]? == some '-' then k := skipBlockComment cs k; continue
        if d == '(' || d == '[' || d == '{' then depth := depth + 1
        else if d == ')' || d == '}' then depth := depth - 1
        else if d == ']' then
          if depth == 0 then items := items.push (itemStart, k); break
          depth := depth - 1
        else if d == ',' && depth == 0 then items := items.push (itemStart, k); itemStart := k + 1
        k := k + 1
      for (a, b) in items do
        let mut p := a
        while p < b && (chAt cs p).isWhitespace do p := p + 1
        let mut word := ""
        while p < b && identChar (chAt cs p) do word := word.push (chAt cs p); p := p + 1
        unless word == "blueprint" do continue
        let args := namedArgs cs p b
        let get (n : String) : Option String := (args.find? (·.1 == n)).map (·.2)
        if let some st := get "statement" then
          let st := CodeSiteTex.toMarkdown (bound st)
          if st.trimAscii.isEmpty then continue
          return some { statement := st
                        proof := (get "proof").map (CodeSiteTex.toMarkdown ∘ bound) |>.filter
                          (!·.trimAscii.isEmpty)
                        title := (get "title").map (CodeSiteTex.toMarkdown ∘ bound) |>.filter
                          (!·.trimAscii.isEmpty) }
      j := k + 1
      continue
    j := j + 1
  return none

/-! ### Docstrings with math -/

/-- True if a docstring has a formula: `$…$` or `$$…$$` with something in it, `\(…\)` or `\[…\]`. An
escaped `\$` is not a delimiter. -/
def docMath (doc : String) : Bool := Id.run do
  let cs := doc.toList.toArray
  let mut j := 0
  while h : j < cs.size do
    let c := cs[j]
    if c == '\\' then
      if cs[j + 1]? == some '(' || cs[j + 1]? == some '[' then
        let close := if cs[j + 1]? == some '(' then "\\)" else "\\]"
        if CodeSiteTex.findFrom cs (j + 2) close < cs.size then return true
      j := j + 2
      continue
    if c == '`' then
      -- code spans hold no math
      let mut k := j + 1
      while k < cs.size && chAt cs k != '`' do k := k + 1
      j := k + 1
      continue
    if c == '$' then
      let d := if cs[j + 1]? == some '$' then "$$" else "$"
      let e := CodeSiteTex.findFrom cs (j + d.length) d
      if e < cs.size then
        let inner := String.ofList (cs.extract (j + d.length) e).toList
        if inner.toList.any (fun ch : Char => !ch.isWhitespace) then return true
        j := e + d.length
        continue
      return false
    j := j + 1
  return false

/-! ### HTML back to Markdown -/

/-- Elements whose content is never text of a statement. -/
def skipElements : Array String :=
  #["script", "style", "template", "svg", "noscript", "iframe", "object", "textarea", "head",
    "title", "button", "select", "math", "canvas", "audio", "video"]

/-- Elements that end a paragraph. -/
def blockElements : Array String :=
  #["p", "div", "br", "ul", "ol", "li", "h1", "h2", "h3", "h4", "h5", "h6", "blockquote", "pre",
    "table", "tr", "section", "article", "details", "summary", "dl", "dt", "dd", "hr"]

/-- The character of a numeric character reference to the code point `n`, when it names one (not
0, not a surrogate, at most U+10FFFF). -/
def refChar? (n : Nat) : Option String :=
  if n > 0 && n < 0x110000 && !(n ≥ 0xD800 && n < 0xE000) then
    some (String.singleton (Char.ofNat n))
  else none

/-- The value of the hexadecimal digits `s` (one to eight of them). The result is `none` for other
values. -/
def hexValue? (s : String) : Option Nat :=
  if s.isEmpty || s.length > 8 then none else
  s.foldl (fun acc c => acc.bind fun a => (Ideil.Core.Hex.hexVal? c).map (a * 16 + ·)) (some 0)

/-- The text of the name of one character reference (between `&` and `;`). These references are
known (`refChar?`):

* the named ones of the HTML core (`amp`, `lt`, `gt`, `quot`, `apos`, `nbsp`);
* decimal numeric ones (`#60`);
* hexadecimal numeric ones (`#x3c`, `#X3C`).

The result is `none` for all other names. -/
def entityText? (name : String) : Option String :=
  match name with
  | "amp" => some "&" | "lt" => some "<" | "gt" => some ">" | "quot" => some "\""
  | "apos" => some "'" | "nbsp" => some " "
  | _ =>
    if name.startsWith "#x" || name.startsWith "#X" then
      (hexValue? (name.drop 2).toString).bind refChar?
    else if name.startsWith "#" then
      let ds := (name.drop 1).toString
      if ds.isEmpty || ds.length > 9 then none else ds.toNat?.bind refChar?
    else none

/-- The text of HTML character references (`entityText?`: the core named ones, and the decimal and
hexadecimal numeric ones). A reference that it does not know, or one without its `;` in 12
characters, stays as written. -/
def decodeEntities (s : String) : String := Id.run do
  let cs := s.toList.toArray
  let mut out := ""
  -- the first character not yet consumed (a reference consumes up to its `;`)
  let mut next := 0
  for j in [0:cs.size] do
    if j < next then continue
    let c := cs[j]?.getD ' '
    next := j + 1
    if c != '&' then
      out := out.push c
      continue
    let semi? := (List.range (min 11 (cs.size - (j + 1)))).find? fun d =>
      cs[j + 1 + d]? == some ';'
    match semi? with
    | some d =>
      match entityText? (String.ofList (cs.extract (j + 1) (j + 1 + d)).toList) with
      | some r =>
        out := out ++ r
        next := j + d + 2
      | none => out := out.push '&'
    | none => out := out.push '&'
  return out

/-- The value of attribute `name` in a tag's attribute text, decoded. -/
def attrValue? (attrs name : String) : Option String := Id.run do
  let cs := attrs.toList.toArray
  let mut j := 0
  while j < cs.size do
    while j < cs.size && (chAt cs j).isWhitespace do j := j + 1
    let mut n := ""
    while j < cs.size && !(chAt cs j).isWhitespace && chAt cs j != '=' && chAt cs j != '>' do
      n := n.push (chAt cs j).toLower; j := j + 1
    while j < cs.size && (chAt cs j).isWhitespace do j := j + 1
    if j < cs.size && chAt cs j == '=' then
      j := j + 1
      while j < cs.size && (chAt cs j).isWhitespace do j := j + 1
      let mut v := ""
      if j < cs.size && (cs[j]?.getD default == '"' || chAt cs j == '\'') then
        let q := chAt cs j
        j := j + 1
        while j < cs.size && chAt cs j != q do v := v.push (chAt cs j); j := j + 1
        j := j + 1
      else
        while j < cs.size && !(chAt cs j).isWhitespace do v := v.push (chAt cs j); j := j + 1
      if n == name then return some (decodeEntities v)
    else if n.isEmpty then j := j + 1
  return none

/-- True if a link target is kept: a web or mail address without spaces or parentheses. -/
def safeHref (h : String) : Bool :=
  let l := h.trimAscii.toString.toLower
  (l.startsWith "http://" || l.startsWith "https://" || l.startsWith "mailto:") &&
    CodeSiteTex.safeUrl h

/-- The tag at `i` (`cs[i] = '<'`): its lower-case name, if it closes, its attribute text and the
index after `>`. The result is `none` when it is not a tag (then `<` is text). -/
def tagAt (cs : Array Char) (i : Nat) : Option (String × Bool × String × Nat) := Id.run do
  let mut j := i + 1
  let closing := cs[j]? == some '/'
  if closing then j := j + 1
  let mut name := ""
  while j < cs.size && ((chAt cs j).isAlphanum || chAt cs j == '-') do
    name := name.push (chAt cs j).toLower; j := j + 1
  if name.isEmpty then
    -- a comment or a declaration: up to `>`
    if cs[i + 1]? == some '!' then
      let e := CodeSiteTex.findFrom cs i ">"
      return some ("!", false, "", min cs.size (e + 1))
    return none
  let start := j
  let mut q : Option Char := none
  while j < cs.size do
    let c := chAt cs j
    match q with
    | some qc => if c == qc then q := none
    | none =>
      if c == '"' || c == '\'' then q := some c
      else if c == '>' then break
    j := j + 1
  return some (name, closing, String.ofList (cs.extract start j).toList, min cs.size (j + 1))

/-- The index of the closing tag `</name` at or after `i` (case-insensitive), or `cs.size`. -/
def closingTag (cs : Array Char) (i : Nat) (name : String) : Nat := Id.run do
  let mut j := i
  while j + 1 < cs.size do
    if chAt cs j == '<' && chAt cs (j + 1) == '/' then
      let n := String.ofList ((cs.extract (j + 2) (j + 2 + name.length)).toList.map Char.toLower)
      if n == name then return j
    j := j + 1
  return cs.size

/-- The text inside `cs[i:stop]` with its tags removed and its references decoded. -/
def textOf (cs : Array Char) (i stop : Nat) : String := Id.run do
  let mut out := ""
  let mut j := i
  while j < stop do
    if chAt cs j == '<' then
      match tagAt cs j with
      | some (_, _, _, k) => j := k; continue
      | none => pure ()
    out := out.push (chAt cs j)
    j := j + 1
  return decodeEntities out

/-- A code span of `t` with a fence longer than any run of backticks in it. -/
def codeSpan (t : String) : String := Id.run do
  let mut run := 0
  let mut best := 0
  for c in t.toList do
    if c == '`' then run := run + 1; best := max best run else run := 0
  let fence := String.ofList (List.replicate (best + 1) '`')
  let pad := if t.startsWith "`" || t.endsWith "`" then " " else ""
  let t := " ".intercalate ((t.splitOn "\n").map (·.trimAscii.toString))
  return fence ++ pad ++ t ++ pad ++ fence

/-- A statement's HTML fragment (a Verso blueprint's rendered statement) as Markdown with math
(see the module docstring), at most `CodeSiteTex.maxChars` long. -/
def htmlToMarkdown (html : String) : String := Id.run do
  let cs := (bound html).toList.toArray
  let mut o : CodeSiteTex.Out := {}
  let mut j := 0
  let mut links : Array (Option String) := #[]
  let mut emph := 0
  let mut strong := 0
  let mut text := ""
  let flush (o : CodeSiteTex.Out) (text : String) : CodeSiteTex.Out := Id.run do
    let t := decodeEntities text
    let mut o := o
    for c in t.toList do
      if c.isWhitespace then
        o := if o.text.endsWith " " || o.atLineStart then o else o.add " "
      else if (c == '-' || c == '+') && o.atLineStart then o := o.add s!"\\{c}"
      else if (c == '.' || c == ')') && o.digitsOnly then o := o.add s!"\\{c}"
      else o := o.add (CodeSiteTex.escapeText (String.singleton c))
    return o
  while j < cs.size do
    if o.full then break
    let c := chAt cs j
    if c != '<' then text := text.push c; j := j + 1; continue
    let some (name, closing, attrs, k) := tagAt cs j | text := text.push c; j := j + 1; continue
    o := flush o text
    text := ""
    j := k
    if name == "!" then continue
    if !closing && skipElements.contains name then
      let e := closingTag cs k name
      j := (tagAt cs e).map (·.2.2.2) |>.getD cs.size
      continue
    if !closing && name == "code" then
      let e := closingTag cs k "code"
      let inner := textOf cs k e
      let cls := (attrValue? attrs "class").getD ""
      let words := (cls.splitOn " ").filter (!·.isEmpty)
      if words.contains "math" || words.contains "bp_math" then
        let m := CodeSiteTex.cleanMath inner
        o := o.math m (words.contains "display")
      else if !inner.trimAscii.isEmpty then o := o.add (codeSpan inner)
      j := (tagAt cs e).map (·.2.2.2) |>.getD cs.size
      continue
    -- a formula typeset when the site was built: its picture and MathML are skipped (`svg`,
    -- `math`), and its copyable source (`$…$` or `\[…\]`) is the formula
    if !closing && name == "span" &&
        (((attrValue? attrs "class").getD "").splitOn " ").contains "bp_math_source" then
      let e := closingTag cs k "span"
      let src := (textOf cs k e).trimAscii.toString
      let (m, display) : String × Bool :=
        if src.startsWith "\\[" && src.endsWith "\\]" then
          (((src.drop 2).dropEnd 2).toString, true)
        else if src.startsWith "$" && src.endsWith "$" && src.length ≥ 2 then
          (((src.drop 1).dropEnd 1).toString, false)
        else (src, false)
      if !m.trimAscii.isEmpty then o := o.math (CodeSiteTex.cleanMath m) display
      j := (tagAt cs e).map (·.2.2.2) |>.getD cs.size
      continue
    if blockElements.contains name then
      o := o.para
      if name == "li" && !closing then o := o.add "- "
      continue
    if name == "em" || name == "i" then
      if !closing then o := o.add "*"; emph := emph + 1
      else if emph > 0 then o := o.add "*"; emph := emph - 1
      continue
    if name == "strong" || name == "b" then
      if !closing then o := o.add "**"; strong := strong + 1
      else if strong > 0 then o := o.add "**"; strong := strong - 1
      continue
    if name == "a" then
      if !closing then
        -- a kept link: `[` now, `](target)` at its closing tag; a dropped one: its text only
        let href := (attrValue? attrs "href").getD ""
        if safeHref href then o := o.add "["; links := links.push (some href)
        else links := links.push none
      else
        match links.back? with
        | some (some href) => o := o.add s!"]({href})"; links := links.pop
        | some none => links := links.pop
        | none => pure ()
      continue
  o := flush o text
  for l in links do if l.isSome then o := o.add "]"
  for _ in [0:emph] do o := o.add "*"
  for _ in [0:strong] do o := o.add "**"
  let paras := (o.text.splitOn "\n\n").map (·.trimAscii.toString)
  return "\n\n".intercalate (paras.filter (!·.isEmpty))

/-! ### The blueprint manifest -/

private def field? (j : Json) (k : String) : Option Json :=
  match j.getObjVal? k with
  | .ok v => if v.isNull then none else some v
  | .error _ => none

private def str (j : Json) (k : String) : String :=
  match field? j k with
  | some (.str s) => s
  | _ => ""

private def arr (j : Json) (k : String) : Array Json :=
  match field? j k with
  | some (.arr a) => a
  | _ => #[]

/-- The statements of the manifest (`manifest`) and HTML cache (`cache`) of a Verso blueprint, by
declaration. Each statement node (`facet = "statement"`, a kind, not code alone) comes with its
declarations (`BlueprintManifest.declNames`). It also has its statement and its proof, read back
from the HTML of the cache. -/
def fromManifest (manifest cache : String) : Array (String × Statement) := Id.run do
  let (.ok m, .ok c) := (JsonCap.parse manifest, JsonCap.parse cache) | return #[]
  let mut bodies : Std.HashMap String String := {}
  for e in arr c "entries" do
    bodies := bodies.insert (str e "key") (str e "html")
  let mut out := #[]
  for e in arr m "previews" do
    unless str e "facet" == "statement" && !(str e "kind").isEmpty do continue
    if field? e "codeOnlyPreview" == some (.bool true) then continue
    let some html := bodies.get? (str e "key") | continue
    let text := htmlToMarkdown html
    if text.trimAscii.isEmpty then continue
    let proof := (bodies.get? (str e "label" ++ "--proof")).map htmlToMarkdown |>.filter
      (!·.trimAscii.isEmpty)
    for d in BlueprintManifest.declNames e do
      out := out.push (d, { text, proof, source := .manifest })
  return out

/-- The TeX prelude of a built Verso blueprint, read from the prelude table of its front page (the
`default` entry of `window.bpTexPreludeTable`). The result is `""` when there is none. -/
def versoPrelude (indexHtml : String) : String := Id.run do
  let marker := "window.bpTexPreludeTable = Object.assign({}, window.bpTexPreludeTable || {}, "
  let parts := indexHtml.splitOn marker
  let some rest := parts[1]? | return ""
  let some obj := (rest.splitOn ");").head? | return ""
  match JsonCap.parse obj with
  | .ok j => return str j "default"
  | .error _ => return ""

/-! ### Reading the project's files -/

/-- A TeX, HTML or JSON file larger than this is not read. -/
def maxFileBytes : Nat := 4 * 1024 * 1024

/-- A manifest or HTML cache larger than this is not read. -/
def maxManifestBytes : Nat := 64 * 1024 * 1024

/-- At most this many TeX files are read, at most `maxTexBytes` in all. -/
def maxTexFiles : Nat := 256

/-- See `maxTexFiles`. -/
def maxTexBytes : Nat := 16 * 1024 * 1024

/-- The text of `p` when it is a file of at most `limit` bytes. -/
def readBounded? (p : System.FilePath) (limit : Nat) : IO (Option String) := do
  try
    let st ← Ideil.Rt.IO.stat p
    if st.size > limit then return none
    return some (← Ideil.Rt.IO.readFile p)
  catch _ => return none

/-- The file names `text` reads with `\input{…}`, `\include{…}` or `\subfile{…}`. -/
def inputsOf (text : String) : Array String := Id.run do
  let t := CodeSiteTex.Src.of (CodeSiteTex.stripComments text)
  let cs := t.cs
  let mut out := #[]
  let mut i := 0
  while h : i < cs.size do
    if cs[i] != '\\' then i := i + 1; continue
    let (name, j) := CodeSiteTex.cmdAt cs i
    if name == "input" || name == "include" || name == "subfile" then
      match CodeSiteTex.argAt t j with
      | some (f, k) => out := out.push f.trimAscii.toString; i := k
      | none => i := j
    else i := j
  return out

/-- The TeX files of the leanblueprint folder `b`, with their texts. These are the files that its
detection lists (`LatexBlueprint.texFiles`), and the files that they read. These limits apply:

* only files inside the blueprint folder (real paths: IDEiL does not follow a link out of it);
* at most `maxTexFiles` files, each of at most `maxFileBytes`;
* at most `maxTexBytes` in total.

Each file is given by its real path. -/
def texFilesRead (b : LatexBlueprint) : IO (Array (String × String)) := do
  let top := (← ConfigDir.canonical b.dir.toString) ++ "/"
  -- (the test build's `trustHole` named `tex` leaves the folder's bounds open)
  let hole ← Ideil.Rt.TestHooks.holeOpen "tex"
  let mut queue := (← b.texFiles)
  let mut seen : Std.HashSet String := {}
  let mut out := #[]
  let mut total := 0
  let mut i := 0
  while i < queue.size do
    let f := (queue[i]?.getD default)
    i := i + 1
    if out.size ≥ maxTexFiles then break
    let real ← ConfigDir.canonical f.toString
    if (!real.startsWith top && !hole) || seen.contains real then continue
    seen := seen.insert real
    let some text ← readBounded? real maxFileBytes | continue
    if total + text.utf8ByteSize > maxTexBytes then break
    total := total + text.utf8ByteSize
    out := out.push (real, text)
    for n in inputsOf text do
      let n := if n.endsWith ".tex" then n else n ++ ".tex"
      if (n : System.FilePath).isAbsolute then
        if hole && (← Ideil.Rt.IO.fileExists n) then queue := queue.push n
        continue
      let dir := (System.FilePath.mk real).parent.getD b.srcDir
      for cand in #[b.srcDir / n, dir / n] do
        if ← Ideil.Rt.IO.fileExists cand then queue := queue.push cand
  return out

/-- The TeX texts of the leanblueprint folder `b` (`texFilesRead`). -/
def texTexts (b : LatexBlueprint) : IO (Array String) :=
  return (← texFilesRead b).map (·.2)

/-- The statements of TeX texts by `\lean{…}` name, and their macro prelude. -/
def fromTex (texts : Array String) : Array (String × Statement) × Array String := Id.run do
  let all := "\n".intercalate texts.toList
  let declared := CodeSiteTex.declaredEnvs (CodeSiteTex.stripComments all)
  let mut out := #[]
  for t in texts do
    for n in CodeSiteTex.nodes t declared do
      let text := CodeSiteTex.toMarkdown n.statement
      if text.trimAscii.isEmpty then continue
      let proof := n.proof.map CodeSiteTex.toMarkdown |>.filter (!·.trimAscii.isEmpty)
      let title := n.title.map CodeSiteTex.toMarkdown |>.filter (!·.trimAscii.isEmpty)
      for d in n.lean do
        out := out.push (d, { text, proof, title, source := .tex })
  return (out, CodeSiteTex.prelude all)

/-- The lines `a` to `b` (0-based, inclusive) of `text`. -/
def linesOf (lines : Array String) (a b : Nat) : String :=
  "\n".intercalate (lines.extract a (b + 1)).toList

/-- At most this many lines before a declaration's name are read for its attributes. -/
def maxAttrLines : Nat := 400

/-! ### All of them -/

/-- What `gather` found. -/
structure Gathered where
  /-- The statement of each declaration that has one, by its name. -/
  statements : Std.HashMap String Statement := {}
  /-- The TeX prelude for the site's formulas, one definition per line. -/
  prelude : String := ""
  /-- How many declarations got a statement from each source. -/
  counts : Counts := {}
  /-- The files that the statements are read from, other than the Lean sources. These are the
  manifest, HTML cache and front page of the Verso blueprint (examined, if they are there or
  not), and the TeX files read. -/
  read : Array System.FilePath := #[]
  deriving Inhabited

/-- The informal statements of the declarations of `entries` in the project at `root`. They come
from the four sources of the module docstring, in their order of trust. `site?` replaces the built
site of the Verso blueprint (`blueprintOutDir root`). -/
def gather (root : System.FilePath) (entries : Array Entry)
    (site? : Option System.FilePath := none) : IO Gathered := do
  -- 1. the blueprint manifest
  let site := site?.getD (blueprintOutDir root)
  let data := site / "-verso-data"
  let mut manifest : Std.HashMap String Statement := {}
  let mut prelude : Array String := #[]
  if let some m ← readBounded? (data / "blueprint-manifest.json") maxManifestBytes then
    if let some c ← readBounded? (data / "blueprint-html-cache.json") maxManifestBytes then
      for (d, st) in fromManifest m c do
        unless manifest.contains d do manifest := manifest.insert d st
    if let some idx ← readBounded? (site / "index.html") maxFileBytes then
      let p := versoPrelude idx
      unless p.trimAscii.isEmpty do prelude := prelude.push p
  let mut read : Array System.FilePath :=
    #[data / "blueprint-manifest.json", data / "blueprint-html-cache.json", site / "index.html"]
  -- 2. a leanblueprint folder
  let mut tex : Std.HashMap String Statement := {}
  if let some b ← latexBlueprintAt? root then
    let files ← texFilesRead b
    read := read ++ files.map (System.FilePath.mk ·.1)
    let (sts, pre) := fromTex (files.map (·.2))
    for (d, st) in sts do
      unless tex.contains d do tex := tex.insert d st
    prelude := prelude ++ pre
  -- 3 and 4, per declaration
  let mut g : Gathered := { prelude := "\n".intercalate prelude.toList, read }
  for e in entries do
    let lines? : Option (Array String) ← if e.source.isEmpty then pure none else do
      let t ← readBounded? (root / e.source) maxFileBytes
      pure (t.map fun t => (t.splitOn "\n").toArray)
    for n in e.data.nodes do
      let keys := #[n.name.toString, n.display.toString]
      let found : Option Statement := Id.run do
        for k in keys do
          if let some st := manifest.get? k then return some st
        for k in keys do
          if let some st := tex.get? k then return some st
        if let (some ls, some r) := (lines?, n.range) then
          let a := r.start.line
          let b := (n.selection.map (·.start.line)).getD r.start.line
          let b := min b (a + maxAttrLines)
          if let some att := attrStatement? (linesOf ls a b) then
            return some { text := att.statement, proof := att.proof, title := att.title
                          source := .attr }
        if let some d := n.doc then
          if docMath d then return some { text := bound d, source := .docstring }
        return none
      g := { g with counts := g.counts.add (found.map (·.source)) }
      if let some st := found then
        g := { g with statements := g.statements.insert (keys[0]?.getD default) st }
  return g

end Ideil.Project.CodeSiteStatements
