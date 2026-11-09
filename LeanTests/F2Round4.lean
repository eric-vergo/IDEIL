import IdeilGui.Stub
import IdeilGui.Loop
import IdeilGui.Menu
import Ideil.UI.EngineBridge
import Ideil.Project.Build
import Ideil.Project.Blueprint
import Ideil.Project.Html

/-! F-2 of round 4 (QA-2 fix pass, `docs/qa/BUGS.md` QA7-201..208), run from `LeanTests/Gui.lean`'s
`main`: the manifest's realpath respelled under the workspace root and the shell's "same file
never open twice" across spellings (201), a blueprint run's dependency warnings and progress
lines kept out of Problems (203), the TOC's `[Open in Web View]` per shell (204), the panel
header hint cut before the right-hand buttons (205), the button brackets in the hit area (206),
an untitled tab's breadcrumbs (207), form controls separated by a space in parsed HTML (208).
docs/decisions/WP4-F2-fixes.md. -/

namespace F2Round4

open Ideil.Core Ideil.Term Ideil.UI IdeilGui Ideil.Project

abbrev Check := String → Bool → String → IO Unit

private def evs (s : State) (es : List Event) : State × Array Cmd :=
  es.foldl (fun (s, cs) e => let (s', c) := update s e; (s', cs ++ c)) (s, #[])
private def key (k : Key) (m : Mods := {}) : Event := .key k m
private def tdoc (p : String) (text : String := "a\nb\nc") : EditorDoc :=
  { doc := { path := p }, buf := Buffer.ofString text }

/-- The GUI state (140×40, sidebar, command bar and chrome on). -/
def gui (docs : Array EditorDoc) (root : System.FilePath := "") (cols := 140) (rows := 40) (cwd : System.FilePath := "/") : State :=
  let s : State := { docs, cols, rows, isGui := true }
  let s := { s with tree := if root.toString.isEmpty then { cwd } else FileTree.ofRoot root cwd,
                    prefs := { s.prefs with sidebar := true } }.initTheme {}
  ((s.withBar none (some "on")).withChrome (some "on")).ensureVisible

/-- The terminal state (chrome on, no sidebar). -/
def tui (docs : Array EditorDoc) (root : System.FilePath := "") (cols := 120) (rows := 40) : State :=
  let s : State := { docs, cols, rows }
  let s := { s with tree := if root.toString.isEmpty then { cwd := "/" } else FileTree.ofRoot root "/" }
  (s.withChrome (some "on")).ensureVisible

/-- The page row index of the first row whose text contains `needle`. -/
def rowOf (p : BlueprintPage) (needle : String) : Option Nat :=
  p.rows.findIdx? fun r => (r.plain.splitOn needle).length > 1

/-- The cell column range of the first action `f` accepts on row `i`. -/
def actCols (p : BlueprintPage) (i : Nat) (f : RowAction → Bool) : Option (Nat × Nat) :=
  (p.rows[i]?.bind fun r => r.actions.find? fun (_, _, a) => f a).map fun (a, b, _) => (a, b)

private def has (s needle : String) : Bool := (s.splitOn needle).length > 1

def run (check : Check) : IO Unit := do
  -- QA7-201: paths under the root's real path respelled under the root
  check "F2 QA7-201 respellUnder: under the real root → under the root"
    (Blueprint.respellUnder "/tmp/rok4" "/private/tmp/rok4" "/private/tmp/rok4/A/B.lean" == "/tmp/rok4/A/B.lean" &&
     Blueprint.respellUnder "/tmp/rok4" "/private/tmp/rok4" "/private/tmp/rok4" == "/tmp/rok4") ""
  check "F2 QA7-201 respellUnder: other paths and a root that is its own real path are unchanged"
    (Blueprint.respellUnder "/tmp/rok4" "/private/tmp/rok4" "/private/tmp/rok42/B.lean" == "/private/tmp/rok42/B.lean" &&
     Blueprint.respellUnder "/tmp/rok4" "/private/tmp/rok4" "A.lean" == "A.lean" &&
     Blueprint.respellUnder "/w" "/w" "/private/w/A.lean" == "/private/w/A.lean" &&
     Blueprint.respellUnder "/w" "/" "/x.lean" == "/x.lean") ""
  -- readSite on a `/tmp` copy of the fixture whose manifest spells the declaration under the
  -- real path (on macOS `/tmp` → `/private/tmp`, as the Rokicki copy showed)
  let tmpRoot : System.FilePath := s!"/tmp/ideil-f2r4-{← IO.monoNanosNow}"
  IO.FS.createDirAll tmpRoot
  let _ ← IO.Process.run { cmd := "cp", args := #["-R", "tests/fixtures/blueprint/_out", tmpRoot.toString] }
  let real ← IO.FS.realPath tmpRoot
  let outDir := tmpRoot / "_out" / "site" / "html-multi"
  let mp := outDir / "-verso-data" / "blueprint-manifest.json"
  let txt ← IO.FS.readFile mp
  IO.FS.writeFile mp (txt.replace "\"A.lean\"" s!"\"{(real / "A.lean").toString}\"")
  IO.FS.writeFile (tmpRoot / "A.lean") "namespace Test\n-- x\ntheorem thm_a : True := trivial\n"
  let res ← Blueprint.readSite { root := tmpRoot, mainFile := tmpRoot, outDir }
  let site ← match res with
    | .error e => check "F2 QA7-201 readSite on the copy" false e; pure default
    | .ok site => pure site
  let thm := (site.node? "thm_a").getD default
  check "F2 QA7-201 readSite: the manifest's real path is respelled under the root"
    (!site.nodes.isEmpty && (thm.decls[0]?.bind (·.path?)) == some (tmpRoot / "A.lean").toString)
    s!"root {tmpRoot} real {real}: {repr (thm.decls.map (·.path?))}"
  -- the shell's openFile: a tab holds the file under one spelling, a jump names the other
  let s0 := gui #[tdoc (tmpRoot / "A.lean").toString] tmpRoot
  let r ← Stub.new 140 40
  r.events.set #[.app (.declFound "Test.thm_a" (some (real / "A.lean", 2)))]
  match ← step (Stub.backend r) {} { st := s0 } with
  | none => check "F2 QA7-201 step" false ""
  | some sh =>
    check "F2 QA7-201 openFile: the real-path spelling focuses the open tab (no second tab), cursor at the line"
      (sh.st.allDocs.size == 1 && sh.st.doc.path == tmpRoot / "A.lean" && sh.st.buf.cur.line == 2)
      s!"{sh.st.allDocs.map (·.doc.path)} {repr sh.st.buf.cur}"
  -- and the reverse: the tab holds the real path, the tree's spelling is opened
  let s1 := gui #[tdoc (real / "A.lean").toString] tmpRoot
  let r1 ← Stub.new 140 40
  r1.events.set #[.app (.declFound "Test.thm_a" (some (tmpRoot / "A.lean", 1)))]
  match ← step (Stub.backend r1) {} { st := s1 } with
  | none => check "F2 QA7-201 step (reverse)" false ""
  | some sh =>
    check "F2 QA7-201 openFile: the root spelling finds the tab held under the real path"
      (sh.st.allDocs.size == 1 && sh.st.buf.cur.line == 1) s!"{sh.st.allDocs.map (·.doc.path)}"
  -- a different file still opens
  let r2 ← Stub.new 140 40
  IO.FS.writeFile (tmpRoot / "B.lean") "def b := 1\n"
  r2.events.set #[.app (.declFound "b" (some (real / "B.lean", 0)))]
  match ← step (Stub.backend r2) {} { st := s0 } with
  | none => check "F2 QA7-201 step (other file)" false ""
  | some sh =>
    check "F2 QA7-201 openFile: another file still opens a tab" (sh.st.allDocs.size == 2) s!"{sh.st.allDocs.map (·.doc.path)}"

  -- QA7-203: a blueprint run's output: dependency warnings and progress lines are not problems
  let vbpLines : Array String := #[
    "$ lake exe vbp build --verbose",
    "warning: src/VersoBlueprint/Data.lean:443:0: `instFromJsonExcept_versoBlueprint.fromJson`: universes `u_1`, `u_2` only occur together.",
    "✔ [600/929] Replayed VersoBlueprint.Data",
    "warning: src/VersoBlueprint/Data.lean:443:0: `instFromJsonExcept_versoBlueprint`: universes `u_1`, `u_2` only occur together.",
    "Blueprint: starting multi-page HTML traversal",
    "error: blueprint/Chapter.lean:3:1: unknown label 'thm:missing'",
    "Blueprint: finished multi-page HTML traversal in 46ms"]
  check "F2 QA7-203 parseOutputFor: the located lines, never a progress line"
    ((Ideil.Project.parseOutputFor .blueprint vbpLines).map (·.file) == #["src/VersoBlueprint/Data.lean", "src/VersoBlueprint/Data.lean", "blueprint/Chapter.lean"] &&
     Ideil.Project.parseOutputFor .lake vbpLines == Ideil.Project.parseOutput vbpLines &&
     (Ideil.Project.parseOutputFor .blueprintServe (vbpLines.push "Blueprint: skipping blueprint/Chapter.lean:3:1: error: stale")).size == 3) ""
  IO.FS.createDirAll (tmpRoot / "blueprint")
  IO.FS.writeFile (tmpRoot / "blueprint" / "Chapter.lean") "def chapter := 1\n"
  let runB ← Ideil.Project.Run.message tmpRoot vbpLines .blueprint 1
  let dB ← EngineBridge.buildData s0 runB (← runB.snapshot)
  check "F2 QA7-203 buildData (vbp build): only this project's file is an entry; the summary counts it"
    (dB.entries.map (·.file) == #[(tmpRoot / "blueprint" / "Chapter.lean").toString] && dB.summary == "vbp build: exit 1 in 0.0 s, 1 error")
    s!"{dB.entries.map (·.file)} {dB.summary}"
  let runS ← Ideil.Project.Run.message tmpRoot vbpLines .blueprintServe 1
  let dS ← EngineBridge.buildData s0 runS (← runS.snapshot)
  check "F2 QA7-203 buildData (vbp serve): the same" (dS.entries.size == 1) s!"{dS.entries.map (·.file)}"
  let runL ← Ideil.Project.Run.message tmpRoot vbpLines .lake 1
  let dL ← EngineBridge.buildData s0 runL (← runL.snapshot)
  check "F2 QA7-203 buildData (lake build): unchanged, every located line" (dL.entries.size == 3) s!"{dL.entries.map (·.file)}"
  check "F2 QA7-203 Problems: a blueprint run's entries, none about the dependency"
    (((({ s0 with build := { data := dB, visible := true } } : State).problems).map (·.label)) == #["blueprint/Chapter.lean"]) ""

  -- QA7-204: `[Open in Web View]` on the GUI's contents page only
  let th : Theme := {}
  let webRows := Blueprint.wrapLines (Blueprint.tocLines th site) 100
  let tuiRows := Blueprint.wrapLines (Blueprint.tocLines th site false) 100
  check "F2 QA7-204 tocLines: the web-view button only when asked"
    (webRows.any (has ·.plain "[Open in Web View]") && !tuiRows.any (has ·.plain "[Open in Web View]") &&
     tuiRows.any (fun r => r.plain == "[Rebuild]  [Open in Browser]")) s!"{tuiRows.map (·.plain)}"
  let (g, _) := (gui #[tdoc "/w/A.lean"] "/w").openBlueprintDoc site
  let (t, _) := (tui #[tdoc "/w/A.lean"] "/w").openBlueprintDoc site
  let gp := (g.cur.kind.blueprint?).getD default
  let tp := (t.cur.kind.blueprint?).getD default
  check "F2 QA7-204 reader: the GUI's contents page has the button, the terminal's has not"
    ((rowOf gp "[Open in Web View]").isSome && (rowOf tp "[Open in Web View]").isNone && (rowOf tp "[Open in Browser]").isSome && !tp.webView && gp.webView)
    s!"{tp.rows.map (·.plain)}"
  let tScr := render t t.cols t.rows
  let tl := layout t
  let bRow := (rowOf tp "[Rebuild]").getD 0
  check "F2 QA7-204 terminal frame: the button row reads `[Rebuild]  [Open in Browser]`"
    (has (tScr.rowText (tl.text.y + bRow)) "[Rebuild]  [Open in Browser]" && !has (tScr.rowText (tl.text.y + bRow)) "Web View") (tScr.rowText (tl.text.y + bRow))
  -- a chapter page and back keeps the shell's choice
  let (t2, _) := t.bpRunAction (.chapter 0)
  let (t3, _) := t2.bpRunAction .back
  check "F2 QA7-204 after a chapter and back the terminal's contents still hides it"
    ((rowOf ((t3.cur.kind.blueprint?).getD default) "[Open in Web View]").isNone) ""

  -- QA7-206: the brackets of a button are in its hit area (both shells)
  let gRow := (rowOf gp "[Open in Browser]").getD 0
  let (ga, gb) := (actCols gp gRow (· == .openBrowser)).getD (0, 0)
  let tRow := (rowOf tp "[Open in Browser]").getD 0
  let (ta, tb) := (actCols tp tRow (· == .openBrowser)).getD (0, 0)
  let gPlain := gp.rows[gRow]!.plain
  check "F2 QA7-206 actionAt: `[` and `]` of [Open in Browser] act (GUI page)"
    (gp.actionAt gRow (some ga) == some .openBrowser && gp.actionAt gRow (some (gb - 1)) == some .openBrowser &&
     gp.actionAt gRow (some (ga - 1)) == none && gp.actionAt gRow (some gb) == none &&
     (gPlain.toList.getD ga ' ') == '[' && (gPlain.toList.getD (gb - 1) ' ') == ']') s!"{ga} {gb} {gPlain}"
  check "F2 QA7-206 actionAt: the same on the terminal page, and [Rebuild] from its `[`"
    (tp.actionAt tRow (some ta) == some .openBrowser && tp.actionAt tRow (some (tb - 1)) == some .openBrowser &&
     tp.actionAt tRow (some 0) == some .rebuild && tp.actionAt tRow (some 8) == some .rebuild && tp.actionAt tRow (some 9) == none)
    s!"{ta} {tb}"
  -- a press on the `[` cell of the terminal frame starts the server (the reducer's own mouse path)
  let (tm, tc) := update t (.mouse { kind := .press, button := .left, col := tl.text.x + ta, row := tl.text.y + tRow })
  check "F2 QA7-206 terminal press on the `[` cell → Build and Serve" (tc.contains (.blueprint .serve) && tm.blueprint.serving) s!"{repr tc}"

  -- QA7-205: the header hint stops before the right-hand buttons
  check "F2 QA7-205 fitHint: whole, cut to `…`, dropped under the minimum"
    (Panel.fitHint "(F7 rebuild, Esc hides)" 40 == "(F7 rebuild, Esc hides)" &&
     Panel.fitHint "(F7 rebuild, Esc hides)" 12 == "(F7 rebuild…" && Panel.fitHint "(F7 rebuild, Esc hides)" 7 == "") ""
  let hintRow (s : State) : String :=
    let l := layout s
    ((render s s.cols s.rows).rowText l.panel.y).drop l.panel.x |>.toString
  -- the terminal at 80 × 24 with the Scratchpad tab (QA: `(Ente ⤢ ×`)
  let t80 := { tui #[tdoc "/w/A.lean"] "/w" 80 24 with build := { visible := true }, panel := { tab := .scratch } }
  let h80 := hintRow t80
  check "F2 QA7-205 80 cols, Scratchpad: the hint ends in `…` before ` ⤢ ×`, never `(Ente ⤢`"
    (h80.endsWith " ⤢ ×" && has h80 "… ⤢ ×" && !has h80 "(Ente ⤢" && has h80 "[Scratchpad]") h80
  let t120 := { tui #[tdoc "/w/A.lean"] "/w" 120 24 with build := { visible := true }, panel := { tab := .scratch } }
  let h120 := hintRow t120
  check "F2 QA7-205 120 cols, Scratchpad: the hint is whole or cut, never clipped"
    (h120.endsWith " ⤢ ×" && (has h120 "(Enter runs, Up/Down history, Ctrl-L clears, Esc leaves)" || has h120 "… ⤢ ×")) h120
  -- the GUI at 140 × 40 after a vbp build (QA: `(F7 rebuild, Esc hi [⟳] ⤢ ×`)
  let bd : BuildData := { summary := "vbp build: exit 0 in 22.3 s, 0 errors", kind := .blueprint,
                          lines := #["$ lake exe vbp build --verbose"] }
  let g140 := { gui #[tdoc "/w/A.lean"] "/w" with build := { data := bd, visible := true }, panel := { tab := .build } }
  let hg := hintRow g140
  check "F2 QA7-205 GUI 140 cols, Build tab: `[⟳] ⤢ ×` on the right, the hint whole or cut to `…` before it"
    (hg.endsWith " [⟳] ⤢ ×" && (has hg "(F7 rebuild, Esc hides) [⟳]" || has hg "… [⟳]") && !has hg "hi [⟳]") hg
  let g100 := { gui #[tdoc "/w/A.lean"] "/w" 100 40 with build := { data := bd, visible := true }, panel := { tab := .build } }
  let hg100 := hintRow g100
  check "F2 QA7-205 GUI 100 cols: cut or dropped, the buttons intact"
    (hg100.endsWith " [⟳] ⤢ ×" && !has hg100 "hi [⟳]" && !has hg100 "hid [⟳]") hg100
  -- no reserve (chrome off): the hint uses the whole row as before
  let plain := ({ tui #[tdoc "/w/A.lean"] "/w" 80 24 with build := { visible := true }, panel := { tab := .scratch } } : State).withChrome (some "off")
  let hp := hintRow plain
  check "F2 QA7-205 chrome off: nothing reserved" (!hp.endsWith " ⤢ ×") hp

  -- QA7-207: an untitled tab's breadcrumbs are its name (the cwd is another directory)
  let sw := gui #[tdoc "/w/A.lean"] "/w" (cwd := "/Users/eric/Github/IDEIL")
  let (sp, _) := sw.splitEditor
  let crumbs := Chrome.breadcrumbParts sp
  check "F2 QA7-207 split: the blank tab's crumb is `untitled-1.lean` alone"
    (sp.cur.untitled && crumbs.map (·.1) == #["untitled-1.lean"] && crumbs[0]!.2 == .file) s!"{crumbs.map (·.1)}"
  let (sn, _) := RunDisk.newFile sw
  check "F2 QA7-207 New File: the same" ((Chrome.breadcrumbParts sn).map (·.1) == #["untitled-1.lean"]) s!"{(Chrome.breadcrumbParts sn).map (·.1)}"
  check "F2 QA7-207 a named file keeps its directories" ((Chrome.breadcrumbParts sw).map (·.1) == #["A.lean"]) ""
  let sOther := gui #[tdoc "/Users/eric/Github/IDEIL/x/A.lean"] "/w" (cwd := "/Users/eric/Github/IDEIL")
  check "F2 QA7-207 a file outside the root still shows its path" ((Chrome.breadcrumbParts sOther).map (·.1) == #["Users", "eric", "Github", "IDEIL", "x", "A.lean"]) ""

  -- QA7-208: form controls are separate words
  let graph := "<div class=\"bp_graph_controls_primary\"><button type=\"button\" class=\"bp_graph_controls_button\">Legend</button><label class=\"bp_graph_controls_label\" for=\"v\">View</label><select id=\"v\" class=\"bp_graph_view_select\"><option value=\"full\">Full Graph</option></select></div>"
  check "F2 QA7-208 Html.parse: `View Full Graph` (the Dependency Graph page's controls; the button is dropped as before)"
    (Html.parse graph == #[Html.HBlock.para #[.text "View Full Graph"]]) s!"{repr (Html.parse graph)}"
  check "F2 QA7-208 Html.parse: options are separate; plain inline elements still join"
    (Html.parse "<p><select><option>A</option><option>B</option></select></p>" == #[Html.HBlock.para #[.text "A B"]] &&
     Html.parse "<p><span>a</span><span>b</span> c</p>" == #[Html.HBlock.para #[.text "ab c"]] &&
     Html.parse "<p>x<label>Go</label>.</p>" == #[Html.HBlock.para #[.text "x Go ."]]) s!"{repr (Html.parse "<p><select><option>A</option><option>B</option></select></p>")} {repr (Html.parse "<p>x<label>Go</label>.</p>")}"
  -- the copy is removed
  let _ ← IO.Process.run { cmd := "rm", args := #["-rf", tmpRoot.toString] }

end F2Round4
