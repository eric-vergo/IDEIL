/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.BookLinks
import Ideil.Project.ScratchFile
import Ideil.UI.RunWebJump
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.ScratchpadPanel
import Ideil.UI.Panel

/-!
# Open in Scratchpad: the bundled books' code-block links

Checks for the links `scripts/books-build.sh` writes into the books it builds
(`Ideil/Project/BookLinks.lean`) and for what IDEiL does with one (`RunWebJump`, the
Scratchpad), run from `LeanTests/Gui.lean`'s `main`:

1. percent-encoding (`Url.percentEncode`) and its round trip through `Url.percentDecode` and
   `RunWebJump.parse?`, for code with newlines, `%`, quotes and non-ASCII text;
2. the page rewrite on Verso's markup: one link per Lean code block, the code without the hover
   boxes inside the block, the references decoded, inline code left alone, the style before
   `</head>`, nothing added to a rewritten page, no link for an empty or an oversized block;
3. `lean:scratch/` links: refused when empty, too long or malformed;
4. the reducer, on a page of a bundled book served by the documentation server: a pressed link
   puts the code into the Scratchpad (newlines kept) without moving the focus and runs nothing;
   with a split the web tab stays active; the input row draws a newline as `⏎`; Enter does not
   run a page's code, the Scratchpad's Run sends it with its newlines, in the Lean file beside the
   book (`LeanTests/WebLinkSource.lean` has the pages it is refused from);
5. the history file keeps a multi-line command across a write and a read.

The scripted GUI flow `tests/gui/app-flows.sh books` does the same on a built book in the real app.
-/

namespace Books

open Ideil.Core Ideil.UI Ideil.Project
open LeanTests.Support (Check evs hasJob)

/-- A page in Verso's markup: a code block with an example's messages inside it (a hover box with
its own nested `code`), a tactic with its goal state, character references, and inline code. -/
def page : String :=
  "<html><head><title>T</title></head><body><p>Text with <code class=\"hl lean inline\">" ++
  "x</code>.</p><code class=\"hl lean block\" data-lean-context=\"c\"><span class=\"keyword " ++
  "token\">def</span><span class=\"inter-text\"> </span><span class=\"has-info information\">" ++
  "<span class=\"hover-container\"><span class=\"hover-info messages\"><code class=\"verso-" ++
  "message information\"><span class=\"text\">42</span></code></span></span><span>f</span>" ++
  "</span><span class=\"inter-text\"> : Nat := 6 &lt;&lt;&lt; 1 &amp;&amp;&amp; 7\n</span>" ++
  "<span class=\"tactic\"><label for=\"tactic-state-1\"><span>by</span></label><input " ++
  "type=\"checkbox\" class=\"tactic-toggle\" id=\"tactic-state-1\"><span class=\"tactic-state\">" ++
  "<span class=\"goal\">⊢ True</span></span></span><span> trivial\n</span>" ++
  "<span>#eval</span><span class=\"inter-text\"> </span><span>f</span>\n</code>" ++
  "<p>after</p><code class=\"hl lean block\"><span class=\"inter-text\">  \n</span></code>" ++
  "</body></html>"

/-- The code of the first block of `page`, as the link must carry it. -/
def pageCode : String := "def f : Nat := 6 <<< 1 &&& 7\nby trivial\n#eval f"

/-- The code carried by the `n`-th link of a rewritten page, decoded. -/
def linkCode? (html : String) (n : Nat) : Option String :=
  match (html.splitOn s!"href=\"{Scratch.linkPrefix}")[n + 1]? with
  | some rest => Url.percentDecode ((rest.splitOn "\"").headD "")
  | none => none

/-- Run the checks. -/
def run (check : Check) : IO Unit := do
  -- 1. encoding
  let samples := ["#eval 1 + 1", "def f :=\n  fun x => x\n#check f",
    "theorem t (p q : Prop) (hp : p) : p ∧ (q ∨ p) := ⟨hp, .inr hp⟩", "-- 100% \"quoted\" & <b>",
    "example : «a b» = 1 := rfl\t-- tab"]
  check "Books percentEncode: unreserved characters kept, the rest as %HH"
    (Url.percentEncode "aZ09-._~ /\n%" == "aZ09-._~%20%2F%0A%25" &&
      Url.percentEncode "∧" == "%E2%88%A7") (Url.percentEncode "aZ09-._~ /\n%")
  check "Books percentEncode / percentDecode round trip"
    (samples.all fun c => Url.percentDecode (Url.percentEncode c) == some c) ""
  check "Books lean:scratch/ round trip through RunWebJump.parse?"
    (samples.all fun c =>
      RunWebJump.parse? (Scratch.linkPrefix ++ Url.percentEncode c) == some (.scratch c)) ""
  -- 2. the page rewrite
  let (out, n) := BookLinks.addScratchLinks page
  check "Books addScratchLinks: one link (the blank block gets none)" (n == 1) s!"{n}"
  check "Books the link's code: no hover box, no tactic state, references decoded, newlines kept"
    (linkCode? out 0 == some pageCode) s!"{linkCode? out 0}"
  check "Books the link follows the block's own end tag (nested code inside skipped)"
    ((out.splitOn "#eval</span><span class=\"inter-text\"> </span><span>f</span>\n</code><div \
      class=\"ideil-scratch-link\">").length == 2) ""
  check "Books the style is in the head, shown only under data-lean-links"
    ((out.splitOn (BookLinks.style ++ "</head>")).length == 2 &&
      (BookLinks.style.splitOn "html[data-lean-links]").length == 2) ""
  check "Books inline code and the rest of the page unchanged"
    ((out.splitOn "<code class=\"hl lean inline\">x</code>.</p>").length == 2 &&
      (out.splitOn "<p>after</p>").length == 2) ""
  check "Books a rewritten page is left alone" (BookLinks.addScratchLinks out == (out, 0)) ""
  check "Books a page without code blocks is unchanged"
    (BookLinks.addScratchLinks "<html><head></head><p>x</p></html>" ==
      ("<html><head></head><p>x</p></html>", 0)) ""
  let big := String.ofList (List.replicate (Scratch.linkMaxBytes + 1) 'a')
  check "Books no link for code over the limit"
    ((BookLinks.addScratchLinks s!"<code class=\"hl lean block\">{big}</code>").2 == 0) ""
  check "Books references: numeric, hex, unknown kept"
    (BookLinks.decodeEntities "&#60;&#x3E;&quot;&bogus;&amp" == "<>\"&bogus;&amp") ""
  let twoBlocks := "<html><head></head><div><code class=\"hl lean block\">def a := 1\n</code>\n " ++
    "<code class=\"hl lean block\">#eval a\n</code><pre class=\"hl lean lean-output " ++
    "information\">1</pre><code class=\"hl lean block\">#eval a + 1</code>\n" ++
    "<pre class=\"hl lean lean-output information\">2</pre>" ++
    "</div><p>x</p><code class=\"hl lean block\">" ++
    "#check a</code></html>"
  let (o2, n2) := BookLinks.addScratchLinks twoBlocks
  check "Books adjacent blocks (outputs between) are one example: one link after the last output"
    (n2 == 2 && linkCode? o2 0 == some "def a := 1\n#eval a\n#eval a + 1" &&
      linkCode? o2 1 == some "#check a" &&
      (o2.splitOn "2</pre><div class=\"ideil-scratch-link\">").length == 2) s!"{n2}"
  let hidden := "<html><head></head><div class=\"example\">\n<div class=\"hidden\">\n" ++
    "<code class=\"hl lean block\">namespace Ex\n</code></div>\n<code class=\"hl lean block\">" ++
    "def f := 1</code>\n<div class=\"hidden\"><code class=\"hl lean block\">end Ex</code></div>" ++
    "\n</div></html>"
  let (o3, n3) := BookLinks.addScratchLinks hidden
  check "Books an example's hidden setup lines join its code; the link after the hidden end"
    (n3 == 1 && linkCode? o3 0 == some "namespace Ex\ndef f := 1\nend Ex" &&
      (o3.splitOn "end Ex</code></div>\n<div class=\"ideil-scratch-link\">").length == 2) s!"{n3}"
  -- the GUI flow's fixture page is what the writer makes of its raw page
  let fx ← IO.FS.readFile "tests/fixtures/web/book-page.html"
  let raw := (fx.replace BookLinks.style "").splitOn "<div class=\"ideil-scratch-link\">"
  let raw := match raw with
    | [a, b] => a ++ "</div>".intercalate ((b.splitOn "</div>").drop 1)
    | _ => ""
  check "Books tests/fixtures/web/book-page.html is the writer's output for its raw page"
    (BookLinks.addScratchLinks raw == (fx, 1) &&
      linkCode? fx 0 == some "def triple (n : Nat) : Nat := 3 * n\n#eval triple 14") ""
  -- 3. refused links
  check "Books lean:scratch/: empty, blank, malformed or too long refused"
    (RunWebJump.parse? Scratch.linkPrefix == none &&
      RunWebJump.parse? (Scratch.linkPrefix ++ "%20%0A") == none &&
      RunWebJump.parse? (Scratch.linkPrefix ++ "%zz") == none &&
      RunWebJump.parse? (Scratch.linkPrefix ++ big) == none) ""
  -- 4. the reducer: a page of the bundled Reference, served by the documentation server
  let docs := "http://127.0.0.1:41234/0123456789abcdef0123456789abcdef/"
  let g0 := ScratchpadPanel.gui "def a := 1\n"
  let g := { g0 with site := { g0.site with docsUrl? := some docs, docsBooks := ["reference"] } }
  let book := docs ++ "reference/Terms/"
  let (g1, _) := g.openWebTab book "Book"
  let url := Scratch.linkPrefix ++ Url.percentEncode pageCode
  let (j1, c1) := evs g1 [.app (.webEvent "focus" 1 "page"), .app (.webEvent "jump" 1 url)]
  check "Books a pressed link: the code in the Scratchpad, newlines kept, the focus where it was"
    (j1.scratch.input == pageCode && j1.panel.tab == .scratch && j1.focus == g1.focus &&
      j1.build.visible && j1.scratch.fromPage) s!"{j1.scratch.input} {repr j1.focus}"
  check "Books nothing runs: no request, no row"
    (j1.navReq?.isNone && j1.scratch.rows.isEmpty && j1.scratch.pending?.isNone)
    s!"{repr c1.size}"
  check "Books without a Lean file beside it the message says why Enter would not run it"
    (j1.message == RunScratch.needsLeanTabMsg) j1.message
  let (j0, _) := evs g1 [.app (.webEvent "jump" 1 url)]
  check "Books a link without a press in the page does nothing" (j0.scratch.input.isEmpty) ""
  let (g2, _) := g.openWebTab book "Book" (side := true)
  let (j2, _) := evs g2 [.app (.webEvent "focus" 1 "page"), .app (.webEvent "jump" 1 url)]
  check "Books with a split: the book stays active, the message says how to run it"
    (j2.scratch.input == pageCode && j2.cur.kind.isWeb &&
      j2.message == RunWebJump.scratchFilledMsg) j2.message
  let (j2e, _) := evs { j2 with focus := .panel } [.key .enter]
  check "Books Enter does not run a page's code" (j2e.navReq?.isNone) j2e.message
  let (j3, _) := Command.scratchRun.run j2
  check "Books the Scratchpad's Run sends the code with its newlines, in the Lean file"
    ((j3.navReq?.map (·.kind)) == some (.scratch pageCode) && !j3.cur.kind.isWeb &&
      j3.scratch.rows.any (·.text == pageCode)) s!"{repr (j3.navReq?.map (·.kind))}"
  check "Books Scratch.shown: a newline as ⏎, one character for one"
    (Scratch.shown "a\nb\tc" == "a⏎b c" && (Scratch.shown pageCode).length == pageCode.length) ""
  let (d1, _) := evs g1 [.app (.webEvent "focus" 1 "page"),
    .app (.webEvent "jump" 1 (Scratch.linkPrefix ++ Url.percentEncode "#eval 1\n#eval 2"))]
  let scr := render d1 140 40
  check "Books the input row draws the newline as ⏎"
    ((List.range 40).any fun y => ((scr.rowText y).splitOn "λ> #eval 1⏎#eval 2").length == 2) ""
  -- 5. the history file
  let h := #["#eval 1", pageCode]
  check "Books history file: a multi-line command written on one line and read back"
    (((ScratchFile.render h).splitOn "\n").length == 3 &&
      ScratchFile.parse (ScratchFile.render h) == h)
    (ScratchFile.render h)

end Books
