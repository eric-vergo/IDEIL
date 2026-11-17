/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import IdeilGui.Menu
import IdeilGui.Script
import Ideil.Project.Search
import LeanTests.Support.Check
import LeanTests.Support.TempDir
import LeanTests.Support.Events
import LeanTests.Support.Mouse
import Ideil.UI.Panel

/-!
# Sorry tracker tests

Checks for the project-wide sorry tracker (`Ideil/UI/Sorries.lean`, `Ideil/UI/RunSorries.lean`,
`Project.Search.sorryHits`), run from `LeanTests/Gui.lean`'s `main`: the scanner (comments, strings,
block / nested / doc comments, `sorry_lemma`, `sorryAx`, `.sorry`, columns), `sorryHits` on a temp
tree (`.lake` and non-Lean files skipped, declaration names), `declBefore`, `mergeSorries` (an open
buffer wins over its stale disk hits, the engine's sorry declarations), the status item (text,
hidden until a scan, both bars, the hit, the click), the reducer (list + scan job, the answer,
Enter jumps, save / F5 / `[Refresh]` re-scan), the panel plumbing (labels, nextTab, session names,
buttons, drawing under the button row), the commands and the Blueprint menu, the cell GUI's cells,
and the steps of `tests/gui/sorry_tracker_mouse.txt` (named targets, an `expect` after each).
-/

namespace SorryTracker

open Ideil.Core Ideil.Term Ideil.UI IdeilGui Ideil.Project
open LeanTests.Support (Check cmd evs hasJob withTempDir)
open LeanTests.Support.Mouse (click)

private def row (text : String) : AuditRow := { text, ok := false, path := "", pos := none }

private def textA : String :=
  "theorem a1 : True := by\n  sorry\n-- sorry in a comment\ndef a2 : Nat := sorry\n"
private def textB : String := "/- sorry in a block -/\ntheorem b1 : 1 = 1 := sorry\n"

/-- The GUI state of `tests/gui/sorry_tracker_mouse.txt` (140×40, sidebar, command bar and chrome
on, no engine, two tabs `/w/A.lean`, `/w/B.lean`). -/
def guiSorries : State :=
  let s : State := { docs := #[{ doc := { path := "/w/A.lean" }, buf := Buffer.ofString textA },
                               { doc := { path := "/w/B.lean" }, buf := Buffer.ofString textB }],
                     cols := 140, rows := 40, isGui := true, engineLabel := "engine off" }
  let s :=
    { s with tree := FileTree.ofRoot "/w" "/", prefs := { s.prefs with sidebar := true } }.initTheme
    {}
  ((s.withBar none).withChrome (some "on")).ensureVisible

/-- The terminal state (140×40, one tab). -/
def tui (root : String := "/w") (text : String := textA) : State :=
  let s : State :=
    { docs := #[{ doc := { path := root ++ "/A.lean" }, buf := Buffer.ofString text }], cols := 140,
      rows := 40 }
  { s.ensureVisible with tree := FileTree.ofRoot root "/" }

/-- The cells the two scripts press (140×40, chrome on): a list row is body row `1 + i` of the panel
(the button row is body row 0), `[Refresh]` is two cells into its label, the status item two cells
in. -/
structure ScriptCells where
  /-- The cell of the `[Refresh]` button: (column, row). -/
  soRefresh : Nat × Nat := (31, 29)
  /-- The cell of the second list row: (column, row). -/
  soRow2 : Nat × Nat := (32, 32)
  /-- The cell of the status item: (column, row). -/
  soStatus : Nat × Nat := (19, 39)

/-- The cells from a state whose panel shows a list tab with the button row. -/
def listCells (s : State) : (Nat × Nat) × (Nat → Nat × Nat) :=
  let l := layout s
  ((l.panel.x + 3, l.panel.y + 1), fun i => (l.panel.x + 4, l.panel.y + 2 + i))

/-- The status item's cell: two cells into `? N sorries`. -/
def statusCellOf (s : State) : Nat × Nat :=
  let t := statusText s
  match RunChrome.sorryItemCols s with
  | some (i, _) => (Ideil.Term.prefixWidth t i + 2, (layout s).status.y)
  | none => (0, (layout s).status.y)

/-- The sorry tracker checks. -/
def run (check : Check) : IO Unit := do
  -- 1. the scanner
  let lines : Array String := #[
    "theorem a : True := by",                                  -- 0
    "  sorry",                                                 -- 1: (1, 2)
    "-- sorry comment",                                        -- 2
    "def s := \"sorry in string\" -- sorry",                   -- 3
    "/- block sorry",                                          -- 4
    "  /- nested sorry -/ still sorry -/ sorry",               -- 5: (5, 36)
    "theorem sorry_lemma : True := sorryAx _",                 -- 6
    "/-- doc sorry -/",                                        -- 7
    "example : True := (sorry)",                               -- 8: (8, 19)
    "def c := 'a' -- sorry",                                   -- 9
    "def q := '\"' ++ \"x\" -- sorry",                         -- 10
    "theorem t : True := Foo.sorry",                           -- 11: (11, 24)
    "theorem u : True := by exact sorry'",                     -- 12
    "/-! module doc sorry -/ sorry"]                           -- 13: (13, 24)
  let hits := Sorries.scanLines lines
  check "scanLines: words only, comments / strings / block comments skipped, columns"
    (hits == #[(1, 2), (5, 36), (8, 19), (11, 24), (13, 24)]) s!"{hits}"
  check "scanLines: an unterminated block comment carries over lines"
    (Sorries.scanLines #["/- open", "sorry", "-/ sorry"] == #[(2, 3)])
    s!"{Sorries.scanLines #["/- open", "sorry", "-/ sorry"]}"
  check "scanLines: empty and blank" (Sorries.scanLines #[] == #[] && Sorries.scanLines
    #["", "   "] == #[]) ""
  -- 2. declBefore / declName?
  let dl : Array String := #["@[simp]", "theorem foo.bar (x : Nat) :", "    True := by", "  sorry",
    "", "instance : Inhabited Nat := ⟨sorry⟩",
    "private def baz := sorry", "example : True := sorry",
      "@[simp, norm_cast] protected lemma Foo.qux.{u} {α : Type u} : True := sorry"]
  check "declBefore: the nearest declaring line above" (Sorries.declBefore dl 3 == "foo.bar" &&
    Sorries.declBefore dl 5 == "instance" &&
    Sorries.declBefore dl 6 == "baz" && Sorries.declBefore dl 7 == "example" && Sorries.declBefore
      dl 8 == "Foo.qux" &&
    Sorries.declBefore #["  sorry", "theorem x : True := sorry"] 0 == "" && Sorries.declBefore #[]
      3 == "") s!"{dl.map Sorries.declName?}"
  check "declName?: not a declaration" (Sorries.declName? "  simp [foo]" == none &&
    Sorries.declName? "open Nat in" == none && Sorries.declName? "" == none) ""
  -- 3. sorryHits on a temp tree
  withTempDir fun tmp => do
    IO.FS.createDirAll (tmp / "sub")
    IO.FS.createDirAll (tmp / ".lake" / "packages")
    IO.FS.writeFile (tmp / "A.lean") textA
    IO.FS.writeFile (tmp / "sub" / "B.lean") textB
    IO.FS.writeFile (tmp / ".lake" / "packages" / "X.lean") "theorem x : True := sorry\n"
    IO.FS.writeFile (tmp / "notes.txt") "sorry\n"
    let disk ← Search.sorryHits tmp
    check "sorryHits: 3 hits, sorted by path, .lake and non-Lean files skipped, decl names"
      (disk.size == 3 &&
      disk[0]? == some { path := tmp / "A.lean", line := 1, col := 2, text := "  sorry",
                         decl := "a1" } &&
      disk[1]? ==
        some { path := tmp / "A.lean", line := 3, col := 16, text := "def a2 : Nat := sorry",
               decl := "a2" } &&
      disk[2]? ==
        some { path := tmp / "sub" / "B.lean", line := 1, col := 22,
               text := "theorem b1 : 1 = 1 := sorry", decl := "b1" }) s!"{repr disk}"
    check "sorry tracker: sorryHits stops at its cap"
        ((← Search.sorryHits tmp (cap := 1)).size ≤ 2) ""
  -- 4. mergeSorries
  let root : System.FilePath := "/w"
  let stale : Array SorryHit :=
    #[{ path := "/w/A.lean", line := 0, col := 20, text := "x", decl := "old" },
    { path := "/w/A.lean", line := 7, col := 0, text := "y", decl := "old2" },
      { path := "/w/B.lean", line := 1, col := 22, text := "", decl := "b1" },
    { path := "/w/sub/C.lean", line := 2, col := 4, text := "", decl := "c1" }]
  let docA : EditorDoc := { doc := { path := "/w/A.lean" }, buf := Buffer.ofString textA }
  let m := Sorries.mergeSorries root "/" stale #[docA]
  check
    "mergeSorries: the open buffer's hits replace its stale disk hits; sorted by path then line"
    (m.map (·.text) ==
    #["? A.lean:2:3  a1", "? A.lean:4:17  a2", "? B.lean:2:23  b1", "? sub/C.lean:3:5  c1"] &&
    m[0]!.path == "/w/A.lean" && m[0]!.pos == some ⟨1, 2⟩ && m[3]!.pos == some ⟨2, 4⟩)
      s!"{m.map (·.text)}"
  let docOut : EditorDoc :=
    { doc := { path := "/elsewhere/D.lean" }, buf := Buffer.ofString "theorem d : True := sorry\n" }
  let docBp : EditorDoc := { doc := { path := "<Blueprint>" }, buf := Buffer.ofString "sorry" }
  check "mergeSorries: tabs outside the root and pseudo tabs are not scanned"
    ((Sorries.mergeSorries root "/" #[] #[docOut, docBp]).isEmpty) ""
  let dsText : Array String := #["theorem c1 : True := by", "  decide", "theorem c2 : True := by",
    "  sorry", "def c3 := 1"]
  let dsDecls : Array UIDeclStatus :=
    #[{ name := "c1", kind := "theorem", start := ⟨0, 0⟩, stop := ⟨1, 10⟩, sel := ⟨0, 8⟩,
        status := .sorry },
    { name := "c2", kind := "theorem", start := ⟨2, 0⟩, stop := ⟨3, 10⟩, sel := ⟨2, 8⟩,
      status := .sorry },
    { name := "c3", kind := "def", start := ⟨4, 0⟩, stop := ⟨4, 10⟩, sel := ⟨4, 4⟩,
      status := .accomplished }]
  let ds : UIDeclStatuses := { decls := dsDecls, text := dsText }
  let docC : EditorDoc :=
    { doc := { path := "/w/C.lean" }, buf := Buffer.ofLines ds.text, declStatus := some ds }
  let mc := Sorries.mergeSorries root "/" #[] #[docC]
  check
    "mergeSorries: an engine sorry with no textual hit is an (engine) row; one with a hit is \
    not doubled" (mc.map (·.text) ==
    #["? C.lean:1:9  c1  (engine)", "? C.lean:4:3  c2"] && mc[0]!.pos == some ⟨0, 8⟩)
      s!"{mc.map (·.text)}"
  check "sorry tracker: the count and the status item text"
      (m.size == 4 && Sorries.statusItem m true ==
    "? 4 sorries" && Sorries.statusItem #[] false == "" &&
    Sorries.statusItem #[] true == "? 0 sorries" && Sorries.statusItem #[row "x"] false ==
      "? 1 sorry") ""
  check "sorry tracker: the glyph style is the warning colour"
    (Panel.glyphStyle {} "? x" == ({ fg := (({} : Theme).diag .warning).fg } : Style) &&
    Panel.glyphStyle {} "○ x" == ({} : Theme).dim &&
    Panel.glyphStyle {} "✓ x" == ({ fg := ({} : Theme).gitAdded.fg } : Style) && Panel.glyphStyle {}
      "plain" == ({} : Style)) ""
  -- 6. the status item: chrome and plain bars, the hit, the click
  let g := guiSorries
  let three := #[row "? a", row "? b", row "? c"]
  let g3 : State := { g with sorries := { rows := three, scanned := true } }
  check "statusLeft: ? 3 sorries after the problems (hidden before any scan)"
    (Chrome.statusLeft g3 == "⊗ 0 ⚠ 0  ? 3 sorries" && Chrome.statusLeft g == "⊗ 0 ⚠ 0" &&
    Chrome.statusLeft { g with sorries := { scanned := true } } == "⊗ 0 ⚠ 0  ? 0 sorries")
      (Chrome.statusLeft g3)
  check "sorry tracker: the status line shows the sorries item"
      (((statusText g3).splitOn "? 3 sorries").length > 1)
    (statusText g3)
  let t3 : State := { tui with sorries := { rows := three, scanned := true } }
  check "plain status: | ? 3 sorries" (((statusText t3).splitOn "| ? 3 sorries").length > 1 &&
    ((statusText tui).splitOn "sorr").length == 1) (statusText t3)
  let sc := statusCellOf g3
  check "statusHit: the item → .sorries (chrome)"
    (RunChrome.statusHit g3 sc.1 == some .sorries && RunChrome.statusHit g3 1 == none &&
    RunChrome.statusHit g sc.1 != some .sorries) s!"{sc} {statusText g3}"
  let pt := statusText t3
  let pIdx := (RunChrome.findSubLast pt "| ? 3 sorries").getD 0
  check "sorry tracker: clicking the item in a plain bar opens the sorries list"
      (RunChrome.statusHit t3 (pIdx + 4) == some .sorries &&
    RunChrome.statusHit t3 (pIdx + 1) == none) s!"{pIdx} {pt}"
  let (k1, kc) := evs g3 (click sc.1 sc.2)
  check "a click on the status item opens the tracker (scan job, the Sorries tab focused)"
    (k1.panel.tab == .sorries && k1.focus == .panel &&
    k1.build.visible && hasJob kc (· == .scanSorries "/w")) s!"{repr kc}"
  check "sorry tracker: the pointer is a hand over the status item"
      (IdeilGui.shapeAt g3 sc.1 sc.2 == .pointingHand) ""
  -- 7. the reducer: the tracker
  let (s1, c1) := cmd g .sorryTracker
  check "Lean: Sorry Tracker: the tab from the buffers at once, focused, a scan job, wanted"
    (s1.panel.tab == .sorries && s1.focus == .panel &&
    s1.build.visible && s1.sorries.wanted && s1.sorries.pending && !s1.sorries.scanned && hasJob c1
      (· == .scanSorries "/w") &&
    s1.panel.sorryRows.map (·.text) ==
      #["? A.lean:2:3  a1", "? A.lean:4:17  a2", "? B.lean:2:23  b1"] && s1.message ==
      RunSorries.scanningMsg) s!"{s1.panel.sorryRows.map (·.text)}"
  let l1 := layout s1
  let scr1 := render s1 140 40
  let rowAt (scr : Screen) (y : Nat) : String := ((scr.rowText y).drop l1.panel.x).toString
  check
    "drawn: [Sorries (3)] in the header, [Refresh] as body row 0, the rows under it in the \
    warning colour" ((((scr1.rowText l1.panel.y).splitOn "[Sorries (3)]").length > 1) &&
    (rowAt scr1 (l1.panel.y + 1)).startsWith " [Refresh]" &&
      (rowAt scr1 (l1.panel.y + 2)).startsWith " ? A.lean:2:3  a1" &&
    (scr1.get (l1.panel.y + 3) (l1.panel.x + 1)).style.fg == (s1.theme.diag .warning).fg &&
    ((scr1.rowText l1.panel.y).splitOn "(Enter jumps, [Refresh] / F5 re-scan").length > 1)
      s!"{rowAt scr1 (l1.panel.y + 1)} | {rowAt scr1 (l1.panel.y + 2)}"
  check
    "the status item shows the buffers' count before the first scan answers (hidden only at 0)"
    (((statusText s1).splitOn "? 3 sorries").length > 1 &&
    ((statusText
      (cmd
      { g with docs := #[{ doc := { path := "/w/E.lean" },
                           buf := Buffer.ofString "def e := 1\n" }] } .sorryTracker).1).splitOn
      "sorr").length == 1) (statusText s1)
  let diskC : Array SorryHit :=
    #[{ path := "/w/C.lean", line := 4, col := 2, text := "  sorry", decl := "c1" },
    { path := "/w/A.lean", line := 0, col := 0, text := "stale", decl := "stale" }]
  let (s2, _) := evs s1 [.app (.sorriesScanned "/w" diskC)]
  check
    "sorriesScanned: disk rows for the closed file, the open one keeps its buffer's, scanned, \
    message" (s2.panel.sorryRows.size == 4 &&
    s2.panel.sorryRows[3]!.text == "? C.lean:5:3  c1" && s2.sorries.scanned && !s2.sorries.pending
      && s2.message == "4 sorries in the project" &&
    ((statusText s2).splitOn "? 4 sorries").length > 1 &&
      (((render s2 140 40).rowText l1.panel.y).splitOn "[Sorries (4)]").length > 1)
      s!"{s2.panel.sorryRows.map (·.text)} {s2.message}"
  let (s2s, _) := evs s1 [.app (.sorriesScanned "/other" diskC)]
  check "sorriesScanned for another root is dropped"
    (s2s.panel.sorryRows.size == 3 && !s2s.sorries.scanned) ""
  let (s3, c3) := evs s2 [.key .down, .key .down, .key .down, .key .enter]
  check "Enter on the C.lean row opens the file at the sorry"
    (c3.contains (.openFile "/w/C.lean" false (some ⟨4, 2⟩)) && s3.focus == .editor &&
    s3.message == "? C.lean:5:3  c1") s!"{repr c3}"
  let (s3b, c3b) := evs s2 [.key .down, .key .down, .key .enter]
  check "Enter on the B.lean row switches to its tab and puts the cursor on the sorry"
    (s3b.doc.path == "/w/B.lean" && s3b.buf.cur == ⟨1, 22⟩ &&
    c3b.contains .docSwitched) s!"{s3b.doc.path} {repr s3b.buf.cur}"
  -- a save: the buffers are merged again at once, the disk is scanned again
  let fixed := { s2 with focus := .editor }.modifyDoc fun d =>
    { d with
      buf := Buffer.ofString
        "theorem a1 : True := by\n  trivial\n-- sorry\ndef a2 : Nat := sorry\n",
      doc := { d.doc with dirty := true } }
  let (s4, c4) := evs fixed [.key (.ctrl 's')]
  check "Ctrl-S: rows recomputed (3) and a scan job"
    (c4.contains .save && hasJob c4 (· == .scanSorries "/w") && s4.sorries.pending &&
    s4.panel.sorryRows.size == 3 && ((statusText s4).splitOn "? 3 sorries").length > 1)
      s!"{repr c4} {s4.panel.sorryRows.map (·.text)}"
  let (_, c5) := evs { s2 with focus := .panel } [.key (.fn 5)]
  check "F5 on the focused Sorries tab re-scans" (hasJob c5 (· == .scanSorries "/w"))
    s!"{repr c5}"
  let (_, c5b) := evs { s2 with focus := .editor } [.key (.fn 5)]
  check "F5 elsewhere does not" (!hasJob c5b (· == .scanSorries "/w")) ""
  let (_, c5c) := evs { g with focus := .editor } [.key (.ctrl 's')]
  check "a save before the tracker was opened scans nothing"
    (!hasJob c5c (fun | .scanSorries _ => true | _ => false)) ""
  let (soRef, rows) := listCells s2
  let (_, c6) := evs s2 (click soRef.1 soRef.2)
  check "[Refresh] click → a scan job" (hasJob c6 (· == .scanSorries "/w")) s!"{soRef}"
  check "shapeAt: hand over [Refresh]" (IdeilGui.shapeAt s2 soRef.1 soRef.2 == .pointingHand) ""
  let (s7, c7) := evs s2 (click (rows 3).1 (rows 3).2)
  check "a click on a row jumps (one click)"
    (c7.contains (.openFile "/w/C.lean" false (some ⟨4, 2⟩)) && s7.focus == .editor)
    s!"{rows 3} {repr c7}"
  let (s7b, _) := evs { s2 with focus := .editor }
    [.mouse { kind := .press, button := .left, col := soRef.1 + 40, row := soRef.2 }]
  check "a press on the button row beside the button only focuses the panel"
    (s7b.focus == .panel && s7b.panel.sorrySel == s2.panel.sorrySel) ""
  -- 9. the panel plumbing
  let p0 : PanelState := {}
  check "Panel.buttons / buttonAt: [Refresh]" ((Panel.buttons .sorries).map (·.cmd) ==
    #[.sorryTracker] &&
    Panel.buttonAt .sorries false 1 == some .sorryTracker && Panel.buttonAt .sorries false 9 ==
      some .sorryTracker && Panel.buttonAt .sorries false 10 == none &&
    Panel.buttonRows .sorries == 1) ""
  check "tabLabels: Sorries (N) once used"
    ((({ p0 with sorriesUsed := true }).tabLabels {} 0).any
    (fun (t : PanelTab × String × Nat × Nat) => t.2.1 == " Sorries (0) ") &&
    !((p0.tabLabels {} 0).any (fun (t : PanelTab × String × Nat × Nat) => t.1 == PanelTab.sorries)))
      ""
  check "setList / listPos / select" ((p0.setList .sorries three).sorryRows.size == 3 &&
    (p0.setList .sorries three).tab == .sorries &&
    ((p0.setList .sorries three).select 2 3 5).listPos == some (2, 0)) ""
  let au := { p0 with tab := .audit, auditRows := #[row "x"] }
  check "nextTab: Audit → Sorries → Scratchpad once used, skipped otherwise"
    (au.nextTab true == .build &&
    ({ au with sorriesUsed := true }).nextTab true == .sorries &&
    ({ au with tab := .sorries, sorriesUsed := true }).nextTab false == .audit &&
      ({ p0 with tab := .build, sorriesUsed := true }).nextTab false == .sorries) ""
  check "session tab names round trip" (panelTabOf? (panelTabName .sorries) == some .sorries) ""
  check "sorry tracker: the panel list holds the sorries" (s2.panelListSize == 4) ""
  let e1 := { s1 with panel := s1.panel.setList .sorries #[] }
  check "drawn: the empty hint once a scan answered" (
    (((render { e1 with sorries := { e1.sorries with scanned := true, pending := false } } 140
      40).rowText
      (l1.panel.y + 2)).splitOn "No sorry in the project").length > 1) ""
  check "drawn: before a scan answered, or while one runs, it says it is scanning, \
      not \"No sorry\""
    ((((render { e1 with sorries := { e1.sorries with scanned := false } } 140 40).rowText
      (l1.panel.y + 2)).splitOn "Scanning the project").length > 1 &&
     (((render { e1 with sorries := { e1.sorries with scanned := true, pending := true } } 140
      40).rowText (l1.panel.y + 2)).splitOn "No sorry").length == 1) ""
  -- 10. commands, menu, scripts
  check "commands: titles, all, noMru"
    (Command.blueprintWorkQueue.title == "Blueprint: Ready to Prove" &&
    Command.sorryTracker.title == "Lean: Sorry Tracker" &&
    Command.all.contains .blueprintWorkQueue && Command.all.contains .sorryTracker &&
      !Command.sorryTracker.noMru && !Command.blueprintWorkQueue.guiOnly &&
    Command.sorryTracker.key == "sorryTracker") ""
  let bp : Option (Array (String × Option Command)) := (Menu.menus.find? (·.1 == "Blueprint")).map
    fun (_, es) => es.map fun e => (e.title, e.cmd)
  let bpTail : Option (Array (String × Option Command)) := bp.map fun ts => ts.extract
    (ts.size - 3) ts.size
  -- Scratchpad in Lean
  let want : Array (String × Option Command) :=
    #[("", none), ("Ready to Prove", some .blueprintWorkQueue),
    ("Sorry Tracker", some .sorryTracker)]
  check "Blueprint menu's last group: Ready to Prove, Sorry Tracker" (bpTail == some want)
    s!"{repr bp}"
  check "Script.parse: menu Blueprint Ready to Prove / Sorry Tracker"
    ((Script.parse "menu Blueprint Ready to Prove\nmenu Blueprint Sorry Tracker\n").toOption.any
    (·.size == 2)) ""
  -- the stub: the menu's Sorry Tracker opens the tab
  let r ← Stub.new 140 40
  let b := Stub.backend r
  r.menuRef.set #[(Menu.flat.findIdx? (·.cmd == some .sorryTracker)).getD 0]
  let some sh ← step b {} { st := g } | check "step" false ""; return
  check "stub: Blueprint ▸ Sorry Tracker shows the tab"
    (sh.st.panel.tab == .sorries && sh.st.focus == .panel && sh.st.build.visible) ""
  -- the scripts and their pinned cells
  let scx : ScriptCells := {}
  check "script cells pinned: sorry tracker" (soRef == scx.soRefresh && rows 2 == scx.soRow2 &&
    sc == scx.soStatus) s!"refresh {soRef} row2 {rows 2} status {sc}"
  -- the GUI script presses the pixel chrome's named targets (the cells above are the cell GUI's)
  -- and checks each step with an `expect`
  let file := "tests/gui/sorry_tracker_mouse.txt"
  let script ← IO.FS.readFile file
  let steps := (Script.parse script).toOption.getD #[]
  check s!"script {file}: mouse-only steps, checked by expect"
    (steps.size > 5 && (script.splitOn "\n").all fun ln =>
    let w := (ln.trimAscii.toString.splitOn " ").head!
    w.isEmpty || w.startsWith "#" || ["wait", "move", "mouse", "menu", "resize", "shot",
      "quit", "expect", "probe"].contains w) ""
  let targets := ["@panel.row:2", "@panel.button:Refresh", "@status:sorries"]
  check s!"script {file}: the menu item, the named targets and a check after each"
    ((script.splitOn "menu Blueprint Sorry Tracker").length > 1 &&
    targets.all (fun t => (script.splitOn s!"mouse press {t}").length > 1) &&
    (script.splitOn "\nexpect ").length > 6) s!"{targets}"

end SorryTracker
