/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.PixelChrome
import LeanTests.PixelHitPath

/-!
# The slim row of IDEiL's own sites

A web tab whose page is on one of IDEiL's own sites (the manual and the bundled books on the
documentation server, a blueprint or a generated site) shows a slim row: Back, Forward and Reload on
the left, Lean on the right, no address and no breadcrumbs; Open in Browser and Detach are in the
View menu, the palette and the tab's menu. An external page, and one that failed to load, keep the
full row with the address. These checks open the tabs as a user does and read the frame's named
targets, the layout and the commands.

On a blueprint site whose own record does not say that its generator is the one with the
two-checker replay (`SiteMarks`, read from its Project Stats page when it is served), the slim row
carries the frame line "This site's marks come from the project's own generator (…); IDEiL has
not checked them", drawn by IDEiL, in the warning colour; a site of that generator, another
site's tab and a page that failed to load have none.
-/

namespace LeanTests.WebSlimRow

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-- The documentation server's base in these checks. -/
def docsBase : String := "http://127.0.0.1:8123/tok/"

/-- A GUI state with the documentation server at `docsBase` and a web tab on `url` (opened on
`site`). -/
def webState (url : String) (site : String := "") : State :=
  let g := PixelChrome.guiDocs 1440 900 #["/w/a.lean"]
  let g := { g with site := { g.site with docsUrl? := some docsBase } }
  (g.openWebTab url "Page" (site := site)).1

/-- The toolbar's target names of the frame. -/
def webTargets (s : State) : Array String :=
  ((PxTargets.targets s).filter (·.1.startsWith "web:")).map (·.1)

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  let own := webState (docsBase ++ "manual/index.html")
  let ts := webTargets own
  check "slim row: a manual page shows Back, Forward, Reload and Lean, no address, Open in Browser \
      or Detach"
    (["web:back", "web:forward", "web:reload", "web:lean"].all ts.contains &&
      !ts.contains "web:url" && !ts.contains "web:browser" && !ts.contains "web:detach") s!"{ts}"
  let l := layout own
  check "slim row: no breadcrumbs on IDEiL's own pages" l.breadcrumbs.isEmpty ""
  let rect (n : String) := PxTargets.findIn? (PxTargets.targets own) n
  check "slim row: Lean at the row's right, the history buttons at its left"
    (match rect "web:reload", rect "web:lean" with
      | some r, some ln => r.x < ln.x && ln.x > 1440 / 2
      | _, _ => false) ""
  check "slim row: a page of the site the tab was opened on is slim too"
    ((webTargets (webState "http://127.0.0.1:9000/x/graph.html" "http://127.0.0.1:9000/x/")).all
      (· != "web:url")) ""
  let ext := webState "https://example.org/page"
  let te := webTargets ext
  check "slim row: an external page keeps its address and the full row"
    (["web:url", "web:browser", "web:detach"].all te.contains &&
      !(layout ext).breadcrumbs.isEmpty) s!"{te}"
  let failed := match own.curWeb? with
    | some w => own.setWebTab { w with failed := true }
    | none => own
  check "slim row: a page of IDEiL's own sites that failed to load shows its address (and why)"
    ((webTargets failed).contains "web:url") ""
  -- Open in Browser and Detach from the menus
  check "slim row: the View menu has Open Web Page in Browser and Move Web Page to New Window"
    ((MenuTree.entries "View").any (·.cmd == some .webOpenBrowser) &&
      (MenuTree.entries "View").any (·.cmd == some .webDetach)) ""
  check "slim row: the tab's menu has Open in Browser and Move to New Window"
    (let ts := (ContextMenu.forWebTab 1 true true).map (·.title)
     ts.contains "Open in Browser" && ts.contains "Move to New Window") ""
  let (_, cmds) := update own (.app (.command .webOpenBrowser))
  let opened (c : Cmd) : Bool := match c with
    | .openUrl u => u == docsBase ++ "manual/index.html"
    | _ => false
  check "slim row: View: Open Web Page in Browser opens the page in the browser"
    (cmds.any opened) ""
  -- the frame line: what the site's own record says of its marks
  let stats (n : Nat) :=
    s!"<div class=\"bp_project_stats\" data-bp-schema-version=\"{n}\">"
  check "site marks: schema 11 is the shipped generator's; the earlier 9 and 7, another schema, \
      none and no page are not known"
    (SiteMarks.ofStatsPage (some (stats 11)) == .twoChecker &&
      SiteMarks.ofStatsPage (some (stats 9)) == .unknown "its Project Stats page has schema 9, \
        not 11" &&
      SiteMarks.ofStatsPage (some (stats 7)) == .unknown "its Project Stats page has schema 7, \
        not 11" &&
      SiteMarks.ofStatsPage (some (stats 12)) == .unknown "its Project Stats page has schema 12, \
        not 11" &&
      SiteMarks.ofStatsPage (some "<div class=\"bp_project_stats\">") ==
        .unknown "its Project Stats page states no schema" &&
      SiteMarks.ofStatsPage none == .unknown "it has no Project Stats page") ""
  -- the schema is the attribute of the stats element, in the generator's form, stated once
  let el (attrs : String) := s!"<div class=\"bp_project_stats\" {attrs}>"
  let schema11 := "data-bp-schema-version=\"11\""
  let notEleven : List (String × String) := [
    ("an 11 in a comment", s!"<!-- {el schema11} --><body>stats</body>"),
    ("an 11 in prose", s!"<p>The page says {schema11} in a sentence</p>"),
    ("an 11 in a script", s!"<script>var s = '{el schema11}';</script>"),
    ("an 11 in another attribute's value", el s!"title='{schema11}'"),
    ("an 11 on an element without the stats class", s!"<div {schema11}>proved</div>"),
    ("an 11 in an attribute whose name ends in its name", el s!"x-{schema11}"),
    ("011", el "data-bp-schema-version=\"011\""), ("+11", el "data-bp-schema-version=\"+11\""),
    ("11 and a space", el "data-bp-schema-version=\"11 \""),
    ("11 in single quotes", el "data-bp-schema-version='11'"),
    ("11 without quotes", el "data-bp-schema-version=11"),
    ("11 as a character reference", el "data-bp-schema-version=\"&#49;1\""),
    ("11 then 8", el schema11 ++ el "data-bp-schema-version=\"8\""),
    ("8 then 11", el "data-bp-schema-version=\"8\"" ++ el schema11),
    ("11 and 8 in one tag, the name in two cases", el s!"{schema11} DATA-BP-SCHEMA-VERSION=\"8\""),
    ("11 on one of two stats elements", el schema11 ++ el ""),
    ("11 in a quote the page's end cuts off",
      "<div class=\"bp_project_stats\" data-bp-schema-version=\"11"),
    ("11 in a tag the page's end cuts off", s!"<div class=\"bp_project_stats\" {schema11}"),
    ("11 inside noscript", s!"<noscript>{el schema11}</noscript>"),
    ("11 after an 8 that a comment closed by --!> shows a browser",
      s!"<!-- a --!>{el "data-bp-schema-version=\"8\""}-->{el schema11}")]
  for (what, html) in notEleven do
    check s!"site marks: not the shipped generator's schema: {what}"
      (SiteMarks.ofStatsPage (some html) != .twoChecker) ""
  check "site marks: the stats element as the shipped generator writes it is known"
    (SiteMarks.ofStatsPage (some ("<h1>Project Stats</h1>\n<div class=\"bp_project_stats " ++
      "bp_replay_accepted\" data-bp-schema-version=\"11\" data-bp-replay-state=\"accepted\">" ++
      "<section>schema 7</section></div>")) == .twoChecker) ""
  let bpBase := "http://127.0.0.1:9100/tok/"
  let served (m? : Option SiteMarks) (url : String := bpBase ++ "index.html") : State :=
    let g := PixelChrome.guiDocs 1440 900 #["/w/a.lean"]
    let g := match m? with
      | some m => (g.siteServedMsg "/w/_out/site/html-multi" (some bpBase) "" m).1
      | none => (g.siteServedMsg "/w/_out/site/html-multi" (some bpBase) "").1
    (g.openWebTab url "Page" (site := bpBase)).1
  let texts (s : State) : Array String :=
    (PxWeb.ops s).filterMap fun | .text _ _ t .. => some t | _ => none
  let has (s : State) (t : String) := (texts s).any fun x => (x.splitOn t).length > 1
  let old := served (some (.unknown "its Project Stats page has schema 8, not 9"))
  check "site marks: a site of another generator has the frame line on its slim row, in IDEiL's \
      own chrome, with why"
    (has old "This site's marks come from the project's own generator (its Project Stats page \
        has schema 8" && has old "IDEiL has not checked them" &&
      (old.curWeb?.bind old.siteNote?).isSome) s!"{texts old}"
  check "site marks: a site whose record was not read, or that has none, has the line too"
    (has (served none) "IDEiL has not checked" &&
      has (served (some (.unknown "it has no Project Stats page"))) "it has no Project Stats page")
    s!"{texts (served none)}"
  let ok := served (some .twoChecker)
  check "site marks: a site of the generator with the two-checker replay has no frame line"
    (!has ok "IDEiL has not checked" && (ok.curWeb?.bind ok.siteNote?).isNone) s!"{texts ok}"
  let other := served (some (.unknown "x")) "https://example.org/page"
  let gone := match old.curWeb? with
    | some w => old.setWebTab { w with failed := true }
    | none => old
  check "site marks: a page of another site, and one that failed to load, have no frame line"
    (!has other "IDEiL has not checked" && !has gone "IDEiL has not checked") ""

end LeanTests.WebSlimRow
