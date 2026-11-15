/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.CodeSiteStatements
import Ideil.Project.TexMacros
import Ideil.UI.TexMath
import LeanTests.Fuzz.Harness

/-!
# Fuzz targets: the informal statements a generated site reads from a project

The readers of `Ideil.Project.CodeSiteTex` and `Ideil.Project.CodeSiteStatements` take the
project's own text (a leanblueprint folder's TeX, the docstrings inside `@[blueprint …]`, a built
Verso blueprint's HTML) and write Markdown for the site generator. Each target checks that a
reader ends on any input, stays within its length bound, and writes no character a Markdown
reader would take as HTML (`<` outside a formula is always escaped). The editor's reader of a
project's TeX macros (`Ideil.Project.TexMacros`) is checked likewise: it ends on any Lean or TeX
text, keeps within its caps, and a formula laid out with what it found ends.
-/

namespace LeanTests.Fuzz.Statements

open Ideil.Project LeanTests.Fuzz

/-- Whether every `<` of Markdown `md` outside a `$…$` formula and a code span is escaped
(`\<`). A code span runs from a run of backticks to the next run of the same length. -/
def noRawTag (md : String) : Bool := Id.run do
  let cs := md.toList.toArray
  let run (i : Nat) : Nat := Id.run do
    let mut k := i
    while k < cs.size && cs[k]! == '`' do k := k + 1
    return k - i
  let mut inMath := false
  let mut j := 0
  while h : j < cs.size do
    let c := cs[j]
    if c == '\\' && !inMath then j := j + 2; continue
    if c == '`' && !inMath then
      let n := run j
      -- the closing run of the same length, if any
      let mut k := j + n
      let mut closed := false
      while k < cs.size do
        if cs[k]! == '`' then
          let m := run k
          if m == n then closed := true; k := k + m; break
          k := k + m
        else k := k + 1
      j := if closed then k else j + n
      continue
    if c == '$' then
      inMath := !inMath
      j := if cs[j + 1]? == some '$' then j + 2 else j + 1
      continue
    else if c == '<' && !inMath then return false
    j := j + 1
  return true

/-- The TeX tokens the generator mixes. -/
def texToks : Array String :=
  chars "{}[]$\\%~-`'& \n_^#*<>.1" ++
    #["\\begin{theorem}", "\\end{theorem}", "\\begin{proof}", "\\end{proof}", "\\begin{align*}",
      "\\end{align*}", "\\begin{itemize}", "\\item", "\\end{itemize}", "\\lean{A.b}", "\\uses{x}",
      "\\label{l}", "\\leanok", "\\emph{", "\\textbf{", "\\href{", "javascript:x}", "\\url{",
      "\\newcommand{\\R}{\\mathbb{R}}", "\\newcommand", "\\DeclareMathOperator", "\\def\\x#1{",
      "\\let\\a\\b", "$$", "\\[", "\\]", "\\(", "\\)", "\\cite[p]{k}", "\\ref{", "<script>",
      "\\\\", "\\input{../x}", "\\newtheorem{t}{T}", "--", "``", "''", "\\'e", "1. ", "- "]

/-- TeX: `toMarkdown`, `nodes` and `prelude` end on any text; the Markdown is bounded and has no
raw `<` outside formulas. -/
private def texStatement : Target := .pure "tex-statement"
  "CodeSiteTex.toMarkdown / nodes / prelude: total, bounded, no raw < outside math"
  (Gen.tokens texToks 120) fun b =>
    let t := text b
    let md := CodeSiteTex.toMarkdown t
    let ns := CodeSiteTex.nodes t
    let pre := CodeSiteTex.prelude t
    firstFail [
      fun _ => expect (md.length ≤ CodeSiteTex.maxChars) fun _ => s!"length {md.length}",
      fun _ => expect (noRawTag md) fun _ => s!"raw < in {md.quote}",
      fun _ => expect (ns.all fun n => noRawTag (CodeSiteTex.toMarkdown n.statement))
        fun _ => "a node's statement has a raw <",
      fun _ => expect (pre.size ≤ CodeSiteTex.maxMacros) fun _ => s!"{pre.size} macros"]

/-- The Lean and TeX tokens of a project's macro files. -/
def macroToks : Array String :=
  texToks ++ #["tex_prelude ", "tex_prelude r#\"", "\"#", "r##\"", "\"##", "\"", "\\\"",
    "\n", "\ntex_prelude \"", "\\newcommand{\\Q}{\\mathbb{Q}}", "\\def\\a{\\a\\a}",
    "\\def\\b{\\a}", "\\x", "#1", "#2", "[2]", "[x]", "\\renewcommand", "\\providecommand*"]

/-- The project's TeX macros: `preludeChunks` and `macrosOf` end on any text and keep their caps
(chunks, definitions, names, bodies, each name once), and a formula using the macros found is laid
out or rejected (it ends). -/
private def texMacros : Target := .pure "tex-macros"
  "TexMacros.preludeChunks / macrosOf: total, within the caps; a formula with them ends"
  (Gen.tokens macroToks 120) fun b =>
    let t := text b
    let chunks := TexMacros.preludeChunks t
    let ms := TexMacros.macrosOf (#[t] ++ chunks)
    let names := ms.map (·.1)
    let laid := match Ideil.UI.TexMath.layout "\\Q\\a\\b\\x{1}{2}" false {} ms with
      | .ok _ => true
      | .error m => !m.isEmpty
    firstFail [
      fun _ => expect (chunks.size ≤ TexMacros.maxChunks) fun _ => s!"{chunks.size} chunks",
      fun _ => expect (ms.size ≤ TexMacros.maxMacros) fun _ => s!"{ms.size} macros",
      fun _ => expect
        (ms.all fun (n, body) => TexMacros.nameOk n && body.length ≤ TexMacros.maxBody)
        fun _ => s!"a name or body over the caps in {ms}",
      fun _ => expect (names.toList.eraseDups.length == names.size)
        fun _ => s!"a name twice: {names}",
      fun _ => expect laid fun _ => "a rejected formula without its message"]

/-- The Lean tokens of an attribute. -/
def attrToks : Array String :=
  chars "@[]()\" ,:=-/\n\\$<" ++
    #["@[blueprint", "(statement := /--", "-/)", "(proof := /--", "(title := \"", "/-", "-/",
      "--", "\"]\"", "theorem t : True := trivial", "$x$", "\\R", "<script>", "/--", "]"]

/-- Attributes: `attrStatement?` and `docMath` end on any source text; a statement found is
bounded Markdown without raw `<`. -/
private def attrStatement : Target := .pure "attr-statement"
  "CodeSiteStatements.attrStatement? / docMath: total; a statement is bounded, no raw <"
  (Gen.tokens attrToks 80) fun b =>
    let t := text b
    let _ := CodeSiteStatements.docMath t
    match CodeSiteStatements.attrStatement? t with
    | some a => firstFail [
        fun _ => expect (noRawTag a.statement && (a.proof.all noRawTag) && (a.title.all noRawTag))
          fun _ => s!"raw < in {a.statement.quote}",
        fun _ => expect (a.statement.length ≤ CodeSiteTex.maxChars) fun _ => "too long"]
    | none => none

/-- The HTML tokens of a rendered statement. -/
def htmlToks : Array String :=
  chars "<>/=\"' &;#x\n$" ++
    #["<p>", "</p>", "<code class=\"bp_math inline\">", "<code class=\"math display\">",
      "</code>", "<script>", "</script>", "<a href=\"https://x.org\">", "<a href=\"javascript:y\">",
      "</a>", "<em>", "</em>", "<strong>", "<li>", "<!--", "-->", "&lt;", "&amp;", "&#60;",
      "&#x3c;", "&#0;", "&#1114112;", "<img src=x onerror=y>", "<svg>", "</svg>", "`"]

/-- HTML: `htmlToMarkdown` ends on any fragment; the Markdown is bounded and has no raw `<`
outside formulas. -/
private def htmlStatement : Target := .pure "html-statement"
  "CodeSiteStatements.htmlToMarkdown: total, bounded, no raw < outside math"
  (Gen.tokens htmlToks 100) fun b =>
    let md := CodeSiteStatements.htmlToMarkdown (text b)
    firstFail [
      fun _ => expect (md.length ≤ CodeSiteTex.maxChars + 16) fun _ => s!"length {md.length}",
      fun _ => expect (noRawTag md) fun _ => s!"raw < in {md.quote}"]

/-- The targets of this module. -/
def targets : List Target := [texStatement, texMacros, attrStatement, htmlStatement]

end LeanTests.Fuzz.Statements
