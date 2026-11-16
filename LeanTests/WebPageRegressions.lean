/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import IdeilGui.Menu
import IdeilGui.Script
import Ideil.UI.EngineBridge
import Ideil.Project.Setup
import Ideil.Project.ThemeFile
import LeanTests.Support.Check
import LeanTests.Support.TempDir
import LeanTests.Support.Events
import LeanTests.Support.Permits
import Ideil.UI.Panel

/-!
# QA fixes: first two real-input passes of the fifth round

Regression checks for the fixes of the first two real-input QA passes of the fifth round
(`docs/qa/round6/FINDINGS-12.md` and the matching rows of `docs/qa/BUGS.md`), run from
`LeanTests/Gui.lean`'s `main`.

## References

* `docs/status/WP5-F12.md`
-/

namespace WebPageRegressions

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check evs withTempDir)

private def cmd (s : State) (c : Command) : State := (Command.run c s).1

/-- The GUI state (140×40, sidebar, command bar and chrome on), as B8's tests. -/
def gui (cols := 140) (rows := 40) (infoview := true) : State :=
  let s : State :=
    { docs := #[{ doc := { path := "/w/a.lean" },
                  buf := Buffer.ofString "theorem t : True := by\n  trivial\n" }], cols, rows,
      isGui := true }
  let s :=
    { s with tree := FileTree.ofRoot "/w" "/",
             prefs := { s.prefs with sidebar := true, infoview } }.initTheme {}
  ((s.withBar none).withChrome (some "on")).ensureVisible

/-- `s` with `u` as the blueprint server's address, so that a page under it counts as IDEiL's own
site and may send `lean:` jumps (an unregistered page's jumps are refused: `WebLinkSource`). -/
def ownSite (s : State) (u := "http://127.0.0.1:9/") : State :=
  { s with site := { s.site with url? := some u } }

/-- the blueprint page beside the code survives focus on the Lean side. -/
def splitInfoview (check : Check) : IO Unit := do
  -- the QA repro: 140 × 40, sidebar on, the infoview on, the page in the other group
  let (s1, _) := (gui).openWebTab "http://127.0.0.1:9/" "Blueprint" (side := true)
  check "QA8-103 setup: the page in the focused right group, split shown"
    (s1.isSplit && s1.cur.kind.isWeb &&
    !(layout s1).splitBorder.isEmpty)
      s!"split={s1.isSplit} web={s1.cur.kind.isWeb} border={repr (layout s1).splitBorder} \
      side={(layout s1).sidebar.w} info={(layout s1).infoview.w} cols={s1.cols}"
  -- focus the Lean group (a click into G1 / Focus Other Group)
  let s2 := cmd s1 .focusOtherGroup
  let l2 := layout s2
  check "QA8-103 focus on the Lean group: the split stays, the infoview yields (pref kept)"
    (!s2.cur.kind.isWeb && !l2.splitBorder.isEmpty && l2.infoview.w == 0 && s2.prefs.infoview &&
     ((s2.otherCur?.map (·.kind.isWeb)).getD false)) s!"{repr l2.splitBorder} {l2.infoview.w}"
  -- the page's `open in editor` link (a jump from the page): same
  let (s3, _) :=
    evs (ownSite s1) [.app (.webEvent "focus" 1 "page"), .app (.webEvent "jump" 1 "lean:decl/t")]
  let l3 := layout s3
  check "QA8-103 open in editor from the page: the Lean group focused, the page's group still shown"
    (!s3.cur.kind.isWeb && !l3.splitBorder.isEmpty && !l3.text2.isEmpty) s!"{repr l3.splitBorder}"
  -- the stub: no `webview hide 1` when the Lean group gets the focus
  let r ← Stub.new 140 40
  let b := Stub.backend r
  let some sh ← step b {} { st := s1 } | check "QA8-103 step" false ""; return
  discard <| Stub.take r
  let some _ ← step b {} { sh with st := s2 } | check "QA8-103 step 2" false ""; return
  let ls := (← Stub.take r).filter (·.startsWith "webview")
  check "QA8-103 stub: the page is not hidden when the Lean group is focused"
    (!ls.contains "webview hide 1") s!"{ls}"
  -- wide enough for both: the infoview shows beside the split
  let w := { s2 with cols := 220 }
  let lw := layout w
  check "QA8-103 220 columns: split and infoview both shown"
    (!lw.splitBorder.isEmpty && lw.infoview.w > 0) ""
  -- too narrow for the split at all: dropped, and restored when the window grows again
  let n := s2.resize 70 40
  let n2 := n.resize 140 40
  check
    "QA8-103 a window too narrow for any split drops it (state kept) and a wider one restores it"
    ((layout n).splitBorder.isEmpty && n.isSplit && !(layout n2).splitBorder.isEmpty) ""
  -- F9 in the narrow split: the pref turns on, the infoview stays hidden, the message says why
  let f0 := { s2 with prefs := { s2.prefs with infoview := false } }
  let (f1, _) := Command.run .toggleInfoview f0
  check "QA8-103 F9 beside a split that leaves no room: pref on, split kept, a message"
    (f1.prefs.infoview && !(layout f1).splitBorder.isEmpty && (layout f1).infoview.w == 0 &&
     f1.message.startsWith "The infoview does not fit beside the split") f1.message
  -- the auto-show (first goals) does not fire while it would not show; it fires once there is room
  let goals : UIGoals := { goals := #[{ type := "True" }] }
  let a1 := f0.applyEngineUpdate { path := some f0.doc.path, goals := some (goals, ⟨0, 0⟩) }
  check "QA8-103 auto-show beside a narrow split: not fired (pref off, autoShown false)"
    (!a1.prefs.infoview && !a1.cur.info.autoShown && !(layout a1).splitBorder.isEmpty) ""
  let a2 := { f0 with cols := 220 }.applyEngineUpdate
    { path := some f0.doc.path, goals := some (goals, ⟨0, 0⟩) }
  check "QA8-103 auto-show with room for both: fired, split kept"
    (a2.prefs.infoview && (layout a2).infoview.w > 0 && !(layout a2).splitBorder.isEmpty) ""
  -- no split: the infoview as before
  let g := cmd (gui) .toggleInfoview |> (cmd · .toggleInfoview)
  check "QA8-103 no split: the infoview shows as before" ((layout g).infoview.w > 0) ""

/-- the engine's workspace for a file of a path package is the enclosing root's. -/
def nestedWorkspace (check : Check) : IO Unit := do
  let fx ← Ideil.Project.absolutize "tests/fixtures/nestedpkg"
  check "QA8-112 normPath / isUnder" (Path.normPathRooted "/a/./b/../c" == "/a/c" &&
    Path.isUnder "/r/./Sub/X.lean" "/r" && !Path.isUnder "/rx/Y.lean" "/r") ""
  check "QA8-112 lakefilePathRequires: Lean `from \"dir\"` and TOML `path = \"dir\"`, not git"
    (Ideil.Project.lakefilePathRequires "/r" "require Noperthedron from \"./Noperthedron\"\nrequire m from git \"https://x\" @ \"v\"\n" == #[("/r/./Noperthedron" : System.FilePath)] &&
     Ideil.Project.lakefilePathRequires "/r" "[[require]]\nname = \"Sub\"\npath = \"Sub\"\n" ==
       #[("/r/Sub" : System.FilePath)]) ""
  let wB ← Ideil.Project.engineWorkspace? (fx / "Sub" / "Sub" / "B.lean")
  let near ← Ideil.Project.find? (fx / "Sub" / "Sub" / "B.lean")
  check "QA8-112 a file of the path package Sub/: nearest lakefile Sub/, engine workspace the root"
    ((near.map (·.root)) == some (fx / "Sub") && (wB.map (·.root)) == some fx)
      s!"{repr (wB.map (·.root))}"
  let wO ← Ideil.Project.engineWorkspace? (fx / "Other" / "Other.lean")
  check "QA8-112 a nested project the root does not require keeps its own workspace"
    ((wO.map (·.root)) == some (fx / "Other")) s!"{repr (wO.map (·.root))}"
  match wO, wB with
  | some o, some b =>
    let mo ← Ideil.Project.missingDeps o
    let mb ← Ideil.Project.missingDeps b
    check "QA8-112 missingDeps: Other's never-downloaded `ghost`; none for the root (Sub/ is there)"
      (mo == #["ghost"] && mb.isEmpty) s!"{mo} {mb}"
    let r ← Ideil.Project.computeSearchPath (← LeanTests.Support.permit .engine) o
      (fx / "Other" / "Other.lean")
    check "QA8-112 computeSearchPath with missing dependencies: no Lake, the not-downloaded warning"
      (r.source == "none" && r.warning? ==
        some "dependencies not downloaded in Other (ghost): Build (F7) fetches them")
        s!"{repr r.warning?}"
  | _, _ => check "QA8-112 workspaces found" false ""
  -- a project copied somewhere under another workspace's `.lake` (a test copy, build output) is
  -- not one of its packages: only `.lake/packages` is
  withTempDir fun tmp => do
    IO.FS.writeFile (tmp / "lakefile.toml") "name = \"outer\"\n"
    IO.FS.createDirAll (tmp / ".lake" / "out" / "p")
    IO.FS.writeFile (tmp / ".lake" / "out" / "p" / "lakefile.toml") "name = \"p\"\n"
    IO.FS.createDirAll (tmp / ".lake" / "packages" / "q")
    IO.FS.writeFile (tmp / ".lake" / "packages" / "q" / "lakefile.toml") "name = \"q\"\n"
    let wp ← Ideil.Project.engineWorkspace? (tmp / ".lake" / "out" / "p" / "P.lean")
    let wq ← Ideil.Project.engineWorkspace? (tmp / ".lake" / "packages" / "q" / "Q.lean")
    check
      "QA8-112 under .lake: a package of .lake/packages uses the root, another project keeps its \
      own"
      ((wp.map (·.root)) == some (tmp / ".lake" / "out" / "p") && (wq.map (·.root)) == some tmp)
      s!"{repr (wp.map (·.root))} {repr (wq.map (·.root))}"

/-- rows of an engine answer for an older text follow the current text at once. -/
def outlineStale (check : Check) : IO Unit := do
  let sym (n : String) (l : Nat) : UISymbol :=
    { name := n, kind := "declaration", selection := (⟨l, 4⟩, ⟨l, 4 + n.length⟩), depth := 0,
      range := (⟨l, 0⟩, ⟨l, 20⟩) }
  -- the engine answered for gen 3 (with `zzz_tmp` on line 2); an undo (gen 4) removed it
  let g0 := gui (infoview := false)
  let d0 := g0.cur
  let d := { d0 with buf := Buffer.ofString "def a : Nat := 1\ndef b : Nat := 2\n", editGen := 4,
                     symbols := #[sym "a" 0, sym "b" 1, sym "zzz_tmp" 2], symbolsGot := some 3,
                     symbolsSyn := false }
  let s := { g0 with docs := #[d], active := 0 }
  let s1 := (RunChrome.kick s).1
  check "QA8-101 kick after an undo: the removed declaration leaves the outline at once"
    ((s1.cur.symbols.map (·.name)) == #["a", "b"]) s!"{s1.cur.symbols.map (·.name)}"
  -- a line inserted above: the engine rows re-anchor to the scan's lines
  let d2 :=
    { d with buf := Buffer.ofString "\ndef a : Nat := 1\ndef b : Nat := 2\ndef c : Nat := 3\n",
             symbols := #[sym "a" 0, sym "b" 1] }
  let s2 := (RunChrome.kick { g0 with docs := #[d2], active := 0 }).1
  check "QA8-101 kick after an insert above: rows re-anchored, the typed `c` listed"
    ((s2.cur.symbols.map fun x => (x.name, x.selection.1.line)) == #[("a", 1), ("b", 2), ("c", 3)])
    s!"{s2.cur.symbols.map fun x => (x.name, x.selection.1.line)}"
  -- a late answer for an older text does not bring the removed name back
  let d3 := { d with symbols := #[], symbolsAsk := some (7, 3, 0) }
  let m := State.engineOutline d3 7 #[sym "a" 0, sym "b" 1, sym "zzz_tmp" 2]
  check "QA8-101 an answer for an older text: rows the current text lacks are dropped"
    ((m.map (·.name)) == #["a", "b"]) s!"{m.map (·.name)}"
  -- an answer for the current text is kept as it is (engine-only rows too)
  let d4 := { d with symbols := #[], symbolsAsk := some (8, 4, 0) }
  let m4 := State.engineOutline d4 8
    #[sym "a" 0, sym "b" 1, { sym "inst" 1 with name := "instReprB" }]
  check "QA8-101 an answer for the current text: unchanged" (m4.size == 3) s!"{m4.map (·.name)}"

/-- a failed load keeps the URL, says why, and ⟳ loads it again; a jump from a
detached page raises the main window. -/
def webFail (check : Check) : IO Unit := do
  let (s1, _) := (gui).openWebTab "https://127.0.0.1:9/nothing" "Web View"
  check "F-12 stale message: `Opening …` while the page loads" (s1.message.startsWith "Opening https://127.0.0.1:9/nothing") s1.message
  let (s2, _) := evs s1 [.app (.webEvent "fail" 1 "https://127.0.0.1:9/nothing\tCould not connect to the server.")]
  let w2 := s2.webTab? 1
  check "QA8-107 fail: the URL kept, the tab marked failed, the message names URL and reason"
    ((w2.map (·.url)) == some "https://127.0.0.1:9/nothing" && (w2.map (·.failed)) == some true &&
     s2.message == "Cannot load https://127.0.0.1:9/nothing: Could not connect to the server. (⟳ tries again)") s2.message
  let (s3, _) :=
    evs s2 [.app (.webEvent "done" 1 "about:blank"), .app (.webEvent "title" 1 "Cannot load page")]
  check "QA8-107 the error page (about:blank) keeps the URL and the tab's title"
    (((s3.webTab? 1).map (·.url)) == some "https://127.0.0.1:9/nothing" && ((s3.webTab? 1).map (·.title)) == some "Web View") ""
  let some w3 := s3.webTab? 1 | check "QA8-107 tab" false ""; return
  let (s4, c4) := s3.webAction w3 .reload
  check "QA8-107 ⟳ after a failure loads the URL again (a new loadSeq, no plain reload)"
    (((s4.webTab? 1).map (·.loadSeq)) == some (w3.loadSeq + 1) && c4.isEmpty) s!"{repr c4}"
  let (s5, _) := evs s4 [.app (.webEvent "done" 1 "http://127.0.0.1:9/ok")]
  check "QA8-107 a later load clears the failure; F-12: the `Opening` message goes with the load"
    (((s5.webTab? 1).map (·.failed)) == some false && s5.message.isEmpty) s5.message
  -- the QA case: WebKit answers a refused URL (port 9) with an empty page and no failure
  let (b1, _) := (gui).openWebTab "http://127.0.0.1:9/nothing" "Web View"
  let (b2, _) := evs b1 [.app (.webEvent "nav" 1 "http://127.0.0.1:9/nothing"), .app (.webEvent "done" 1 "about:blank")]
  check "QA8-107 a refused URL answered by about:blank: URL kept, failed, message"
    (((b2.webTab? 1).map (·.url)) == some "http://127.0.0.1:9/nothing" && ((b2.webTab? 1).map (·.failed)) == some true &&
     b2.message.startsWith "Cannot load http://127.0.0.1:9/nothing") b2.message
  let (_, c6) := s5.webAction ((s5.webTab? 1).getD w3) .reload
  check "QA8-107 ⟳ on a loaded page is a reload"
    (c6.any fun | .io (.webTabGo 1 "reload") => true | _ => false) ""
  -- the detached page's jump
  let (d1, _) := (ownSite s5).detachWebTab 1
  let (_, cj) := evs d1 [.app (.webEvent "focus" 1 "page"), .app (.webEvent "jump" 1 "lean:decl/t")]
  check "QA8-104 a jump from a detached page brings the main window forward (webTabGo id main)"
    (cj.any fun | .io (.webTabGo 1 "main") => true | _ => false) s!"{repr cj}"
  let (_, cj2) := evs (ownSite s5) [.app (.webEvent "focus" 1 "page"),
      .app (.webEvent "jump" 1 "lean:decl/t")]
  check "QA8-104 a jump from a docked page does not"
    (!cj2.any fun | .io (.webTabGo _ "main") => true | _ => false) ""

/-- View ▸ Custom Theme reads the theme file again each time. -/
def themeReread (check : Check) : IO Unit := do
  let g := { (gui) with themeCustom? := some ThemeSpec.light }
  let (_, c) := Command.run .themeCustom g
  check "QA8-110 Custom Theme asks for the file again (no cached spec applied)"
    (c.any fun | .io .readThemeFile => true | _ => false) s!"{repr c}"
  -- the file as edited outside: a keyword colour changed
  withTempDir fun dir => do
    let f := dir / "theme.conf"
    IO.FS.writeFile f (ThemeSpec.light.complete.toText)
    let edited := (← IO.FS.readFile f) ++ "\ntoken.keyword = #00FF00 bold\n"
    IO.FS.writeFile f edited
    let sp? ← Ideil.Project.ThemeFile.read? f
    let (s2, _) := g.themeReadMsg sp? f.toString
    check
      "QA8-110 the answer applies the file's current contents and keeps them as the custom theme"
      (sp?.isSome && s2.themeSpec == sp?.getD {} && s2.themeCustom? == sp? && s2.themeSpec !=
        ThemeSpec.light) ""
    let (s3, _) := g.themeReadMsg none (dir / "gone.conf").toString
    check "QA8-110 a missing file says so"
      (s3.message == "No gone.conf (Preferences: Save Theme writes one)" && s3.themeCustom?.isNone)
      s3.message

/-- Several small fixes: the stale-message rough edges and a few one-line cases. -/
def smallOnes (check : Check) : IO Unit := do
  let (w, _) := (gui).openWebTab "http://127.0.0.1:9/" "Blueprint"
  check "QA8-102 OUTLINE on a web tab: nothing (no `(symbols unavailable)`)"
    (w.outlineEmptyText.isNone) ""
  check "QA8-102 OUTLINE on a text tab still has its wording" ((gui).outlineEmptyText.isSome) ""
  let scr := render w 140 40
  check "QA8-102 the drawn sidebar says no `unavailable` on the web tab"
    (!(List.range 40).any fun r => ((scr.rowText r).splitOn "symbols unavailable").length > 1) ""
  let titles := (ContextMenu.forWebTab 1 true true).map (·.title)
  check "QA8-108 the web tab menu: tab rows, Open in Browser and Move to New Window, no file rows"
    (titles == #["Close", "Close Others", "Open to the Side", "Move to Other Group",
      "Open in Browser", "Move to New Window"]) s!"{titles}"
  -- the tab bar's right press on the web tab uses it
  let l := layout w
  let some (i, _) := (List.range l.tabBar.w).findSome? fun c =>
    (w.tabAt l.tabBar.x (l.tabBar.x + c)).filter (·.1 == w.active)
    | check "QA8-108 web tab cell" false ""; return
  let col := (List.range l.tabBar.w).find?
    (fun c => ((w.tabAt l.tabBar.x (l.tabBar.x + c)).map (·.1)) == some i) |>.getD 0
  let (m, _) :=
    update w
    (.mouse { kind := .press, button := .right, col := l.tabBar.x + col, row := l.tabBar.y })
  let shown := match m.overlay with
    | some (.contextMenu mm) => mm.items.map (fun (x : MenuItem) => x.title)
    | _ => #[]
  check "QA8-108 right press on the web tab: no Diff with HEAD / Compare With…"
    (!shown.isEmpty && !shown.contains "Diff with HEAD" && !shown.contains "Compare With…" &&
      shown.contains "Move to New Window") s!"{shown}"
  -- Reveal on a non-Lean tab
  let (r1, c1) := w.reveal
  check
    "QA8-111 Reveal in Blueprint on a non-Lean tab: says it needs a Lean declaration, looks \
    nothing up"
    (r1.message.startsWith "Reveal in Blueprint needs a Lean declaration" && c1.isEmpty) r1.message
  let md : State :=
    { (gui) with docs := #[{ doc := { path := "/w/README.md" }, buf := Buffer.ofString "New file\n",
                             lang := .markdown }] }
  let (r2, _) := md.reveal
  check "QA8-111 …and on a Markdown file"
    (r2.message.startsWith "Reveal in Blueprint needs a Lean declaration") r2.message
  -- stale messages: the jump's "Looking for …" goes when the file opens; "Restarting engine" when
  -- the engine is back
  let (j, _) :=
    evs (ownSite w) [.app (.webEvent "focus" 1 "page"), .app (.webEvent "jump" 1 "lean:decl/t")]
  check "F-12 stale: `Looking for t in the project…` while the jump runs"
    (j.message.startsWith "Looking for t") j.message
  let (j2, _) := j.declFoundMsg "t" (some ("/w/a.lean", 0))
  check "F-12 stale: the found declaration answers it" (!j2.message.startsWith "Looking for")
    j2.message
  let (r, _) := Command.run .restartEngine (gui)
  let r2 := r.applyEngineUpdate { path := some r.doc.path, engineLabel := some "embedded ◐" }
  let r3 := r2.applyEngineUpdate { path := some r.doc.path, engineLabel := some "embedded idle",
                                   engineRun := some .ready }
  check "F-12 stale: `Restarting engine` stays while busy, goes once the engine says it is idle"
    (r.message == "Restarting engine" && r2.message == "Restarting engine" && r3.message.isEmpty)
      r3.message

/-- The regression checks of the first two real-input QA passes of the fifth round. -/
def run (check : Check) : IO Unit := do
  smallOnes check
  themeReread check
  webFail check
  outlineStale check
  splitInfoview check
  nestedWorkspace check

end WebPageRegressions
