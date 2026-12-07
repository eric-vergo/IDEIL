/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Menu
import IdeilGui.Script
import Ideil.Project.Serve
import Ideil.Project.Docs
import Ideil.Project.ProvedChapter
import LeanTests.WebTabs
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.Support.TempDir
import Ideil.UI.Panel
import Ideil.UI.PxWeb

/-!
# Help menu and the documentation server

Run from `LeanTests/Gui.lean`'s `main`:

1. `Project.Serve` with keys: two sites at once (the manual and a blueprint), a second key does not
   stop the first, the same key and root reuse the server, the same key with another root replaces
   it, `stop key` and `stopAll`;
2. `Project.Docs`: the candidate directories next to an executable (bundle, source tree), a
   directory counts with an `index.html` only, the messages;
3. the reducer: Help: Documentation asks for `serveDocs`; the answer opens a web tab on the URL
   (GUI; a second answer reuses it, a served blueprint keeps its URL) or the viewer (terminal); no
   manual → the reason as the message; Help: About IDEiL; Key Reference under its Help name;
4. Help: Proved Properties opens the chapter's first page directly (with and without the books),
   and the server serves only the pages of the release-written folder, each with the strict policy,
   in any letter case, and refuses every other file there; the chapter's own origin answers its
   pages from memory whatever the request's headers, redirects every other path, reads no file and
   refuses a request without its token; the mark only at the URLs of those pages (never on a 403,
   400, redirect or other file); Back between the two origins after the tab's own ◀ only;
5. the release's chapter (`ProvedChapter`): the release record's form, the program's own bundle,
   the digest of the whole honest chapter equal to `scripts/proved-pages.py digest`'s, and no
   chapter without a record, with another digest, with `IDEIL_DOCS`, for pages outside the bundle,
   for a program outside a bundle or in another one, a changed page, an extra file or a link;
6. the menus: `Help` in the shared tree (Documentation, Proved Properties, Library, Key Reference,
   —, Verify This Build, About IDEiL;
   Key Reference is not in View), the macOS bar ends `Window, Help`, the Help ids run their
   commands, About IDEiL there is the native About panel; the palette lists the commands; the
   mouse script `tests/gui/help_mouse.txt` is mouse-only and uses the Help menu.
-/

namespace HelpMenuDocsServer

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check cmd evs withTempDir)

private def tui : State :=
  { docs := #[{ buf := Buffer.ofString "a\n", doc := { path := "/w/f.lean" } }], cols :=
      100, rows := 24 }

open Ideil.Project.Serve in
private def serve (check : Check) : IO Unit := do
  let fx ← IO.FS.realPath WebTabs.fixture
  let other ← IO.FS.realPath (fx / "Chapter-One")
  let docs ← start other docsKey
  let bp ← start fx "/w/project"
  try
    check "serve: two keys, two servers, two ports" (docs.port != bp.port)
        s!"{docs.port} {bp.port}"
    let (c1, b1) ← WebTabs.curl #[docs.url]
    let (c2, b2) ← WebTabs.curl #[bp.url]
    check "serve: both answer at once (the manual's root, the blueprint's root)"
      (c1 == "200" && (b1.splitOn "CHAPTER ONE").length > 1 && c2 == "200" &&
        (b2.splitOn "Viewer FIXTURE BLUEPRINT").length > 1) s!"{c1} {c2}"
    let again ← start other docsKey
    check "serve: the same key and root reuse the running server" (again.port == docs.port) ""
    let bp2 ← start other "/w/project"
    let (c3, _) ← WebTabs.curl #[docs.url]
    check "serve: another root for a key replaces that key's server only (the docs still answer)"
      (bp2.root == other && c3 == "200" && (← bp.stopRef.get) && !(← docs.stopRef.get)) c3
    stop "/w/project"
    check "serve: stop key ends that server, the other keeps running"
      ((← get? "/w/project").isNone && (← get? docsKey).isSome) ""
    stopAll
    check "serve: stopAll ends every server" ((← get? docsKey).isNone && (← docs.stopRef.get)) ""
  finally
    stopAll

open Ideil.Project.Docs in
private def docsDir (check : Check) : IO Unit := do
  let c := candidates "/A/IDEiL.app/Contents/MacOS/IDEiL"
  check "docs: the bundle's resources first, then the source tree, then the installed app"
    (c.map (·.toString) == ["/A/IDEiL.app/Contents/MacOS/../Resources/docs/html-multi",
      "/A/IDEiL.app/Contents/MacOS/IDEiL.app/Contents/Resources/docs/html-multi",
      "/A/IDEiL.app/Contents/MacOS/../../../manual/_out/html-multi",
      "/Applications/IDEiL.app/Contents/Resources/docs/html-multi"]) s!"{c}"
  let t := candidates "/B/dist/ideil" (some "/Users/u")
  check "docs: the terminal ideil beside IDEiL.app reads the app's manual; ~/Applications last"
    (t[1]?.map (·.toString) == some "/B/dist/IDEiL.app/Contents/Resources/docs/html-multi" &&
      t.getLast?.map (·.toString) ==
        some "/Users/u/Applications/IDEiL.app/Contents/Resources/docs/html-multi") s!"{t}"
  check "docs: a site directory has an index.html"
    ((← isSite WebTabs.fixture) && !(← isSite (WebTabs.fixture ++ "/Viewer"))) ""
  check "docs: the messages name the switch; not found says to install the app, not a script"
    ((Missing.off.message.splitOn "IDEIL_DOCS=off").length > 1 &&
      (Missing.notBuilt.message.splitOn "/Applications").length > 1 &&
      (Missing.notBuilt.message.splitOn "IDEIL_DOCS").length > 1 &&
      (Missing.notBuilt.message.splitOn "scripts/").length == 1) Missing.notBuilt.message

private def reducer (check : Check) : IO Unit := do
  let g := WebTabs.gui
  let (g1, c1) := cmd g .helpDocs
  check "Help: Documentation → serveDocs, a message" (c1.contains (.io .serveDocs) &&
    g1.message == "Opening the IDEiL documentation…") s!"{repr c1}"
  let url := "http://127.0.0.1:43000/"
  let (g2, _) := evs { g1 with site := { g1.site with url? := some "http://127.0.0.1:41234/" } }
    [.app (.docsServed (some url) "")]
  let tabs := g2.webTabs.filter (·.url == url)
  check "docsServed (GUI): a web tab on the manual, titled, the blueprint's URL kept"
    (tabs.size == 1 && g2.cur.kind.isWeb && g2.cur.doc.displayName == "IDEiL Documentation" &&
      g2.site.url? == some "http://127.0.0.1:41234/") s!"{g2.webTabs.map (·.url)}"
  let (g3, _) := evs g2 [.app (.docsServed (some url) "")]
  check "docsServed again: the same tab is reused" (g3.webTabs.size == g2.webTabs.size) ""
  let (g4, c4) := evs g [.app (.docsServed none "The documentation is turned off (IDEIL_DOCS=off)")]
  check "docsServed none: the reason, no tab"
      (g4.message.startsWith "The documentation is turned off" &&
    g4.webTabs.isEmpty && !c4.any (· matches .openUrl _ | .io (.viewerOpen _))) g4.message
  let (t1, tc) := evs tui [.app (.docsServed (some url) "")]
  check "docsServed (terminal): the standalone viewer, else the browser as the fallback"
    (tc.contains (.io (.viewerOpen url)) && t1.webTabs.isEmpty) s!"{repr tc}"
  let (a, _) := cmd g .helpAbout
  check "Help: About IDEiL → the product line and the version"
    ((a.message.splitOn "IDEiL").length > 1 && (a.message.splitOn Ideil.version).length > 1)
        a.message
  let (k, _) := cmd g .helpKeys
  check "Help: Key Reference (helpKeys = help) opens the key reference" (k.mode == .help &&
    Command.helpKeys == Command.help) ""
  check "titles; in the palette's list" (Command.helpDocs.title == "Help: Documentation" &&
    Command.helpAbout.title == "Help: About IDEiL" && Command.all.contains .helpDocs &&
    Command.all.contains .helpAbout && !Command.helpDocs.guiOnly) ""

/-- `curl -i` of `url`: the status code and the whole answer (headers and body). -/
private def curlHead (url : String) : IO (String × String) := do
  let c ← Ideil.Rt.IO.spawnUngated
    { cmd := "/usr/bin/curl", args := #["-s", "-i", "--path-as-is", "--max-time", "5", url],
      stderr := .null }
  let out ← match c.stdout? with | some f => f.readToEnd | none => pure .empty
  discard <| c.wait
  let t := Ideil.Rt.IO.decodeLossy out
  return (((t.splitOn " ").drop 1).headD "", t)

open Ideil.Project.Serve in
private def chapter (check : Check) : IO Unit := do
  -- the command: the chapter's first page, directly
  let g := WebTabs.gui
  let (g1, c1) := cmd g .helpProved
  check "Help: Proved Properties → serveDocs for the chapter's first page at its own origin"
    (c1.contains (.io .serveDocs) && g1.site.docsPage == RunHelp.chapterAsk)
    s!"{repr c1} {g1.site.docsPage}"
  let url := "http://127.0.0.1:43000/t/"
  let ch := "http://127.0.0.1:43001/c/"
  let pages := [ch ++ "Proved-Properties/", ch ++ "Proved-Properties/index.html",
    ch ++ "Proved-Properties/G/", ch ++ "Proved-Properties/G/index.html"]
  let (g2, _) := evs g1 [.app (.docsServed (some url) "" [] ch pages)]
  check "docsServed: the web tab opens on Proved-Properties/ at the chapter's origin"
    (g2.cur.kind.isWeb && g2.webTabs.any (·.url == ch ++ "Proved-Properties/") &&
      g2.site.chapterUrl? == some ch && g2.site.chapterPages == pages)
    s!"{g2.webTabs.map (·.url)}"
  let (g3, _) := evs g1 [.app (.docsServed (some url) "" ["reference"] ch pages)]
  check "docsServed with the books: the manual's mount, then the chapter"
    (g3.webTabs.any (·.url == ch ++ RunHelp.manualPage ++ RunHelp.provedPage))
    s!"{g3.webTabs.map (·.url)}"
  let (g3b, _) := evs g1 [.app (.docsServed (some url) "")]
  check "docsServed without the chapter's origin (every build but a release): the chapter on the \
      manual's, never marked"
    (g3b.webTabs.any (·.url == url ++ "Proved-Properties/") && g3b.site.chapterUrl?.isNone &&
      g3b.site.chapterPages.isEmpty && !g3b.webTabs.any g3b.chapterShown)
    s!"{g3b.webTabs.map (·.url)}"
  let (g4, c4) := cmd g2 .helpProved
  check "Help: Proved Properties with the manual's tab open loads the chapter there"
    (!c4.contains (.io .serveDocs) && g4.webTabs.any (·.url == ch ++ "Proved-Properties/")) ""
  -- the mark: only a loaded page of the chapter's own origin that is one of its pages
  let some w := g2.webTabs.find? (·.url.startsWith ch)
    | do check "a chapter tab" false ""; return
  let loaded := { w with loading := false, failed := false, navTo := "" }
  check "chapterShown: a loaded page of the chapter's origin; not while it loads, after a failure, \
      with a navigation pending, nor on the manual's origin (another letter case, a look-alike)"
    (g2.chapterShown loaded && !g2.chapterShown { loaded with loading := true } &&
      !g2.chapterShown { loaded with failed := true } &&
      !g2.chapterShown { loaded with navTo := url ++ "x/" } &&
      !g2.chapterShown { loaded with url := url ++ "Proved-Properties/" } &&
      !g2.chapterShown { loaded with url := url ++ "proved-properties/" } &&
      !g2.chapterShown { loaded with url := url ++ "Proved-Properties2/" } &&
      !g2.chapterShown { loaded with url := "http://127.0.0.1:43001/x/Proved-Properties/" } &&
      !({ g2 with site := { g2.site with chapterUrl? := none } }).chapterShown loaded)
    s!"{repr loaded.url}"
  -- the origin answers 403 (`..`, a NUL, a backslash), 400 (no leading `/`, bad percent-encoding)
  -- or a redirect at every other URL: none of them is one of its pages, so none gets the mark
  check "chapterShown: the chapter's pages with a fragment; never a URL the origin answers with \
      403, 400, a redirect or another file (an asset, a missing page, another letter case, a query)"
    (g2.chapterShown { loaded with url := ch ++ "Proved-Properties/G/#IdeilProofs___X" } &&
      g2.chapterShown { loaded with url := ch ++ "Proved-Properties/G/index.html#a" } &&
      ["Proved-Properties/../index.html", "Proved-Properties/%2e%2e/", "Proved-Properties/%00/",
        "Proved-Properties/a%5Cb/", "Proved-Properties/%zz/", "Proved-Properties/x.js",
        "Proved-Properties/G/style.css", "Proved-Properties/Missing/", "Proved-Properties/G/sub/",
        "proved-properties/", "Proved-Properties/?q=1", "Proved-Properties//index.html",
        "Proved-Properties/%47/", "Proved-Properties", "", "index.html"].all fun rel =>
        !g2.chapterShown { loaded with url := ch ++ rel }) ""
  -- Back from the manual to the chapter: the view cancels the step to the other origin and reports
  -- it as `open`; after the tab's own ◀ the reducer loads the page, a page's own step does nothing
  let onManual := { loaded with url := url ++ "index.html" }
  let gb := g2.setWebTab onManual
  let (gb1, _) := gb.webAction onManual .back
  let (gb2, _) := evs gb1 [.app (.webEvent "open" w.id (ch ++ "Proved-Properties/"))]
  check "Back from the manual to the chapter: after ◀, the chapter's page is loaded in the tab"
    ((gb2.webTab? w.id).any fun x => x.url == ch ++ "Proved-Properties/" && x.loading &&
      !x.histStep) s!"{(gb2.webTab? w.id).map (·.url)}"
  let (gb3, _) := evs gb [.app (.webEvent "open" w.id (ch ++ "Proved-Properties/"))]
  check "a page's own history.back() to the chapter (no ◀, no press) loads nothing"
    ((gb3.webTab? w.id).any fun x => x.url == url ++ "index.html") ""
  let (gb4, _) := evs gb1 [.app (.webEvent "open" w.id "http://127.0.0.1:43002/z/")]
  check "after ◀, a step to an origin outside the documentation pair is not loaded"
    ((gb4.webTab? w.id).any fun x => x.url == url ++ "index.html" && !x.histStep) ""
  let (gb5, _) := evs gb1 [.app (.webEvent "done" w.id (url ++ "other/"))]
  let (gb6, _) := evs gb5 [.app (.webEvent "open" w.id (ch ++ "Proved-Properties/"))]
  check "the step ◀ asked for ends with its load: a later open of the chapter loads nothing"
    ((gb6.webTab? w.id).any fun x => x.url == url ++ "other/") ""
  let px : PxGeom := { winW := 1440, winH := 900, cellW := 722, cellH := 1800, dpi := 200 }
  let gm := { g2.setWebTab loaded with pxGeom := some px, uiMetrics := { icons := true } }
  let gm := { gm with cols := (PxFrame.gridFor gm px).1, rows := (PxFrame.gridFor gm px).2 }
  check "the toolbar draws the mark and names its target on the chapter's page, and on no other"
    ((PxWeb.targets gm).any (·.1 == "web:chapter") &&
        (PxWeb.targets gm).any (·.1 == "web:reload") &&
      !(PxWeb.targets (gm.setWebTab { loaded with url := url ++ "Proved-Properties/" })).any
        (·.1 == "web:chapter"))
    s!"{(PxWeb.targets gm).map (·.1)} slim {gm.webSlim loaded} cur {gm.curWeb?.map (·.url)}"
  check "a link between the manual's origin and the chapter's stays in the tab"
    (gm.docsPair (url ++ "index.html") (ch ++ "Proved-Properties/") &&
      !gm.docsPair "https://example.com/" (ch ++ "Proved-Properties/")) ""
  check "the command is in the palette, in both UIs"
    (Command.helpProved.title == "Help: Proved Properties" && Command.all.contains .helpProved &&
      !Command.helpProved.guiOnly) ""
  check "chapterAnswer: index pages only, below the folder"
    (chapterAnswer ["/m/Proved-Properties"] "/m/Proved-Properties/index.html" == some true &&
      chapterAnswer ["/m/Proved-Properties"] "/m/Proved-Properties/G/index.html" == some true &&
      chapterAnswer ["/m/Proved-Properties"] "/m/Proved-Properties/G/x.css" == some false &&
      chapterAnswer ["/m/Proved-Properties"] "/m/Proved-Properties/G/s/index.html" == some false &&
      chapterAnswer ["/m/Proved-Properties"] "/m/Proved-Properties2/index.html" == none &&
      chapterAnswer ["/m/Proved-Properties"] "/m/index.html" == none) ""
  -- the server, on a manual with a release-written folder that also holds files of other kinds
  withTempDir fun tmp => do
    let root ← IO.FS.realPath tmp
    for (rel, body) in [("index.html", "ROOT"), ("other/index.html", "OTHER"),
        ("Proved-Properties/index.html", "FIRST"), ("Proved-Properties/G/index.html", "GROUP"),
        ("Proved-Properties/x.js", "SCRIPT"), ("Proved-Properties/G/style.css", "STYLE"),
        ("Proved-Properties/G/sub/index.html", "DEEP")] do
      let f := root / rel
      if let some d := f.parent then IO.FS.createDirAll d
      IO.FS.writeFile f
        s!"<!DOCTYPE html><html><head><script>x()</script></head><body>{body}</body></html>"
    let srv ← listen root (strict := [Ideil.Project.Docs.provedDir root])
    let snap : Array (String × ByteArray) :=
      #[("index.html", "SNAPFIRST".toUTF8), ("G/index.html", "SNAPGROUP".toUTF8)]
    let chs ← listen root (strict := [Ideil.Project.Docs.provedDir root]) (only := some srv.url)
      (chapter := ("Proved-Properties/", snap)) (digest := "d")
    try
      let strictHeader := s!"Content-Security-Policy: {chapterPolicy}"
      let (a, ta) ← curlHead (srv.url ++ "Proved-Properties/")
      let (b, tb) ← curlHead (srv.url ++ "Proved-Properties/G/")
      let (c, tc) ← curlHead (srv.url ++ "proved-properties/g/")
      check "server: the chapter's pages are served with the strict policy (no script)"
        (a == "200" && (ta.splitOn "FIRST").length > 1 && (ta.splitOn strictHeader).length > 1 &&
          b == "200" && (tb.splitOn "GROUP").length > 1 && (tb.splitOn strictHeader).length > 1)
        s!"{a} {b}"
      check "server: another letter case reaches the same folder and gets the same policy"
        (c == "200" && (tc.splitOn strictHeader).length > 1) c
      let (d, _) ← curlHead (srv.url ++ "Proved-Properties/x.js")
      let (e, _) ← curlHead (srv.url ++ "Proved-Properties/G/style.css")
      let (f, _) ← curlHead (srv.url ++ "Proved-Properties/G/sub/")
      check "server: any other file of the folder is refused (403)"
        (d == "403" && e == "403" && f == "403") s!"{d} {e} {f}"
      let (o, to) ← curlHead (srv.url ++ "other/")
      check "server: a page outside the folder keeps the manual's own policy"
        (o == "200" && (to.splitOn "default-src 'self'").length > 1 &&
          (to.splitOn strictHeader).length == 1) o
      check "server: the chapter's pages are never stored, other pages revalidated"
        ((ta.splitOn "Cache-Control: no-store").length > 1 &&
          (to.splitOn "Cache-Control: no-cache").length > 1) ""
      -- the chapter's own origin: its pages from memory, a redirect to the manual's for the rest
      let (p, tp) ← curlHead (chs.url ++ "Proved-Properties/G/")
      let (p2, tp2) ← curlHead (chs.url ++ "Proved-Properties/index.html")
      check "chapter origin: a chapter page from memory (not the disk's), strict policy, \
          never stored"
        (p == "200" && (tp.splitOn "SNAPGROUP").length > 1 && (tp.splitOn "GROUP<").length == 1 &&
          (tp.splitOn strictHeader).length > 1 &&
          (tp.splitOn "Cache-Control: no-store").length > 1 &&
          p2 == "200" && (tp2.splitOn "SNAPFIRST").length > 1) s!"{p} {p2}"
      -- a page written into the folder after the origin started is not served there
      IO.FS.createDirAll (root / "Proved-Properties" / "H")
      IO.FS.writeFile (root / "Proved-Properties" / "H" / "index.html") "LATER"
      let mut redirects := true
      for rel in ["", "index.html", "other/", "other/index.html", "Proved-Properties/x.js",
          "Proved-Properties/G/sub/", "missing/", "Proved-Properties/H/",
          "Proved-Properties/G/?q=1", "proved-properties/g/"] do
        let (q, tq) ← curlHead (chs.url ++ rel)
        redirects := redirects && q == "302" &&
          (tq.splitOn s!"Location: {srv.url}{rel}").length > 1 &&
          (tq.splitOn "OTHER").length == 1 && (tq.splitOn "ROOT").length == 1 &&
          (tq.splitOn "LATER").length == 1
      check "chapter origin: every other path goes to the manual's server, no file is read there"
        redirects ""
      -- without its token, or with another, the origin refuses and names no other server
      let mut tokenless := true
      for t in ["", "x/", s!"{srv.token}/", "other/"] do
        let (q, tq) ← curlHead s!"http://127.0.0.1:{chs.port}/{t}Proved-Properties/G/"
        tokenless := tokenless && q == "403" && (tq.splitOn "Location:").length == 1 &&
          (tq.splitOn "SNAPGROUP").length == 1
      check "chapter origin: a request without its token gets 403 and no redirect" tokenless ""
      -- the page's answer depends on the request line alone: a head of any size or encoding
      let big := String.ofList (List.replicate 70000 'c')
      let cc ← Ideil.Rt.IO.spawnUngated
        { cmd := "/usr/bin/curl", args := #["-s", "-o", "/dev/null", "-w", "%{http_code}",
            "--max-time", "5", "-H", s!"Cookie: x={big}", chs.url ++ "Proved-Properties/G/"],
          stderr := .null }
      let code ← match cc.stdout? with | some h => h.readToEnd | none => pure .empty
      discard <| cc.wait
      let raw (line : String) (rest : ByteArray := .empty) : ByteArray :=
        line.toUTF8 ++ "\r\n".toUTF8 ++ rest
      let t := s!"/{chs.token}/Proved-Properties/G/"
      let hit (r : Option ByteArray) (txt : String) : Bool :=
        r.any fun b => ((Ideil.Rt.IO.decodeLossy b).splitOn txt).length > 1
      check "chapter origin: a page is answered with its bytes whatever the headers (70 KiB of \
          cookies, bytes that are not UTF-8, a head that does not end); another method gets a 303"
        (Ideil.Rt.IO.decodeLossy code == "200" &&
          hit (pageAnswer? chs.pages (raw s!"GET {t} HTTP/1.1" ⟨#[0xff, 0xfe, 0x0d]⟩))
            "SNAPGROUP" &&
          hit (pageAnswer? chs.pages (raw s!"GET {t} HTTP/1.1")) "200 OK" &&
          hit (pageAnswer? chs.pages (raw s!"POST {t} HTTP/1.1")) "303 See Other" &&
          hit (pageAnswer? chs.pages (raw s!"HEAD {t} HTTP/1.1")) "200 OK" &&
          (pageAnswer? chs.pages (raw s!"GET {t}x HTTP/1.1")).isNone &&
          (pageAnswer? chs.pages (raw s!"GET {t}?a HTTP/1.1")).isNone &&
          (pageAnswer? #[] (raw s!"GET {t} HTTP/1.1")).isNone &&
          (pageAnswer? chs.pages (raw "GET /other/Proved-Properties/G/ HTTP/1.1")).isNone &&
          chs.pageUrls.contains s!"http://127.0.0.1:{chs.port}{t}") (Ideil.Rt.IO.decodeLossy code)
    finally
      srv.stop
      chs.stop

open Ideil.Project.ProvedChapter in
/-- The release's chapter: the release record in the identity slot, the program's own bundle, the
pages and their digest (the same as `scripts/proved-pages.py digest`). -/
private def releaseChapter (check : Check) : IO Unit := do
  let d := String.ofList (List.replicate 64 'a')
  check "the release record: after the identity, `|proved-chapter=` and 64 lowercase hex digits"
    (Ideil.provedChapterOf? s!"0.0.1 (commit x){Ideil.chapterTag}{d}" == some d &&
      Ideil.identityOf? s!"0.0.1 (commit x){Ideil.chapterTag}{d}" == some "0.0.1 (commit x)" &&
      Ideil.provedChapterOf? "0.0.1 (commit x)" == none &&
      Ideil.provedChapterOf? s!"{Ideil.chapterTag}{d}" == none &&
      Ideil.provedChapterOf? s!"x{Ideil.chapterTag}{d.toUpper}" == none &&
      Ideil.provedChapterOf? s!"x{Ideil.chapterTag}{d.drop 1}" == none &&
      Ideil.provedChapterOf? s!"x{Ideil.chapterTag}{d}{Ideil.chapterTag}{d}" == none &&
      Ideil.provedChapter? == none) ""
  check "the program's own manual: <name>.app/Contents/MacOS/<program> only"
    (ownManual? "/A/X.app/Contents/MacOS/IDEiL" ==
        some "/A/X.app/Contents/Resources/docs/html-multi" &&
      ownManual? "/A/dist/ideil" == none && ownManual? "/A/.app/Contents/MacOS/IDEiL" == none &&
      ownManual? "/A/X/Contents/MacOS/IDEiL" == none) ""
  withTempDir fun tmp => do
    let t ← IO.FS.realPath tmp
    let manual := t / "X.app" / "Contents" / "Resources" / "docs" / "html-multi"
    let exe := t / "X.app" / "Contents" / "MacOS" / "IDEiL"
    let py (args : Array String) : IO String := do
      let c ← Ideil.Rt.IO.spawnUngated
        { cmd := "/usr/bin/python3", args := #["-I", "-S", "scripts/proved-pages.py"] ++ args,
          stderr := .null }
      let out ← match c.stdout? with | some h => h.readToEnd | none => pure .empty
      discard <| c.wait
      return (Ideil.Rt.IO.decodeLossy out).trimAscii.toString
    -- the honest chapter, written by the release's script from the committed verdict
    let other := t / "docs"
    for m in [manual, other] do
      IO.FS.createDirAll m
      IO.FS.writeFile (m / "index.html") "ROOT"
      discard <| py #["render", "manual/proved-chapter.json", "--origin", "release", "--into",
        (m / "Proved-Properties").toString]
    let some pages ← pagesOf manual | do check "the chapter's pages are read" false ""; return
    let want := digest pages
    check "the digest of the whole honest chapter is the one proved-pages.py digest prints"
      (pages.size > 10 && (← py #["digest", manual.toString]) == want) want
    let ok ← releaseAt exe (some want) none manual
    check "a release: its own bundle's manual, the stamped digest, no IDEIL_DOCS → the chapter"
      (ok.any fun c => c.digest == want && c.pages.size == pages.size) ""
    let negs : List (String × IO (Option Chapter)) := [
      ("no release record (a bundle, a test bundle, a development build)",
        releaseAt exe none none manual),
      ("another digest", releaseAt exe (some d) none manual),
      ("IDEIL_DOCS set", releaseAt exe (some want) (some manual.toString) manual),
      ("the same pages in a folder outside the bundle", releaseAt exe (some want) none other),
      ("the program in another bundle", releaseAt (t / "Y.app" / "Contents" / "MacOS" / "IDEiL")
        (some want) none manual),
      ("the program outside a bundle", releaseAt (t / "dist" / "ideil") (some want) none manual)]
    for (what, act) in negs do
      check s!"no chapter: {what}" (← act).isNone ""
    let planted : List (String × String × IO Unit) := [
      ("a page changed", "Proved-Properties/index.html", do
        let f := manual / "Proved-Properties" / "index.html"
        IO.FS.writeFile f ((← IO.FS.readFile f) ++ " ")),
      ("an extra file", "Proved-Properties/x.css", IO.FS.writeFile
        (manual / "Proved-Properties" / "x.css") ""),
      ("a link", "Proved-Properties/l", do
        discard <| Ideil.Rt.IO.runUngated
          { cmd := "/bin/ln", args := #["-s", other.toString,
              (manual / "Proved-Properties" / "l").toString] }),
      ("a file beside a group's page", "Proved-Properties/IdeilProofs-Core-Text/x.html",
        IO.FS.writeFile (manual / "Proved-Properties" / "IdeilProofs-Core-Text" / "x.html") "")]
    for (what, rel, plant) in planted do
      plant
      check s!"no chapter: {what}" (← releaseAt exe (some want) none manual).isNone ""
      if rel == "Proved-Properties/index.html" then
        let f := manual / rel
        let txt ← IO.FS.readFile f
        IO.FS.writeFile f (txt.dropEnd 1).toString
      else IO.FS.removeFile (manual / rel)
    check "the restored chapter is the release's again"
      (← releaseAt exe (some want) none manual).isSome ""

private def menus (check : Check) : IO Unit := do
  let help := (MenuTree.entries "Help").map (·.title)
  check "tree: Help = Documentation, Proved Properties, Library, Key Reference, —, Verify This \
    Build, About IDEiL"
    (help == #["Documentation", "Proved Properties", "Library", "Key Reference", "",
      "Verify This Build", "About IDEiL"] &&
      MenuTree.names.back? ==
        some "Help") s!"{help}"
  check "tree: Key Reference left the View menu"
    (!(MenuTree.entries "View").any (·.cmd == some .help)) ""
  check "bar: … Terminal, Window, Help (macOS order)"
    ((Menu.menus.map (·.1)).toList.drop 8 == ["Terminal", "Window", "Help"])
        s!"{Menu.menus.map (·.1)}"
  let ids := Menu.flatWithMenu.zipIdx.filterMap fun ((m, e), i) =>
      if m == "Help" then some (e, i) else none
  let docsId := (ids.find? (·.1.title == "Documentation")).map (·.2)
  let provedId := (ids.find? (·.1.title == "Proved Properties")).map (·.2)
  let keysId := (ids.find? (·.1.title == "Key Reference")).map (·.2)
  let about := ids.find? (·.1.title == "About IDEiL")
  check "bar: the Help ids run Help: Documentation, Proved Properties and the key reference"
    ((docsId.bind Menu.eventOf) == some (.app (.command .helpDocs)) &&
      (provedId.bind Menu.eventOf) == some (.app (.command .helpProved)) &&
      (keysId.bind Menu.eventOf) == some (.app (.command .help))) s!"{docsId} {keysId}"
  check "bar: About IDEiL in Help is AppKit's About panel"
    ((about.map (·.1.native)) == some "orderFrontStandardAboutPanel:" &&
        (about.bind (·.1.cmd)).isNone) ""
  check "encode: the Help menu's lines" ((Menu.encode.filter (·.startsWith "Help\t")).size == 7)
      ""
  let tuiRows := (MenuTree.items false "Help").map (·.title)
  check "terminal ≡ menu: Help with its six commands"
      (tuiRows ==
        #["Documentation", "Proved Properties", "Library", "Key Reference", "Verify This Build",
          "About IDEiL"])
      s!"{tuiRows}"
  let script ← IO.FS.readFile "tests/gui/help_mouse.txt"
  let steps := (Script.parse script).toOption.getD #[]
  check "script: parses, mouse-only steps, Help ▸ Documentation and Key Reference"
    (steps.size ≥ 4 && (script.splitOn "\n").all (fun ln =>
      let w := (ln.trimAscii.toString.splitOn " ").head!
      w.isEmpty || w.startsWith "#" ||
      ["wait", "move", "mouse", "menu", "resize", "shot", "quit", "expect"].contains w) &&
      (script.splitOn "menu Help Documentation").length > 1 &&
      (script.splitOn "menu Help Key Reference").length > 1) ""

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  serve check
  docsDir check
  reducer check
  chapter check
  releaseChapter check
  menus check

end HelpMenuDocsServer
