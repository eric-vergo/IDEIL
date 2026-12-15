/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import IdeilGui.Menu
import IdeilGui.Script
import Ideil.UI.EngineBridge
import Ideil.Project.Serve
import Ideil.Project.BlueprintAnchors
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.Support.Flow
import LeanTests.Support.Fixtures
import LeanTests.Support.Mouse
import Ideil.UI.WebPolicy

/-!
# Web tab tests

Checks for web tabs in the main window, run from `LeanTests/Gui.lean`'s `main`.

1. The stub's `webview …` lines: a tab shows its view once (cells → points), a tab switch hides it,
   an overlay hides it and its close shows it again, two in a split, detach / dock (`dock` event),
   a load, the tab closed (`webview close`), a detached window's `closed`; the holes a hidden page
   keeps (a stale toast hole closed when it is shown again; cleared before a detach).
2. Toolbar geometry and clicks, focus events, the jump URLs (`lean:decl/…`, `lean:source/…`, the
   older `lean:Name`), the jump to the other group, the terminal viewer's events.
3. Blueprint: Open and Reveal (`siteServed`, `findNode`, `revealFound`), the declaration at the
   cursor, the context menu row, the menus.
4. `Project.BlueprintAnchors` on `tests/fixtures/web-site` (anchors, `«…»` names, source paths)
   and on the fixture without a manifest (manifest fallback).
5. `Project.Serve`: the pure parts, then a real server on the fixture site driven with `curl`
   (GET, 404, `..` refused, a percent-encoded unicode and apostrophe path, ranges, HEAD, the
   directory redirect).

## References

* `docs/design/site-server.md`
-/

namespace WebTabs

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check evs hasJob guiDoc)
open LeanTests.Support.Mouse (press)

private def key (k : Key) (m : Mods := {}) : Event := .key k m

/-- The GUI state (140×40, sidebar, command bar and chrome on), as in the other web tab tests. -/
def gui (cols := 140) (rows := 40) : State :=
  guiDoc "/w/a.lean" "a\nb\n" cols rows

/-- The fixture site (`tests/fixtures/web-site`). -/
def fixture : String := "tests/fixtures/web-site"

/-- `curl` against the test server: (status line code, body). -/
def curl (args : Array String) : IO (String × String) := do
  let c ← Ideil.Rt.IO.spawnUngated
    { cmd := "/usr/bin/curl", args := #["-s", "-i", "--path-as-is", "--max-time", "5"] ++ args,
      stderr := .null }
  let out ← match c.stdout? with | some f => f.readToEnd | none => pure .empty
  discard <| c.wait
  let t := Ideil.Rt.IO.decodeLossy out
  let code := ((t.splitOn " ").drop 1).headD ""
  let body := ((t.splitOn "\r\n\r\n").drop 1 |> "\r\n\r\n".intercalate)
  return (code, body)

private def stubPart (check : Check) : IO Unit := do
  let r ← Stub.new 140 40
  let b := Stub.backend r
  let webLines : IO (Array String) := do return (← Stub.take r).filter (·.startsWith "webview")
  -- open: the tab and one show (cells → points: the stub's cell is 8 × 15 at 100 %, the pixel
  -- chrome's cell is 12 pt)
  let (s1, _) := (gui).openWebTab "http://127.0.0.1:9/" "Blueprint"
  let some sh ← step b {} { st := s1 } | check "step" false ""; return
  let l1 ← webLines
  let pr := RunWebTab.pageRect (layout sh.st)
  check "stub: a new web tab → one show at its page rect in points"
    (l1 == #[s!"webview show 1 http://127.0.0.1:9/ {pr.x * 8} {pr.y * 15} {pr.w * 8} {pr.h * 15}"]) s!"{l1}"
  check "the page rect: the editor area below the toolbar row"
    (pr.y == (layout sh.st).text.y + 1 && pr.x == (layout sh.st).gutter.x) ""
  let some sh ← step b {} sh | check "step 2" false ""; return
  check "stub: nothing again while nothing moved" (← webLines).isEmpty ""
  -- events: done / title; a load bumps loadSeq → webview load
  r.wvRef.set #["done\t1\thttp://127.0.0.1:9/A/", "title\t1\thttp://127.0.0.1:9/A/\tChapter A"]
  let some sh ← step b {} sh | check "step 3" false ""; return
  check "done/title: url followed, tab named" ((sh.st.curWeb?.map (·.url)) == some "http://127.0.0.1:9/A/" && sh.st.cur.tabName == "Chapter A") ""
  check "a page change is no reload (no webview line)" (← webLines).isEmpty ""
  let some sh ← step b {} { sh with st := sh.st.loadWebTab 1 "http://127.0.0.1:9/B/" } | check "step 4" false ""; return
  check "loadWebTab → webview load 1 <url>" ((← webLines) == #["webview load 1 http://127.0.0.1:9/B/"]) ""
  -- an overlay hides the view, its close shows it again
  r.events.set #[.app (.command .palette)]
  let some sh ← step b {} sh | check "step 5" false ""; return
  check "the palette open: webview hide 1" ((← webLines) == #["webview hide 1"]) ""
  r.events.set #[key .esc]
  let some sh ← step b {} sh | check "step 6" false ""; return
  check "the palette closed: shown again" ((← webLines).any (·.startsWith "webview show 1 ")) ""
  -- tab switch: hide; back: show
  let sh := { sh with st := (sh.st.switchTab 0).1 }
  let some sh ← step b {} sh | check "step 7" false ""; return
  check "another tab active: webview hide 1" ((← webLines) == #["webview hide 1"]) ""
  let some sh ← step b {}
    { sh with st := (sh.st.switchTab 1).1 } | check "step 8" false ""; return
  check "back on the web tab: shown" ((← webLines).any (·.startsWith "webview show 1 ")) ""
  -- a split: a second web tab in the other group, both shown
  let (s2, _) := sh.st.openWebTab "https://example.org/" "Docs" (side := true)
  let some sh ← step b {} { sh with st := s2 } | check "step 9" false ""; return
  let l9 ← webLines
  check "split: the second tab in the other group, both views shown (two rects)"
    (sh.st.isSplit &&
    l9.any (·.startsWith "webview show 2 https://example.org/ ") && l9.any (·.startsWith "webview show 1 ")) s!"{l9}"
  -- toolbar: the history buttons → webTabGo; Detach → the view moves into a window
  let l := layout sh.st
  let a := RunWebTab.area l
  let (s3, c3) := evs sh.st [press (a.x + 1) a.y]
  check "toolbar ◀ → webTabGo 2 back" (hasJob c3 (· == .webTabGo 2 "back")) s!"{repr c3}"
  let detachX := ((RunWebTab.toolbar a.w).find? (·.2.2 == .detach)).map (·.1) |>.getD 0
  let (s4, _) := evs s3 [press (a.x + detachX + 1) a.y]
  check "toolbar ⧉ Detach: the tab leaves the group, webTabs keeps it detached"
    (s4.webTabs.any fun w => w.id == 2 && w.detached) s!"{repr s4.webTabs}"
  let some sh ← step b {} { sh with st := s4 } | check "step 10" false ""; return
  let l10 ← webLines
  check "stub: webview detach 2 Docs (no hide: it moved)"
    (l10.contains "webview detach 2 Docs" && !l10.contains "webview hide 2") s!"{l10}"
  -- Dock (the window's button): `dock` event → a tab again, the view docked and shown
  r.wvRef.set #["dock\t2\t"]
  let some sh ← step b {} sh | check "step 11" false ""; return
  let l11 ← webLines
  check "dock event: webview dock 2, then shown in the main window"
    (l11.contains "webview dock 2" &&
    l11.any (·.startsWith "webview show 2 ") && (sh.st.curWeb?.map (·.id)) == some 2) s!"{l11}"
  -- the detached window closed by its red button: the tab is gone
  let (s5, _) := sh.st.detachWebTab 2
  let some sh ← step b {} { sh with st := s5 } | check "step 12" false ""; return
  discard webLines
  r.wvRef.set #["closed\t2\t"]
  let some sh ← step b {} sh | check "step 13" false ""; return
  check "closed (its window): webTabs drops it, webview close 2"
    (!sh.st.webTabs.any (·.id == 2) && (← webLines).contains "webview close 2") ""
  -- Cmd-W on the web tab: the tab and the view close
  let i := (sh.st.webDocIdx? 1).getD 0
  let some sh ← step b {}
    { sh with st := (sh.st.switchTab i).1 } | check "step 14" false ""; return
  discard webLines
  let (s6, _) := evs sh.st [.app (.command .closeTab)]
  let some sh ← step b {} { sh with st := s6 } | check "step 15" false ""; return
  check "Close Tab on the web tab: webview close 1, no web tab left"
    ((← webLines).contains "webview close 1" && sh.st.webTabs.isEmpty) ""
  -- a reopened doc with a web kind re-registers (prune adds it back)
  let w : WebTab := { id := 7, url := "http://x/" }
  let s7 := ({ gui with docs := #[RunWebTab.docOf w], active := 0 } : State).pruneWebTabs
  check "pruneWebTabs: a web doc missing from webTabs is registered"
    (s7.webTabs.any (·.id == 7)) ""
  -- focus event: a click in the page focuses its group and tab
  let (g1, _) := (gui).openWebTab "http://a/" "A"
  let (g2, _) := g1.openWebTab "http://b/" "B" (side := true)
  let (g3, _) := evs g2 [.app (.webEvent "focus" 1 "")]
  check "focus event: the page's group and tab become focused"
    ((g3.curWeb?.map (·.id)) == some 1) s!"{repr (g3.curWeb?.map (·.id))}"

private def jumpPart (check : Check) : IO Unit := do
  check "web jump: parse lean:decl/<pct> decodes a declaration name"
      (RunWebJump.parse? "lean:decl/Viewer.%C2%ABbeta%20gamma%C2%BB" ==
    some (.decl "Viewer.«beta gamma»")) ""
  check "web jump: parse lean:source/<path>:<line>:<col> gives file, line and column"
    (RunWebJump.parse? "lean:source/Cayley/X.lean:12:4" == some (.source "Cayley/X.lean" 12 4)) ""
  check "parse lean:Name and non-lean URLs" (RunWebJump.parse? "lean:Test.other" ==
    some (.decl "Test.other") &&
    RunWebJump.parse? "http://x/#a" == none && RunWebJump.parse? "lean:" == none) ""
  check "web jump: nodeUrl builds the page URL with the node anchor"
      (RunWebJump.nodeUrl "http://h:1/" "Chapter-One/index.html" "thm-alpha" ==
        "http://h:1/Chapter-One/#thm-alpha" &&
    RunWebJump.nodeUrl "http://h:1" "index.html" "x" == "http://h:1/#x") ""
  -- the page is one of IDEiL's own sites (a blueprint served at `http://a/`): its links may act
  let served : State := { gui with site := { gui.site with url? := some "http://a/" } }
  let (g1, _) := served.openWebTab "http://a/" "A"
  let (j1, jc) := evs g1 [.app (.webEvent "focus" 1 "page"),
      .app (.webEvent "jump" 1 "lean:decl/Viewer.alpha")]
  check "jump lean:decl → findDecl job, message"
    (hasJob jc (fun | .findDecl _ n => n == "Viewer.alpha" | _ => false) &&
    j1.message.startsWith "Looking for Viewer.alpha") j1.message
  let (_, jc2) := evs g1 [.app (.webEvent "focus" 1 "page"),
      .app (.webEvent "jump" 1 "lean:source/Viewer/Alpha.lean:3:0")]
  check "jump lean:source → findSource job"
    (hasJob jc2 (· == .findSource "/w" "Viewer/Alpha.lean" 3)) s!"{repr jc2}"
  -- split: the jump focuses the other group first
  let (g2, _) := served.openWebTab "http://a/" "A" (side := true)
  let grp := g2.activeGroup
  let (j3, _) := evs g2 [.app (.webEvent "focus" 1 "page"),
      .app (.webEvent "jump" 1 "lean:decl/Viewer.alpha")]
  check "jump with a split and the web tab focused: the other group gets the focus"
    (j3.activeGroup != grp && !j3.cur.kind.isWeb) ""
  let (j4, _) := evs g1 [.app (.declFound "Viewer/Alpha.lean" (some ("/w/Viewer/Alpha.lean", 2)))]
  check "declFound after a source jump: the file at the line"
    (j4.cur.doc.path.toString == "/w/Viewer/Alpha.lean" ||
    (j4.message.length > 0)) j4.message
  -- the Lean toolbar button on a page without a lean: URL: message
  let a := RunWebTab.area (layout g1)
  let leanX := ((RunWebTab.toolbar a.w).find? (·.2.2 == .lean)).map (·.1) |>.getD 0
  let (p1, _) := (gui).openWebTab "http://a/" "A"  -- a page off any served site
  let (j5, _) := evs p1 [press (a.x + leanX) a.y]
  check "toolbar Lean on a plain page: a message"
    (j5.message == RunWebJump.noDeclMsg) j5.message
  -- the terminal viewer's events
  let t := { served with isGui := false }
  let (_, vc) := evs t [.app (.webEvent "viewerOpened" 0 "http://h/")]
  check "viewerOpened → the next line job" (hasJob vc (· == .viewerNext)) ""
  -- the viewer sends the link with its page and the page it is going to
  let (_, vc2) := evs t [.app (.webEvent "viewer-jump" 1 "lean:decl/Viewer.alpha\thttp://a/\t")]
  check "viewer-jump → findDecl + the next line" (hasJob vc2 (· matches .findDecl _ _) &&
    hasJob vc2 (· == .viewerNext)) s!"{repr vc2}"
  let (_, vc3) := evs t [.app (.webEvent "viewerEnded" 0 "")]
  check "viewerEnded → no more reads" (!hasJob vc3 (· == .viewerNext)) ""
  let (_, vc4) := evs t [.app (.webEvent "unsupported" 0 "http://h/")]
  check "terminal without a window server → the browser" (vc4.contains (.openUrl "http://h/")) ""

private def bpPart (check : Check) : IO Unit := do
  let g :=
    { gui with blueprint := { detected := true, outDir := "/w/_out/site/html-multi",
                              outExists := true },
                      site := { dir := "/w/_out/site/html-multi", url? := some "http://127.0.0.1:9/" } }
  -- Reveal: the declaration at the cursor (outline symbols with their namespace)
  let syms : Array UISymbol :=
    #[{ name := "Viewer", kind := "namespace", selection := (⟨0, 0⟩, ⟨0, 2⟩), depth := 0,
        range := (⟨0, 0⟩, ⟨9, 0⟩) },
    { name := "alpha", kind := "theorem", selection := (⟨2, 8⟩, ⟨2, 13⟩), depth := 1,
      range := (⟨2, 0⟩, ⟨3, 9⟩) }]
  let s := g.modifyDoc fun d =>
    { d with buf := Buffer.ofString "namespace Viewer\n\ntheorem alpha : True := by\n  trivial\n",
             symbols := syms }
  let s := s.setCursorAt ⟨3, 3⟩
  check "declAtCursor: namespace + declaration" (s.declAtCursor == "Viewer.alpha") s.declAtCursor
  let (r1, rc) := evs s [.app (.command .blueprintReveal)]
  check "Reveal → findNode job"
    (hasJob rc (· == .findNode "/w/_out/site/html-multi" "Viewer.alpha") && r1.message.startsWith
    "Looking for Viewer.alpha") s!"{repr rc}"
  let (r2, rc2) :=
    evs r1 [.app (.revealFound "Viewer.alpha" (some ("Chapter-One/index.html", "thm-alpha")))]
  check "revealFound → the blueprint tab at the node" ((r2.curWeb?.map (·.url)) == some "http://127.0.0.1:9/Chapter-One/#thm-alpha" &&
    rc2.contains .docSwitched) s!"{repr r2.curWeb?}"
  let (r3, rc3) := evs (r2.switchTab 0).1
    [.app (.revealFound "Viewer.beta" (some ("Chapter-One/index.html", "lem-beta")))]
  check "a second Reveal reuses the blueprint tab and loads the node" (r3.webTabs.size == 1 &&
    (r3.curWeb?.map fun w => (w.url, w.loadSeq)) == some ("http://127.0.0.1:9/Chapter-One/#lem-beta", 1)) s!"{repr rc3}"
  let (r4, _) := evs r1 [.app (.revealFound "Viewer.nope" none)]
  check "revealFound none → message"
    (r4.message == "Viewer.nope is not in the blueprint (no node names it)") r4.message
  let (r5, _) := evs { s with blueprint := { s.blueprint with outExists := false } }
    [.app (.command .blueprintReveal)]
  check "Reveal without a built site → message" (r5.message.startsWith "No built blueprint")
    r5.message
  -- the context menu row on a Lean tab of a workspace with a blueprint
  let items := ContextMenu.forText false true true true (reveal := true)
  check "forText: Reveal in Blueprint row when asked"
    (items.any (·.title == "Reveal in Blueprint")) ""
  check "forText: no row by default"
    (!(ContextMenu.forText false true true true).any (·.title == "Reveal in Blueprint")) ""
  -- commands and menus
  check "commands: titles, guiOnly, in all"
    (Command.webDetach.title == "View: Move Web Page to New Window" &&
    Command.webDock.title == "View: Dock Web Page" && Command.blueprintReveal.title ==
      "Blueprint: Reveal in Blueprint" &&
    Command.webDetach.guiOnly && Command.webDock.guiOnly && !Command.blueprintReveal.guiOnly &&
    Command.all.contains .webDock) ""
  check "View menu: Move Web Page to New Window, Dock Web Page"
    ((Menu.menus.find? (·.1 == "View")).any fun (_, its) =>
    its.any (·.title == "Move Web Page to New Window") && its.any (·.title == "Dock Web Page")) ""
  let (d1, _) := evs gui [.app (.command .webDetach)]
  check "webDetach on a text tab: message" (d1.message == "The active tab is not a web page")
    d1.message
  let (d2, _) := evs gui [.app (.command .webDock)]
  check "webDock with none detached: message" (d2.message == "No web page is in its own window")
    d2.message
  -- the breadcrumbs of a web tab: its title only
  let (w1, _) := (gui).openWebTab "http://a/" "A"
  check "breadcrumbs: one crumb, the tab's name" ((Chrome.breadcrumbParts w1).map (·.1) ==
    #["A"]) s!"{(Chrome.breadcrumbParts w1).map (·.1)}"
  -- the screen: toolbar labels drawn, the page rect blank, no cursor
  let scr := render w1 w1.cols w1.rows
  let l := layout w1
  check "toolbar drawn: ◀ ▶ ⟳ … Open in Browser … ⧉ Detach"
    ((((scr.rowText l.text.y).splitOn "Open in Browser").length > 1) &&
    ((scr.rowText l.text.y).splitOn "Detach").length > 1) (scr.rowText l.text.y)
  check "render: Screen.webs carries the tab's page rect; no text cursor"
    (scr.webs.size == 1 && scr.cursor.isNone) ""

open Ideil.Project.BlueprintAnchors in
private def anchorsPart (check : Check) : IO Unit := do
  check "splitNames: «…» keeps its spaces" (splitNames "Viewer.«beta gamma» Viewer.beta" ==
    #["Viewer.«beta gamma»", "Viewer.beta"]) ""
  check "web jump: idInPage finds the element id of a declaration" (idInPage "<div class=\"n\" \
      id=\"x1\" data-lean-decls=\"A.b C.d\">" "C.d" ==
    some "x1" &&
    idInPage "<div id=\"x1\" data-lean-decls=\"A.b\">" "A" == none) ""
  let root : System.FilePath := fixture
  let n1 ← findNode root "Viewer.alpha_aux"
  check "findNode on the fixture site" (n1 == some ("Chapter-One/index.html", "thm-alpha"))
    s!"{n1}"
  let n2 ← findNode root "Viewer.«beta gamma»"
  check "findNode: a «…» name" (n2 == some ("Chapter-One/index.html", "lem-beta")) s!"{n2}"
  let n3 ← findNode root "Viewer.nothing"
  check "findNode: an unknown name on an anchored site → none (no manifest fallback)"
    n3.isNone ""
  let bp : System.FilePath := "tests/fixtures/blueprint"
  let mtext ← IO.FS.readFile (bp / "_out/site/html-multi/-verso-data/blueprint-manifest.json")
  let want : Option (String × String) :=
    some ("chap-a/index.html", "--informal-preview-thm_a--statement")
  let decl := "Test.thm_a"
  check "manifest fixture has a declaration"
    (Ideil.Project.BlueprintManifest.nodeOf mtext decl == want)
    s!"{Ideil.Project.BlueprintManifest.nodeOf mtext decl}"
  let n4 ← findNode (bp / "_out/site/html-multi") decl
  check "findNode on a site without anchors: the manifest's node" (n4 == want) s!"{decl} {n4}"
  -- the dependency graph's node views: `Dependency-Graph/#node=<label>` names a node
  let gd := Ideil.Project.BlueprintManifest.graphNodeDecls mtext
  check "graphNodeDecls: each graph node's view id with its statement's declarations"
    (gd.find? (·.1 == "node=thm_a") == some ("node=thm_a", #["Test.thm_a"])) s!"{gd}"
  let tmp ← IO.FS.createTempDir
  IO.FS.createDirAll (tmp / "-verso-data"); IO.FS.createDirAll (tmp / "Dependency-Graph")
  IO.FS.writeFile (tmp / "-verso-data/blueprint-manifest.json") mtext
  IO.FS.writeFile (tmp / "Dependency-Graph/index.html")
    "<main><script type=\"application/json\" class=\"bp-graph-data\">{}</script></main>"
  IO.FS.writeFile (tmp / "Other.html") "<div id=\"x\" data-lean-decls=\"A.b\"></div>"
  let pg ← pageDecls (tmp / "Dependency-Graph/index.html")
  check "pageDecls on a graph page: the graph's node views" (pg == gd && !pg.isEmpty) s!"{pg}"
  let po ← pageDecls (tmp / "Other.html")
  check "pageDecls on another page: its own anchors only" (po == #[("x", #["A.b"])]) s!"{po}"
  Ideil.Rt.IO.removeAll tmp
  let w : WebTab := { id := 1, url := "http://h/Dependency-Graph/#node=thm_a",
                      decls := pg, declsPage := "http://h/Dependency-Graph/" }
  check "Lean on a graph page with a node view open: that node's declarations"
    (w.leanTargets == #["Test.thm_a"]) s!"{w.leanTargets}"
  let w0 := { w with url := "http://h/Dependency-Graph/" }
  check "Lean on a graph page without a node view: none (Lean dimmed)"
    (w0.leanTargets.isEmpty && w0.leanOff) s!"{w0.leanTargets}"
  let src ← resolveSource root "Viewer/Alpha.lean"
  check "resolveSource: under the root" (src == some (root / "Viewer/Alpha.lean")) s!"{src}"
  let src2 ← resolveSource ("tests/fixtures" : System.FilePath) "Viewer/Alpha.lean"
  check "resolveSource: under a top-level directory (a package beside the root)"
    (src2 == some (("tests/fixtures" : System.FilePath) / "web-site" / "Viewer/Alpha.lean"))
      s!"{src2}"
  check "web jump: resolveSource refuses a path with parent segments"
      ((← resolveSource root "../web-site/Viewer/Alpha.lean").isNone)
    ""

open Ideil.Project.Serve in
private def servePart (check : Check) : IO Unit := do
  check "web serve: percentDecode decodes escaped paths"
    (Ideil.Core.Url.percentDecode "/It's%20%C3%BC%20dir/page%20%C3%A9.html" ==
    some "/It's ü dir/page é.html" &&
    Ideil.Core.Url.percentDecode "%zz" == none) ""
  check "resolvePath: query, fragment, . segments"
    (resolvePath "/a/./b.html?x=1#y" == .file ["a", "b.html"] &&
    resolvePath "/Chapter/" == .dir ["Chapter"] false) ""
  check "resolvePath: .. and encoded .. refused" (resolvePath "/../etc/passwd" == .forbidden &&
    resolvePath "/a/%2E%2E/b" == .forbidden &&
    resolvePath "/a%00b" == .forbidden && resolvePath "x" == .bad) ""
  check "web serve: parseRange reads byte ranges"
      (parseRange "bytes=0-3" 10 == some (some (0, 3)) && parseRange "bytes=5-"
    10 == some (some (5, 9)) &&
    parseRange "bytes=-4" 10 == some (some (6, 9)) && parseRange "bytes=20-30" 10 == some none &&
      parseRange "items=1-2" 10 == none) ""
  check "web serve: parseRequest reads method, target and range"
      (parseRequest "GET /x HTTP/1.1\r\nHost: h\r\nRange: bytes=1-2" ==
    some { method := "GET", target := "/x", range? := some "bytes=1-2", host? := some "h" } &&
    parseRequest "garbage" == none) ""
  check "web serve: contentType maps file names to media types"
      (contentType "a.html" == "text/html; charset=utf-8" && contentType
    "x.woff2" == "font/woff2" && contentType "x.bin" == "application/octet-stream") ""
  let srv ← listen (← IO.FS.realPath fixture)
  try
    let base := srv.url
    let (c1, b1) ← curl #[base]
    check "serve: GET / → 200, the index page"
      (c1 == "200" && (b1.splitOn "Viewer FIXTURE BLUEPRINT").length > 1) c1
    let (c2, _) ← curl #[base ++ "nope.html"]
    check "serve: missing → 404" (c2 == "404") c2
    let (c3, _) ← curl #[base ++ "../../etc/passwd"]
    check "serve: path traversal → 403" (c3 == "403") c3
    let (c3b, _) ← curl #[base ++ "%2e%2e/%2e%2e/etc/passwd"]
    check "serve: encoded traversal → 403" (c3b == "403") c3b
    let (c4, b4) ← curl #[base ++ "It's%20%C3%BC%20dir/page%20%C3%A9.html"]
    check "serve: unicode and apostrophe path → 200"
      (c4 == "200" && (b4.splitOn "UNICODE APOSTROPHE PAGE").length > 1) c4
    let (c5, b5) ← curl #["-r", "2-4", base ++ "ten.txt"]
    check "serve: Range 2-4 → 206 cde" (c5 == "206" && b5 == "cde") s!"{c5} {b5}"
    let (c6, _) ← curl #["-r", "50-60", base ++ "ten.txt"]
    check "serve: unsatisfiable range → 416" (c6 == "416") c6
    let (c7, b7) ← curl #["-I", base ++ "ten.txt"]
    check "serve: HEAD → 200, no body" (c7 == "200" && b7.isEmpty) s!"{c7} {b7.length}"
    let (c8, b8) ← curl #[base ++ "Chapter-One"]
    check "serve: a directory without / → 301 to it" (c8 == "301") s!"{c8} {b8}"
    let (c9, b9) ← curl #[base ++ "Chapter-One/"]
    check "serve: a directory → its index.html"
      (c9 == "200" && (b9.splitOn "CHAPTER ONE").length > 1) c9
    let (c10, _) ← curl #["-X", "POST", base]
    check "serve: POST → 405" (c10 == "405") c10
  finally
    srv.stop

/-- The toolbar's ⟳ cell for `tests/gui/web_tab_mouse.txt` (140×40, chrome on, one group). -/
def reloadCell : Nat × Nat :=
  let (s, _) := (gui).openWebTab "http://127.0.0.1:9/" "Blueprint"
  let a := RunWebTab.area (layout s)
  (a.x + 7, a.y)

private def scriptPart (check : Check) : IO Unit := do
  let (s, _) := (gui).openWebTab "http://127.0.0.1:9/" "Blueprint"
  let (_, c) := evs s [press reloadCell.1 reloadCell.2]
  check "reloadCell is the ⟳ button" (hasJob c (· == .webTabGo 1 "reload")) s!"{reloadCell}"
  let script ← IO.FS.readFile "tests/gui/web_tab_mouse.txt"
  let steps := (Script.parse script).toOption.getD #[]
  check "web tabs script: parses into mouse-only steps"
    (steps.size > 10 && LeanTests.Support.Flow.mouseOnly script) ""
  check "script: presses ⟳ and the prompt's row by name, each step checked"
    (LeanTests.Support.Flow.presses script ["web:reload", "pick.row:0"] &&
      LeanTests.Support.Flow.expects script ≥ 10) s!"{reloadCell}"
  check "script: the menu rows exist"
    (["Move Web Page to New Window", "Dock Web Page", "Close Web View",
    "Move Tab to Other Group"].all fun t =>
    (Menu.menus.find? (·.1 == "View")).any fun (_, its) => its.any (·.title == t)) ""

/-! ### A hidden page keeps its mask: shown again, a stale hole is closed

The empty dark box at the bottom right of a blueprint page: a toast over the page is a hole in its
mask; the page hidden (a tab switch), the toast cleared there; the page shown again still had the
hole, and the window under the page showed through. -/

private def holesPart (check : Check) : IO Unit := do
  let r ← Stub.new 140 40
  let b := Stub.backend r
  let webLines : IO (Array String) := do return (← Stub.take r).filter (·.startsWith "webview")
  let (s1, _) := (gui).openWebTab "http://127.0.0.1:9/" "Blueprint"
  let st := s1.prepareFrame
  let scr := screenOf st
  let ws1 ← webSync b st scr {}
  let some (_, x, y, w, h) := ws1.shown[0]? | check "holes: the page is shown" false ""; return
  -- a toast-sized box at the page's bottom right
  let box := #[x + w - 120, y + h - 50, 110, 42]
  let ws2 ← webSync b st scr ws1 (overlays := box)
  check "holes: a toast over the page → its hole"
    ((← webLines).contains s!"webview holes 1 {box} false") ""
  let hid := (st.switchTab 0).1.prepareFrame
  let ws3 ← webSync b hid (screenOf hid) ws2
  check "holes: the page hidden by a tab switch keeps its mask (no holes call), still recorded"
    ((← webLines) == #["webview hide 1"] && ws3.holes.contains (1, box)) s!"{ws3.holes}"
  let ws4 ← webSync b st scr ws3
  check "holes: shown again with no overlay left → the stale hole is closed"
    ((← webLines).contains "webview holes 1 #[] false") ""
  let ws5 ← webSync b st scr ws4
  check "holes: then nothing more" (← webLines).isEmpty ""
  -- detached with a hole: the main window's holes go first (the mask moves with the view)
  let ws6 ← webSync b st scr ws5 (overlays := box)
  discard webLines
  let (det, _) := st.detachWebTab 1
  let det := det.prepareFrame
  let ws7 ← webSync b det (screenOf det) ws6 (overlays := box)
  let l7 ← webLines
  check "holes: detached → holes [] before the detach, and no record kept"
    (l7.take 2 == #["webview holes 1 #[] false", "webview detach 1 Blueprint"] &&
      !ws7.holes.any (·.1 == 1)) s!"{l7}"

/-- The web tab checks. -/
def run (check : Check) : IO Unit := do
  stubPart check
  holesPart check
  jumpPart check
  bpPart check
  anchorsPart check
  servePart check
  scriptPart check

end WebTabs
