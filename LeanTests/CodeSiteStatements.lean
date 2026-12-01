/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.App
import Ideil.Project.CodeSiteStatements
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.CodeSiteUi
import Ideil.UI.Panel

/-!
# Informal statements of generated sites, and page declarations after a rebuild

Run from `LeanTests/Gui.lean`'s `main`:

1. **TeX** (`Ideil.Project.CodeSiteTex`): leanblueprint's statement environments with their
   title, label, `\lean` names, `\uses` and proof; macros as KaTeX definitions; prose to Markdown
   with its formulas kept, display environments wrapped, emphasis, lists, links, comments dropped
   and every Markdown-active character of the prose escaped; hostile and degenerate inputs (an
   unclosed brace, deep nesting, a script, a `javascript:` link, `$` inside a formula).
2. **Attributes and docstrings**: LeanArchitect's `@[blueprint (statement := …)]` read past
   strings and comments; which docstrings have math.
3. **A Verso blueprint's manifest**: the HTML of a statement back to Markdown (formulas, emphasis,
   links kept only to the web, scripts and other elements' text dropped, references decoded), the
   nodes matched to their declarations, the written blueprint's TeX prelude.
4. **Page declarations after a rebuild** (the web tab's `Lean` button): a Verso blueprint build
   that changed only the manifest, and a generated site's background regeneration, make the
   site's tabs read their page declarations again instead of keeping the old answer.
-/

namespace LeanTests.CodeSiteStatements

open LeanTests.Support (Check evs hasJob)
open Ideil.Project Ideil.UI

/-- Whether `s` contains `t`. -/
private def has (s t : String) : Bool := (s.splitOn t).length > 1

private def tex (check : Check) : IO Unit := do
  let ns := CodeSiteTex.nodes "\\begin{theorem}[Big]\\label{t}\\lean{A.b, A.c}\\leanok\\uses{x}\n\
    For $x$. % a comment with \\lean{Not.this}\n\\end{theorem}\n\\begin{proof}\\uses{y} Easy.\
    \\end{proof}\\begin{lemma}\\lean{L}\\end{lemma}\\begin{center}\\lean{Not.env}\\end{center}"
  check "statements tex: environments with title, label, Lean names, uses and proof"
    (ns.size == 2 && ns[0]!.title == some "Big" && ns[0]!.label == some "t" &&
      ns[0]!.lean == #["A.b", "A.c"] && ns[0]!.uses == #["x", "y"] &&
      ns[0]!.proof.any (has · "Easy") && !has ns[0]!.statement "Not.this" && ns[1]!.lean == #["L"])
    s!"{repr ns}"
  let custom := CodeSiteTex.nodes "\\newtheorem{mythm}{My}\\begin{mythm}\\lean{M}x\\end{mythm}"
  check "statements tex: an environment the text declares with \\newtheorem"
    (custom.map (·.lean) == #[#["M"]]) s!"{repr custom}"
  let pre := CodeSiteTex.prelude "\\newcommand{\\R}{\\mathbb{R}}\\newcommand\\abs[1]{|#1|}\
    \\DeclareMathOperator{\\li}{li}\\DeclareMathOperator*{\\am}{am}\\def\\f#1{x#1}\\let\\a\\b\
    \\newcommand{\\opt}[2][d]{#1}% \\newcommand{\\no}{x}"
  check "statements tex: macros as KaTeX definitions (\\def replaces KaTeX's own)"
    (pre == #["\\def\\R{\\mathbb{R}}", "\\def\\abs#1{|#1|}", "\\def\\li{\\operatorname{li}}",
      "\\def\\am{\\operatorname*{am}}", "\\def\\f#1{x#1}", "\\let\\a\\b"]) s!"{pre}"
  let md := CodeSiteTex.toMarkdown "If $f: \\R \\to \\C$ then\n\\begin{align*}a &= b\\end{align*}\
    \\emph{so} \\textbf{bold} a_b * c, \\cite[p]{K} \\ref{l} -- \\href{https://x.org}{site}\n\n\
    \\begin{itemize}\\item one\\item two\\end{itemize}"
  check "statements tex: prose to Markdown (math kept, emphasis, links, lists, escapes)"
    (has md "$f: \\R \\to \\C$" && has md "$$\\begin{align*}a &= b\\end{align*}$$" &&
      has md "*so*" && has md "**bold**" && has md "a\\_b \\* c" && has md "\\[K\\]" &&
      has md "[site](https://x.org)" && has md "\n\n- one\n\n- two" && has md "–") md
  let bad := CodeSiteTex.toMarkdown "<script>x</script> \\href{javascript:y}{t} $\\$a$ \
    \\url{a$b} 1. no list"
  check "statements tex: hostile prose stays text (escaped HTML, no script link, no $ in math)"
    (has bad "\\<script\\>" && !has bad "javascript" && has bad "$\\textdollar{}a$" &&
      !has bad "](a$b)") bad
  check "statements tex: a line that starts like a list item stays a paragraph"
    (CodeSiteTex.toMarkdown "1. one\n\n- two\n\n+ three" == "1\\. one\n\n\\- two\n\n\\+ three")
    (CodeSiteTex.toMarkdown "1. one\n\n- two\n\n+ three")
  let deep := String.join (List.replicate 5000 "{") ++ "x"
  let wide := String.join (List.replicate 3000 "\\begin{itemize}")
  check "statements tex: an unclosed brace, deep nesting and unclosed environments end"
    ((CodeSiteTex.toMarkdown deep).length ≤ CodeSiteTex.maxChars &&
      (CodeSiteTex.toMarkdown wide).length ≤ CodeSiteTex.maxChars &&
      (CodeSiteTex.nodes (String.join (List.replicate 3000 "\\begin{theorem}"))).size ≤ 1) ""
  check "statements tex: two formulas never join into a $$ delimiter"
    (!has (CodeSiteTex.toMarkdown "\\(a\\)$b$") "$$" &&
      !has (CodeSiteTex.toMarkdown "$a$\\emph{$b$}") "$$") ""

private def attrs (check : Check) : IO Unit := do
  let src := "/-- The docstring. -/\n@[simp, blueprint \"lbl\" (title := \"T ]\")\n\
    -- (statement := /-- commented out -/)\n  (statement := /-- For $x \\in \\R$,\n  \
    /- nested -/ done. -/) (proof := /-- Easy. -/)]\ntheorem t : True := trivial"
  let a := CodeSiteStatements.attrStatement? src
  check "statements attribute: LeanArchitect's statement, title and proof, past strings, comments"
    (a.any fun a => a.title == some "T \\]" && has a.statement "$x \\in \\R$" &&
      has a.statement "done." && !has a.statement "commented" && a.proof == some "Easy.")
    s!"{repr a}"
  check "statements attribute: none without a blueprint attribute or a statement"
    ((CodeSiteStatements.attrStatement? "@[simp] theorem t : True := trivial").isNone &&
      (CodeSiteStatements.attrStatement? "@[blueprint \"x\"] theorem t : True := trivial").isNone &&
      (CodeSiteStatements.attrStatement? "/-- @[blueprint (statement := /-- x -/)] -/").isNone) ""
  check "statements docstring: math is $…$, $$…$$, \\(…\\) or \\[…\\]; not in code, not $ $"
    (CodeSiteStatements.docMath "Sum $a+b$." && CodeSiteStatements.docMath "$$x$$" &&
      CodeSiteStatements.docMath "\\(x\\)" && !CodeSiteStatements.docMath "an empty $ $" &&
      !CodeSiteStatements.docMath "`$x$` in code" && !CodeSiteStatements.docMath "plain") ""

private def manifest (check : Check) : IO Unit := do
  let html := "<p>If <code class=\"bp_math inline\">a &lt; b</code> then <em>so</em>\n\
    <code class=\"bp_math display\">x^2</code> see <a href=\"https://x.org/a\">here</a> and \
    <a href=\"javascript:alert(1)\">there</a><script>alert(2)</script>\
    <span data-verso-hover=\"1\"><code>Nat</code></span> &amp; &#955;</p><ul><li>one</li></ul>"
  let md := CodeSiteStatements.htmlToMarkdown html
  check "statements manifest: HTML back to Markdown (formulas, emphasis, web links, code)"
    (has md "$a < b$" && has md "*so*" && has md "$$x^2$$" && has md "[here](https://x.org/a)" &&
      has md "there" && !has md "javascript" && !has md "alert(2)" && has md "`Nat`" &&
      has md "\\& λ" && has md "- one") md
  let static := "<p>Hence <span class=\"bp_math inline bp_math_static\" \
    data-bp-math-rendered=\"1\"><svg aria-hidden=\"true\"><title>q_k \\equiv 1</title>\
    <path d=\"M0 0\"/></svg><math class=\"bp_math_mathml\"><mi>q</mi><annotation>q_k\
    </annotation></math><span class=\"bp_math_source\" aria-hidden=\"true\">$q_k \\equiv 1$\
    </span></span> and <span class=\"bp_math display bp_math_static\"><svg></svg>\
    <span class=\"bp_math_source\" aria-hidden=\"true\">\\[a &lt; b\\]</span></span>.</p>"
  let smd := CodeSiteStatements.htmlToMarkdown static
  check "statements manifest: formulas typeset when the site was built, by their source"
    (has smd "$q_k \\equiv 1$" && has smd "$$a < b$$" && !has smd "M0 0" && !has smd "<mi>" &&
      !has smd "\\$" && !has smd "q_k\n") smd
  -- a formula kept in the page's templates leaves a reference with its source in the fragment
  let stored := "<p>Hence <code class=\"bp_math_ref bp_math inline\" data-bp-math-key=\"bpm-1f\" \
    data-bp-tex-prelude-id=\"default\">q_k \\equiv 1</code> and <code class=\"bp_math_ref bp_math \
    display\" data-bp-math-key=\"bpm-2e-3b\" data-bp-tex-prelude-id=\"default\">a &lt; b</code>, \
    beside <span class=\"bp_math inline bp_math_static\"><svg></svg><span \
    class=\"bp_math_source\" aria-hidden=\"true\">$c$</span></span>.</p>"
  let rmd := CodeSiteStatements.htmlToMarkdown stored
  check "statements manifest: references to stored formulas, by their source (none dropped)"
    (has rmd "$q_k \\equiv 1$" && has rmd "$$a < b$$" && has rmd "$c$" && !has rmd "bpm-" &&
      !has rmd "`q_k") rmd
  let m := "{\"previews\":[{\"facet\":\"statement\",\"kind\":\"lemma\",\"key\":\"n--statement\",\
    \"label\":\"n\",\"codeOnlyPreview\":false,\"codeData\":{\"externalDecls\":[{\"canonical\":\
    \"A.b\"}]}},{\"facet\":\"proof\",\"kind\":\"lemma\",\"key\":\"n--proof\",\"label\":\"n\"},\
    {\"facet\":\"statement\",\"kind\":\"lemma\",\"key\":\"c--statement\",\"label\":\"c\",\
    \"codeOnlyPreview\":true,\"codeData\":{\"externalDecls\":[{\"canonical\":\"C.d\"}]}}]}"
  let c := "{\"entries\":[{\"key\":\"n--statement\",\"html\":\"<p>Stated <code class=\\\"bp_math \
    inline\\\">x</code>.</p>\"},{\"key\":\"n--proof\",\"html\":\"<p>Proved.</p>\"},{\"key\":\
    \"c--statement\",\"html\":\"<p>code</p>\"}]}"
  let sts := CodeSiteStatements.fromManifest m c
  check "statements manifest: character references, decimal and hexadecimal, checked code points"
    (CodeSiteStatements.decodeEntities "&#x3c;&#X3E;&#60;&#0000060;&amp;&nbsp;" == "<><<& " &&
      CodeSiteStatements.decodeEntities "&#x0;&#xD800;&#x110000;&#xZZ;&bogus;&amp" ==
        "&#x0;&#xD800;&#x110000;&#xZZ;&bogus;&amp")
    (CodeSiteStatements.decodeEntities "&#x3c;&#X3E;&#60;&#0000060;&amp;&nbsp;")
  check "statements manifest: a node's statement and proof by its declarations; code alone skipped"
    (sts.size == 1 && sts[0]!.1 == "A.b" && sts[0]!.2.text == "Stated $x$." &&
      sts[0]!.2.proof == some "Proved." && sts[0]!.2.source == .manifest) s!"{repr sts}"
  let page := "<script>\n      window.bpTexPreludeTable = Object.assign({}, \
    window.bpTexPreludeTable || {}, {\"default\":\
    \"\\\\newcommand{\\\\N}{\\\\mathbb{N}}\"});</script>"
  check "statements manifest: the written blueprint's TeX prelude from its front page"
    (CodeSiteStatements.versoPrelude page == "\\newcommand{\\N}{\\mathbb{N}}" &&
      CodeSiteStatements.versoPrelude "<html></html>" == "") (CodeSiteStatements.versoPrelude page)
  let counts : CodeSiteStatements.Counts := { manifest := 3, attr := 2, missing := 4 }
  check "statements counts: the message line names each source found"
    (counts.line == "statements 3 from the blueprint, 2 from attributes, 4 without" &&
      ({ missing := 2 } : CodeSiteStatements.Counts).line == "no informal statements, 2 without")
    counts.line

/-- A Verso blueprint served at `base` from `dir`, its graph page in a web tab whose page
declarations were read (the node `n` documents `Old.decl`). -/
private def versoShown : State × Nat :=
  let base := "http://127.0.0.1:9/"
  let dir := "/w/_out/site/html-multi"
  let s : State :=
    { docs := #[{ doc := { path := "/w/a.lean" }, buf := Ideil.Core.Buffer.ofString "a\n" }],
      cols := 140, rows := 40, isGui := true }
  let s := { s with tree := FileTree.ofRoot "/w" "/" }.initTheme {}
  let s := { s with blueprint := { detected := true, outDir := dir, outExists := true },
                    site := { dir, url? := some base } }
  let url := base ++ "Dependency-Graph/#node=n"
  let page := base ++ "Dependency-Graph/"
  let (s, _) := s.openWebTab url "Blueprint"
  let id := (s.curWeb?.map (·.id)).getD 0
  let (s, _) := evs s [.app (.webEvent "done" id url)]
  let (s, _) := evs s [.app (.webDecls id page #[("node=n", #["Old.decl"])])]
  (s, id)

private def refresh (check : Check) : IO Unit := do
  let (s, id) := versoShown
  check "statements refresh: the graph page's declarations were read"
    ((s.curWeb?.map (·.declsPage)) != some "") ""
  -- a build that changed only the manifest: no page changed, the declarations are asked again
  let (s1, c1) := s.bpBuildEnded { seq := 1, exit := 0, pages := #[] }
  let w1 := s1.curWeb?.getD default
  check "statements refresh: a blueprint build's end makes the tab read its declarations again"
    (w1.declsPage.isEmpty && w1.decls.isEmpty &&
      hasJob c1 fun | .pageDecls i _ rel _ => i == id && rel == "Dependency-Graph/index.html"
                    | _ => false)
    s!"{repr c1}"
  -- Lean pressed now waits for the new answer, which then acts
  let (s2, c2) := s1.webLean w1
  let (_, c3) := evs s2 [.app (.webDecls id (WebTab.pageOf w1.url) #[("node=n", #["New.decl"])])]
  check "statements refresh: Lean after the rebuild jumps to the new declaration, not the old"
    (!hasJob c2 (· == .findDecl "/w" "Old.decl") && hasJob c3 (· == .findDecl "/w" "New.decl"))
    s!"{repr c2} {repr c3}"
  check "statements refresh: a failed build keeps the answer"
    (((s.bpBuildEnded { seq := 1, exit := 1 }).1.curWeb?.map (·.declsPage)) ==
      (s.curWeb?.map (·.declsPage))) ""
  -- a generated site regenerated in the background: its tabs read their declarations again
  let g := LeanTests.CodeSiteUi.shown
  let gid := (g.codeSiteTabs[0]?.map (·.id)).getD 0
  let (g, _) := evs g [.app (.codeSiteChecked "/w/proj" false (some LeanTests.CodeSiteUi.siteDir)
    (some (.rebuilt "A")))]
  let (_, cg) := evs g [.app (.codeSiteDone "/w/proj" true false "done"
    (some LeanTests.CodeSiteUi.siteDir))]
  check "statements refresh: a generated site's regeneration makes its tabs read them again"
    (hasJob cg fun | .pageDecls i .. => i == gid | _ => false) s!"{repr cg}"

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  tex check
  attrs check
  manifest check
  refresh check

end LeanTests.CodeSiteStatements
