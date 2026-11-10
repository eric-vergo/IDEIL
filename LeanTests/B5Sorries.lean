import IdeilGui.Stub
import IdeilGui.Loop
import IdeilGui.Menu
import IdeilGui.Script
import Ideil.Project.Blueprint
import Ideil.Project.Search

/-! Round 4 B5: the blueprint work queue and the project-wide sorry tracker (`Ideil/UI/Sorries.lean`,
`Ideil/UI/WorkQueue.lean`, `Ideil/UI/RunSorries.lean`, `Project.Search.sorryHits`), run from
`LeanTests/Gui.lean`'s `main`: the scanner (comments, strings, block / nested / doc comments, `sorry_lemma`,
`sorryAx`, `.sorry`, columns), `sorryHits` on a temp tree (`.lake` and non-Lean files skipped, declaration
names), `declBefore`, `mergeSorries` (an open buffer wins over its stale disk hits, the engine's sorry
declarations), the work-queue rows of the fixture manifest and of a synthetic site (ordering, `needs:`,
the jump target), the status item (text, hidden until a scan, both bars, the hit, the click), the reducer
(the tracker: list + scan job, the answer, Enter jumps, save / F5 / `[Refresh]` re-scan; the queue: list
from the site in hand, read first, build first, the answer without a reader tab, `[Refresh]`, a card
jump), the panel plumbing (labels, nextTab, session names, buttons, drawing under the button row), the
commands and the Blueprint menu, and the cells `tests/gui/work_queue_mouse.txt` /
`tests/gui/sorry_tracker_mouse.txt` click. docs/status/WP4-B5.md. -/

namespace B5Sorries

open Ideil.Core Ideil.Term Ideil.UI IdeilGui Ideil.Project

abbrev Check := String → Bool → String → IO Unit

def fix : System.FilePath := "tests/fixtures/blueprint"

private def evs (s : State) (es : List Event) : State × Array Cmd :=
  es.foldl (fun (s, cs) e => let (s', c) := update s e; (s', cs ++ c)) (s, #[])
private def cmd (s : State) (c : Command) : State × Array Cmd := evs s [.app (.command c)]
private def press (c r : Nat) : List Event :=
  [.mouse { kind := .press, button := .left, col := c, row := r }, .mouse { kind := .release, button := .left, col := c, row := r }]
private def hasJob (cs : Array Cmd) (f : AppJob → Bool) : Bool := cs.any fun | .io j => f j | _ => false
private def row (text : String) : AuditRow := { text, ok := false, path := "", pos := none }

def textA : String := "theorem a1 : True := by\n  sorry\n-- sorry in a comment\ndef a2 : Nat := sorry\n"
def textB : String := "/- sorry in a block -/\ntheorem b1 : 1 = 1 := sorry\n"

/-- The GUI state of `tests/gui/sorry_tracker_mouse.txt` (140×40, sidebar, command bar and chrome on,
no engine, two tabs `/w/A.lean`, `/w/B.lean`). -/
def guiSorries : State :=
  let s : State := { docs := #[{ doc := { path := "/w/A.lean" }, buf := Buffer.ofString textA },
                               { doc := { path := "/w/B.lean" }, buf := Buffer.ofString textB }],
                     cols := 140, rows := 40, isGui := true, engineLabel := "engine off" }
  let s := { s with tree := FileTree.ofRoot "/w" "/", prefs := { s.prefs with sidebar := true } }.initTheme {}
  ((s.withBar none (some "on")).withChrome (some "on")).ensureVisible

/-- The text of `tests/fixtures/blueprint/A.lean` (`Test.lem_b` on line 6). -/
def fixtureA : String := "namespace Test\n-- a tiny project for the blueprint tests (round 4 B1 / B2)\ntheorem thm_a (n : Nat) : n + 0 = n := rfl\ndef a : Nat := 1\n\ntheorem lem_b (n : Nat) : n ≤ n * n := Nat.le_mul_self n\nend Test\n"

/-- The GUI state of `tests/gui/work_queue_mouse.txt`: B2's fake project with a built site. -/
def guiWq (root : String := "/w") : State :=
  let s : State := { docs := #[{ doc := { path := root ++ "/A.lean" }, buf := Buffer.ofString fixtureA }],
                     cols := 140, rows := 40, isGui := true }
  let s := { s with tree := FileTree.ofRoot root "/", prefs := { s.prefs with sidebar := true } }.initTheme {}
  let s := ((s.withBar none (some "on")).withChrome (some "on")).ensureVisible
  { s with blueprint := { detected := true, outDir := root ++ "/_out/site/html-multi", outExists := true } }

/-- The terminal state (140×40, one tab). -/
def tui (root : String := "/w") (text : String := textA) : State :=
  let s : State := { docs := #[{ doc := { path := root ++ "/A.lean" }, buf := Buffer.ofString text }], cols := 140, rows := 40 }
  { s.ensureVisible with tree := FileTree.ofRoot root "/" }

/-- The cells the two scripts press (140×40, chrome on): a list row is body row `1 + i` of the panel (the
button row is body row 0), `[Refresh]` is two cells into its label, the status item two cells in. -/
structure ScriptCells where
  wqRefresh : Nat × Nat := (31, 29)
  wqRow0 : Nat × Nat := (32, 30)
  soRefresh : Nat × Nat := (31, 29)
  soRow2 : Nat × Nat := (32, 32)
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

/-- A synthetic site: `x` ready to state (uses a, b), `y` ready to prove (a located declaration), `z`
incomplete (located), `w` formalized, `v` incomplete without any declaration. -/
def synth : UIBlueprintSite :=
  { title := "Synth", chapters := #[{ dir := "c", title := "C" }],
    nodes := #[
      { label := "w", kind := "theorem", title := "Theorem 1", chapter := "c", statementStatus := "formalized", proofStatus := "formalized" },
      { label := "z", kind := "lemma", title := "Lemma 2", chapter := "c", statementStatus := "formalized", proofStatus := "incomplete",
        status := .sorry, decls := #[{ name := "Z.z", status := .sorry, path? := some "Z.lean", line? := some 9 }] },
      { label := "y", kind := "lemma", title := "Lemma 3", chapter := "c", statementStatus := "formalized", proofStatus := "ready",
        status := .missing, decls := #[{ name := "Y.y" }, { name := "Y.y'", path? := some "/abs/Y.lean", line? := some 2 }] },
      { label := "x", kind := "definition", title := "Definition 4", chapter := "c", statementStatus := "ready", proofStatus := "none",
        uses := #[("a", "Theorem A"), ("b", "Lemma B")] },
      { label := "v", kind := "corollary", title := "Corollary 5", chapter := "c", statementStatus := "formalized", proofStatus := "incomplete" }] }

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
  check "B5 scanLines: words only, comments / strings / block comments skipped, columns" (hits == #[(1, 2), (5, 36), (8, 19), (11, 24), (13, 24)]) s!"{hits}"
  check "B5 scanLines: an unterminated block comment carries over lines" (Sorries.scanLines #["/- open", "sorry", "-/ sorry"] == #[(2, 3)]) s!"{Sorries.scanLines #["/- open", "sorry", "-/ sorry"]}"
  check "B5 scanLines: empty and blank" (Sorries.scanLines #[] == #[] && Sorries.scanLines #["", "   "] == #[]) ""
  -- 2. declBefore / declName?
  let dl : Array String := #["@[simp]", "theorem foo.bar (x : Nat) :", "    True := by", "  sorry", "", "instance : Inhabited Nat := ⟨sorry⟩",
    "private def baz := sorry", "example : True := sorry", "@[simp, norm_cast] protected lemma Foo.qux.{u} {α : Type u} : True := sorry"]
  check "B5 declBefore: the nearest declaring line above" (Sorries.declBefore dl 3 == "foo.bar" && Sorries.declBefore dl 5 == "instance" &&
    Sorries.declBefore dl 6 == "baz" && Sorries.declBefore dl 7 == "example" && Sorries.declBefore dl 8 == "Foo.qux" &&
    Sorries.declBefore #["  sorry", "theorem x : True := sorry"] 0 == "" && Sorries.declBefore #[] 3 == "") s!"{dl.map Sorries.declName?}"
  check "B5 declName?: not a declaration" (Sorries.declName? "  simp [foo]" == none && Sorries.declName? "open Nat in" == none && Sorries.declName? "" == none) ""
  -- 3. sorryHits on a temp tree
  let tmp ← IO.FS.createTempDir
  IO.FS.createDirAll (tmp / "sub")
  IO.FS.createDirAll (tmp / ".lake" / "packages")
  IO.FS.writeFile (tmp / "A.lean") textA
  IO.FS.writeFile (tmp / "sub" / "B.lean") textB
  IO.FS.writeFile (tmp / ".lake" / "packages" / "X.lean") "theorem x : True := sorry\n"
  IO.FS.writeFile (tmp / "notes.txt") "sorry\n"
  let disk ← Search.sorryHits tmp
  check "B5 sorryHits: 3 hits, sorted by path, .lake and non-Lean files skipped, decl names" (disk.size == 3 &&
    disk[0]? == some { path := tmp / "A.lean", line := 1, col := 2, text := "  sorry", decl := "a1" } &&
    disk[1]? == some { path := tmp / "A.lean", line := 3, col := 16, text := "def a2 : Nat := sorry", decl := "a2" } &&
    disk[2]? == some { path := tmp / "sub" / "B.lean", line := 1, col := 22, text := "theorem b1 : 1 = 1 := sorry", decl := "b1" }) s!"{repr disk}"
  check "B5 sorryHits: the cap" ((← Search.sorryHits tmp (cap := 1)).size ≤ 2) ""
  IO.FS.removeDirAll tmp
  -- 4. mergeSorries
  let root : System.FilePath := "/w"
  let stale : Array SorryHit := #[{ path := "/w/A.lean", line := 0, col := 20, text := "x", decl := "old" },
    { path := "/w/A.lean", line := 7, col := 0, text := "y", decl := "old2" }, { path := "/w/B.lean", line := 1, col := 22, text := "", decl := "b1" },
    { path := "/w/sub/C.lean", line := 2, col := 4, text := "", decl := "c1" }]
  let docA : EditorDoc := { doc := { path := "/w/A.lean" }, buf := Buffer.ofString textA }
  let m := Sorries.mergeSorries root "/" stale #[docA]
  check "B5 mergeSorries: the open buffer's hits replace its stale disk hits; sorted by path then line" (m.map (·.text) ==
    #["? A.lean:2:3  a1", "? A.lean:4:17  a2", "? B.lean:2:23  b1", "? sub/C.lean:3:5  c1"] &&
    m[0]!.path == "/w/A.lean" && m[0]!.pos == some ⟨1, 2⟩ && m[3]!.pos == some ⟨2, 4⟩) s!"{m.map (·.text)}"
  let docOut : EditorDoc := { doc := { path := "/elsewhere/D.lean" }, buf := Buffer.ofString "theorem d : True := sorry\n" }
  let docBp : EditorDoc := { doc := { path := "<Blueprint>" }, buf := Buffer.ofString "sorry" }
  check "B5 mergeSorries: tabs outside the root and pseudo tabs are not scanned" ((Sorries.mergeSorries root "/" #[] #[docOut, docBp]).isEmpty) ""
  let dsText : Array String := #["theorem c1 : True := by", "  decide", "theorem c2 : True := by", "  sorry", "def c3 := 1"]
  let dsDecls : Array UIDeclStatus := #[{ name := "c1", kind := "theorem", start := ⟨0, 0⟩, stop := ⟨1, 10⟩, sel := ⟨0, 8⟩, status := .sorry },
    { name := "c2", kind := "theorem", start := ⟨2, 0⟩, stop := ⟨3, 10⟩, sel := ⟨2, 8⟩, status := .sorry },
    { name := "c3", kind := "def", start := ⟨4, 0⟩, stop := ⟨4, 10⟩, sel := ⟨4, 4⟩, status := .accomplished }]
  let ds : UIDeclStatuses := { decls := dsDecls, text := dsText }
  let docC : EditorDoc := { doc := { path := "/w/C.lean" }, buf := Buffer.ofLines ds.text, declStatus := some ds }
  let mc := Sorries.mergeSorries root "/" #[] #[docC]
  check "B5 mergeSorries: an engine sorry with no textual hit is an (engine) row; one with a hit is not doubled" (mc.map (·.text) ==
    #["? C.lean:1:9  c1  (engine)", "? C.lean:4:3  c2"] && mc[0]!.pos == some ⟨0, 8⟩) s!"{mc.map (·.text)}"
  check "B5 sorryCount / statusItem" (Sorries.sorryCount m == 4 && Sorries.statusItem m true == "? 4 sorries" && Sorries.statusItem #[] false == "" &&
    Sorries.statusItem #[] true == "? 0 sorries" && Sorries.statusItem #[row "x"] false == "? 1 sorry") ""
  -- 5. the work queue rows: the fixture site
  let froot := (← IO.currentDir) / fix
  let site ← match ← Blueprint.readSite { root := froot, mainFile := froot, outDir := froot / "_out" / "site" / "html-multi" } with
    | .ok s => pure s
    | .error e => check "B5 readSite" false e; return
  let wq := WorkQueue.rows site froot
  check "B5 workQueueRows (fixture): the incomplete lemma, its located declaration (A.lean line 5)" (wq.size == 1 &&
    wq[0]!.text == "? proof lemma lem_b — Lemma 1.2" && wq[0]!.path == froot / "A.lean" && wq[0]!.pos == some ⟨5, 0⟩ && !wq[0]!.ok &&
    WorkQueue.labels site == #["lem_b"] && Blueprint.workQueueRows site froot == wq) s!"{repr wq}"
  let sq := WorkQueue.rows synth "/r"
  check "B5 workQueueRows (synthetic): statements first with needs:, then ready proofs, then incomplete; jumps" (sq.map (·.text) ==
    #["○ statement definition x — Definition 4  needs: a, b", "○ proof lemma y — Lemma 3", "? proof lemma z — Lemma 2", "? proof corollary v — Corollary 5"] &&
    sq[0]!.pos == none && sq[0]!.path == "" && sq[1]!.path == "/abs/Y.lean" && sq[1]!.pos == some ⟨2, 0⟩ && sq[1]!.ok &&
    sq[2]!.path == "/r/Z.lean" && sq[2]!.pos == some ⟨9, 0⟩ && sq[3]!.pos == none &&
    WorkQueue.labels synth == #["x", "y", "z", "v"]) s!"{sq.map (·.text)}"
  check "B5 glyphStyle" (Panel.glyphStyle {} "? x" == ({ fg := (({} : Theme).diag .warning).fg } : Style) && Panel.glyphStyle {} "○ x" == ({} : Theme).dim &&
    Panel.glyphStyle {} "✓ x" == ({ fg := ({} : Theme).gitAdded.fg } : Style) && Panel.glyphStyle {} "plain" == ({} : Style)) ""
  -- 6. the status item: chrome and plain bars, the hit, the click
  let g := guiSorries
  let three := #[row "? a", row "? b", row "? c"]
  let g3 : State := { g with sorries := { rows := three, scanned := true } }
  check "B5 statusLeft: ? 3 sorries after the problems (hidden before any scan)" (Chrome.statusLeft g3 == "⊗ 0 ⚠ 0  ? 3 sorries" && Chrome.statusLeft g == "⊗ 0 ⚠ 0" &&
    Chrome.statusLeft { g with sorries := { scanned := true } } == "⊗ 0 ⚠ 0  ? 0 sorries") (Chrome.statusLeft g3)
  check "B5 statusChrome shows the item" (((statusText g3).splitOn "? 3 sorries").length > 1) (statusText g3)
  let t3 : State := { tui with sorries := { rows := three, scanned := true } }
  check "B5 plain status: | ? 3 sorries" (((statusText t3).splitOn "| ? 3 sorries").length > 1 && ((statusText tui).splitOn "sorr").length == 1) (statusText t3)
  let sc := statusCellOf g3
  check "B5 statusHit: the item → .sorries (chrome)" (RunChrome.statusHit g3 sc.1 == some .sorries && RunChrome.statusHit g3 1 == none &&
    RunChrome.statusHit g sc.1 != some .sorries) s!"{sc} {statusText g3}"
  let pt := statusText t3
  let pIdx := (RunChrome.findSubLast pt "| ? 3 sorries").getD 0
  check "B5 statusHit (plain bar)" (RunChrome.statusHit t3 (pIdx + 4) == some .sorries && RunChrome.statusHit t3 (pIdx + 1) == none) s!"{pIdx} {pt}"
  let (k1, kc) := evs g3 (press sc.1 sc.2)
  check "B5 a click on the status item opens the tracker (scan job, the Sorries tab focused)" (k1.panel.tab == .sorries && k1.focus == .panel &&
    k1.build.visible && hasJob kc (· == .scanSorries "/w")) s!"{repr kc}"
  check "B5 shapeAt: hand over the status item" (IdeilGui.shapeAt g3 sc.1 sc.2 == .pointingHand) ""
  -- 7. the reducer: the tracker
  let (s1, c1) := cmd g .sorryTracker
  check "B5 Lean: Sorry Tracker: the tab from the buffers at once, focused, a scan job, wanted" (s1.panel.tab == .sorries && s1.focus == .panel &&
    s1.build.visible && s1.sorries.wanted && s1.sorries.pending && !s1.sorries.scanned && hasJob c1 (· == .scanSorries "/w") &&
    s1.panel.sorryRows.map (·.text) == #["? A.lean:2:3  a1", "? A.lean:4:17  a2", "? B.lean:2:23  b1"] && s1.message == RunSorries.scanningMsg) s!"{s1.panel.sorryRows.map (·.text)}"
  let l1 := layout s1
  let scr1 := render s1 140 40
  let rowAt (scr : Screen) (y : Nat) : String := ((scr.rowText y).drop l1.panel.x).toString
  check "B5 drawn: [Sorries (3)] in the header, [Refresh] as body row 0, the rows under it in the warning colour" ((((scr1.rowText l1.panel.y).splitOn "[Sorries (3)]").length > 1) &&
    (rowAt scr1 (l1.panel.y + 1)).startsWith " [Refresh]" && (rowAt scr1 (l1.panel.y + 2)).startsWith " ? A.lean:2:3  a1" &&
    (scr1.get (l1.panel.y + 3) (l1.panel.x + 1)).style.fg == (s1.theme.diag .warning).fg &&
    ((scr1.rowText l1.panel.y).splitOn "(Enter jumps, [Refresh] / F5 re-scan").length > 1) s!"{rowAt scr1 (l1.panel.y + 1)} | {rowAt scr1 (l1.panel.y + 2)}"
  check "B5 the status item shows the buffers' count before the first scan answers (hidden only at 0)" (((statusText s1).splitOn "? 3 sorries").length > 1 &&
    ((statusText (cmd { g with docs := #[{ doc := { path := "/w/E.lean" }, buf := Buffer.ofString "def e := 1\n" }] } .sorryTracker).1).splitOn "sorr").length == 1) (statusText s1)
  let diskC : Array SorryHit := #[{ path := "/w/C.lean", line := 4, col := 2, text := "  sorry", decl := "c1" },
    { path := "/w/A.lean", line := 0, col := 0, text := "stale", decl := "stale" }]
  let (s2, _) := evs s1 [.app (.sorriesScanned "/w" diskC)]
  check "B5 sorriesScanned: disk rows for the closed file, the open one keeps its buffer's, scanned, message" (s2.panel.sorryRows.size == 4 &&
    s2.panel.sorryRows[3]!.text == "? C.lean:5:3  c1" && s2.sorries.scanned && !s2.sorries.pending && s2.message == "4 sorries in the project" &&
    ((statusText s2).splitOn "? 4 sorries").length > 1 && (((render s2 140 40).rowText l1.panel.y).splitOn "[Sorries (4)]").length > 1) s!"{s2.panel.sorryRows.map (·.text)} {s2.message}"
  let (s2s, _) := evs s1 [.app (.sorriesScanned "/other" diskC)]
  check "B5 sorriesScanned for another root is dropped" (s2s.panel.sorryRows.size == 3 && !s2s.sorries.scanned) ""
  let (s3, c3) := evs s2 [.key .down, .key .down, .key .down, .key .enter]
  check "B5 Enter on the C.lean row opens the file at the sorry" (c3.contains (.openFile "/w/C.lean" false (some ⟨4, 2⟩)) && s3.focus == .editor &&
    s3.message == "? C.lean:5:3  c1") s!"{repr c3}"
  let (s3b, c3b) := evs s2 [.key .down, .key .down, .key .enter]
  check "B5 Enter on the B.lean row switches to its tab and puts the cursor on the sorry" (s3b.doc.path == "/w/B.lean" && s3b.buf.cur == ⟨1, 22⟩ &&
    c3b.contains .docSwitched) s!"{s3b.doc.path} {repr s3b.buf.cur}"
  -- a save: the buffers are merged again at once, the disk is scanned again
  let fixed := { s2 with focus := .editor }.modifyDoc fun d => { d with buf := Buffer.ofString "theorem a1 : True := by\n  trivial\n-- sorry\ndef a2 : Nat := sorry\n", doc := { d.doc with dirty := true } }
  let (s4, c4) := evs fixed [.key (.ctrl 's')]
  check "B5 Ctrl-S: rows recomputed (3) and a scan job" (c4.contains .save && hasJob c4 (· == .scanSorries "/w") && s4.sorries.pending &&
    s4.panel.sorryRows.size == 3 && ((statusText s4).splitOn "? 3 sorries").length > 1) s!"{repr c4} {s4.panel.sorryRows.map (·.text)}"
  let (_, c5) := evs { s2 with focus := .panel } [.key (.fn 5)]
  check "B5 F5 on the focused Sorries tab re-scans" (hasJob c5 (· == .scanSorries "/w")) s!"{repr c5}"
  let (_, c5b) := evs { s2 with focus := .editor } [.key (.fn 5)]
  check "B5 F5 elsewhere does not" (!hasJob c5b (· == .scanSorries "/w")) ""
  let (_, c5c) := evs { g with focus := .editor } [.key (.ctrl 's')]
  check "B5 a save before the tracker was opened scans nothing" (!hasJob c5c (fun | .scanSorries _ => true | _ => false)) ""
  let (soRef, rows) := listCells s2
  let (_, c6) := evs s2 (press soRef.1 soRef.2)
  check "B5 [Refresh] click → a scan job" (hasJob c6 (· == .scanSorries "/w")) s!"{soRef}"
  check "B5 shapeAt: hand over [Refresh]" (IdeilGui.shapeAt s2 soRef.1 soRef.2 == .pointingHand) ""
  let (s7, c7) := evs s2 (press (rows 3).1 (rows 3).2)
  check "B5 a click on a row jumps (one click)" (c7.contains (.openFile "/w/C.lean" false (some ⟨4, 2⟩)) && s7.focus == .editor) s!"{rows 3} {repr c7}"
  let (s7b, _) := evs { s2 with focus := .editor } [.mouse { kind := .press, button := .left, col := soRef.1 + 40, row := soRef.2 }]
  check "B5 a press on the button row beside the button only focuses the panel" (s7b.focus == .panel && s7b.panel.sorrySel == s2.panel.sorrySel) ""
  -- 8. the reducer: the work queue (the fixture site in hand)
  let froot := froot.toString
  let w0 := { guiWq froot with blueprint := { (guiWq froot).blueprint with page? := some { site } } }
  let (w1, wc1) := cmd w0 .blueprintWorkQueue
  check "B5 Blueprint: Work Queue with the site in hand: the list, focused, no job" (w1.panel.tab == .workQueue && w1.focus == .panel && w1.build.visible &&
    w1.panel.wqRows.map (·.text) == #["? proof lemma lem_b — Lemma 1.2"] && w1.panel.wqLabels == #["lem_b"] && !hasJob wc1 (fun | .readBlueprint .. => true | _ => false) &&
    w1.message == "Work queue: 1 item (2 nodes)" && w1.workQueue.wanted) s!"{w1.message} {repr wc1}"
  let (w2, _) := evs w1 [.key .enter]
  check "B5 Enter on the lem_b row puts the cursor on A.lean line 6 (the open tab)" (w2.buf.cur == ⟨5, 0⟩ && w2.focus == .editor && w2.doc.path.toString == froot ++ "/A.lean" &&
    w2.nav.back.size > w1.nav.back.size) s!"{repr w2.buf.cur}"
  let wOther := { w1 with docs := w1.docs.push { doc := { path := froot ++ "/B.lean" }, buf := Buffer.ofString "x" }, active := 1 }
  let (_, wc2) := evs wOther [.key .enter]
  check "B5 Enter from another tab switches to A.lean at line 6" ((evs wOther [.key .enter]).1.buf.cur == ⟨5, 0⟩ && wc2.contains .docSwitched) s!"{repr wc2}"
  let lw := layout w1
  check "B5 drawn: [Work Queue (1)], [Refresh], the row" ((((render w1 140 40).rowText lw.panel.y).splitOn "[Work Queue (1)]").length > 1 &&
    (((render w1 140 40).rowText (lw.panel.y + 1)).drop lw.panel.x).toString.startsWith " [Refresh]" &&
    (((render w1 140 40).rowText (lw.panel.y + 2)).drop lw.panel.x).toString.startsWith " ? proof lemma lem_b") ""
  let (wqRef, wrows) := listCells w1
  let (w3, _) := evs { w1 with focus := .editor } (press (wrows 0).1 (wrows 0).2)
  check "B5 a click on the row jumps" (w3.buf.cur == ⟨5, 0⟩ && w3.focus == .editor) s!"{wrows 0} {repr w3.buf.cur}"
  let (w4, wc4) := evs w1 (press wqRef.1 wqRef.2)
  check "B5 [Refresh] → readBlueprint job for the queue" (hasJob wc4 (fun | .readBlueprint _ o => o.toString == froot ++ "/_out/site/html-multi" | _ => false) &&
    w4.workQueue.pendingRead) s!"{repr wc4}"
  -- no site yet: read first; the answer fills the queue without a reader tab
  let (r1, rc1) := cmd (guiWq froot) .blueprintWorkQueue
  check "B5 Work Queue with _out but no site: read first (pendingRead)" (hasJob rc1 (fun | .readBlueprint .. => true | _ => false) && r1.workQueue.pendingRead &&
    r1.message == "Reading the blueprint…") r1.message
  let (r2, _) := evs r1 [.app (.blueprintRead (.ok site))]
  check "B5 the read answer: the queue listed, page? kept, no reader tab" (r2.panel.tab == .workQueue && r2.panel.wqRows.size == 1 && r2.docs.size == 1 &&
    !r2.workQueue.pendingRead && r2.blueprint.page?.isSome && r2.message.startsWith "Work queue: 1 item") s!"{r2.docs.size} {r2.message}"
  let (r2e, _) := evs r1 [.app (.blueprintRead (.error "boom"))]
  check "B5 a failed read for the queue: message, flag cleared" (r2e.message == "Blueprint: boom" && !r2e.workQueue.pendingRead) ""
  let (r3, _) := evs r2 [.app (.command .blueprintOpenReader), .app (.blueprintRead (.ok site))]  -- round 5 B8
  check "B5 Blueprint: Open afterwards still opens the reader (and keeps the queue's rows)" (r3.cur.kind.isBlueprint && r3.panel.wqRows.size == 1) ""
  -- no _out: build first; the build ending re-reads for the queue
  let nb : State := { guiWq froot with blueprint := { detected := true, outDir := froot ++ "/_out/site/html-multi", outExists := false } }
  let (b1, bc1) := cmd nb .blueprintWorkQueue
  check "B5 Work Queue with no _out: build first" (bc1.contains (.blueprint .build) && b1.workQueue.pendingRead && b1.blueprint.building) ""
  let b2 := b1.applyEngineUpdate { blueprint := some { building? := some true } }
  let (b2, _) := evs b2 [.tick 1]
  let b3 := b2.applyEngineUpdate { blueprint := some { building? := some false, exit? := some (some 0), outExists? := some true } }
  let (b4, bc4) := evs b3 [.tick 2]
  check "B5 the build ended: the site is read for the queue (once)" ((bc4.filter fun c => c matches .io (.readBlueprint _ _)).size == 1 && b4.workQueue.pendingRead) s!"{repr bc4}"
  let (b5, _) := evs b4 [.app (.blueprintRead (.ok site))]
  check "B5 … and listed" (b5.panel.wqRows.size == 1 && b5.docs.size == 1) ""
  -- a later successful build refreshes the queue; B2's pending open reads only once
  let b6 := b5.applyEngineUpdate { blueprint := some { building? := some true } }
  let (b6, _) := evs b6 [.tick 3]
  let b7 := b6.applyEngineUpdate { blueprint := some { building? := some false, exit? := some (some 0) } }
  let (b8, bc8) := evs b7 [.tick 4]
  check "B5 every later build refreshes the queue" ((bc8.filter fun c => c matches .io (.readBlueprint _ _)).size == 1) s!"{repr bc8}"
  let (b9, bc9) := evs { b7 with blueprint := { b7.blueprint with pendingOpen := some { tab := true } } } [.tick 5]
  check "B5 with B2's pending open the read is not doubled, the answer opens the reader and refreshes the queue"
    ((bc9.filter fun c => c matches .io (.readBlueprint _ _)).size == 1 && !b9.workQueue.pendingRead &&
     (let (b10, _) := evs b9 [.app (.blueprintRead (.ok site))]; b10.cur.kind.isBlueprint && b10.panel.wqRows.size == 1)) s!"{repr bc9}"
  let (fb, _) := evs b8 [.app (.blueprintRead (.ok site)), .app (.command .blueprintWorkQueue)]
  let fb := fb.applyEngineUpdate { blueprint := some { building? := some true } }
  let (fb, _) := evs fb [.tick 9]
  check "B5 a failed build reads nothing" (let b := fb.applyEngineUpdate { blueprint := some { building? := some false, exit? := some (some 1) } };
    !(hasJob (evs b [.tick 10]).2 fun | .readBlueprint .. => true | _ => false)) ""
  let (nd, _) := cmd { guiWq froot with blueprint := {} } .blueprintWorkQueue
  check "B5 no blueprint: a message" (nd.message == RunSorries.noBlueprintMsg) nd.message
  -- a row without a located declaration opens the card in the reader
  let sy := { guiWq froot with blueprint := { (guiWq froot).blueprint with page? := some { site := synth } } }
  let (y1, _) := cmd sy .blueprintWorkQueue
  let (y2, yc2) := evs y1 [.key .enter]
  check "B5 Enter on a row without a declaration opens the reader on the card" (y2.cur.kind.isBlueprint && y2.docs.size == 2 && yc2.contains .docSwitched &&
    y2.message == "Definition 4 (x)" && y2.focus == .editor) s!"{y2.message} {y2.docs.size}"
  let (y3, _) := evs y1 [.key .down, .key .down, .key .enter]
  check "B5 … a located one jumps instead" (!y3.cur.kind.isBlueprint && y3.focus == .editor) ""
  -- 9. the panel plumbing
  let p0 : PanelState := {}
  check "B5 Panel.buttons / buttonAt: [Refresh]" ((Panel.buttons .workQueue).map (·.cmd) == #[.workQueueRefresh] && (Panel.buttons .sorries).map (·.cmd) == #[.sorryTracker] &&
    Panel.buttonAt .sorries false 1 == some .sorryTracker && Panel.buttonAt .sorries false 9 == some .sorryTracker && Panel.buttonAt .sorries false 10 == none &&
    Panel.buttonRows .workQueue == 1) ""
  check "B5 tabLabels: Work Queue (N) / Sorries (N) once used" ((({ p0 with wqUsed := true, wqRows := #[row "a", row "b"] }).tabLabels {} 0).any (fun (t : PanelTab × String × Nat × Nat) => t.2.1 == " Work Queue (2) ") &&
    (({ p0 with sorriesUsed := true }).tabLabels {} 0).any (fun (t : PanelTab × String × Nat × Nat) => t.2.1 == " Sorries (0) ") &&
    !((p0.tabLabels {} 0).any (fun (t : PanelTab × String × Nat × Nat) => t.1 == PanelTab.sorries || t.1 == PanelTab.workQueue))) ""
  check "B5 setList / setWorkQueue / listPos / select" ((p0.setList .sorries three).sorryRows.size == 3 && (p0.setList .sorries three).tab == .sorries &&
    (p0.setWorkQueue three #["a", "b", "c"]).wqLabels.size == 3 && (p0.setWorkQueue three #[]).tab == .workQueue &&
    ((p0.setList .sorries three).select 2 3 5).listPos == some (2, 0) && ((p0.setWorkQueue three #[]).select 1 3 5).wqSel == 1) ""
  let au := { p0 with tab := .audit, auditRows := #[row "x"] }
  check "B5 nextTab: Audit → Work Queue → Sorries → Scratchpad once used, skipped otherwise" (au.nextTab true == .build &&
    ({ au with wqUsed := true }).nextTab true == .workQueue && ({ au with sorriesUsed := true }).nextTab true == .sorries &&
    ({ au with tab := .workQueue, wqUsed := true, sorriesUsed := true }).nextTab true == .sorries &&
    ({ au with tab := .sorries, sorriesUsed := true }).nextTab false == .audit && ({ p0 with tab := .build, sorriesUsed := true }).nextTab false == .sorries) ""
  check "B5 session tab names round trip" (panelTabOf? (panelTabName .workQueue) == some .workQueue && panelTabOf? (panelTabName .sorries) == some .sorries) ""
  check "B5 panelListSize" (s2.panelListSize == 4 && w1.panelListSize == 1) ""
  check "B5 drawn: the empty hints" ((((render { w1 with panel := w1.panel.setWorkQueue #[] #[] } 140 40).rowText (lw.panel.y + 2)).splitOn "Nothing to do").length > 1 &&
    (((render { s1 with panel := s1.panel.setList .sorries #[] } 140 40).rowText (l1.panel.y + 2)).splitOn "No sorry in the project").length > 1) ""
  -- 10. commands, menu, scripts
  check "B5 commands: titles, all, noMru" (Command.blueprintWorkQueue.title == "Blueprint: Work Queue" && Command.sorryTracker.title == "Lean: Sorry Tracker" &&
    Command.workQueueRefresh.title == "Blueprint: Refresh Work Queue" && Command.all.contains .blueprintWorkQueue && Command.all.contains .sorryTracker &&
    Command.all.contains .workQueueRefresh && Command.workQueueRefresh.noMru && !Command.sorryTracker.noMru && !Command.blueprintWorkQueue.guiOnly &&
    Command.sorryTracker.key == "sorryTracker") ""
  let bp : Option (Array (String × Option Command)) := (Menu.menus.find? (·.1 == "Blueprint")).map fun (_, es) => es.map fun e => (e.title, e.cmd)
  let bpTail : Option (Array (String × Option Command)) := bp.map fun ts => ts.extract (ts.size - 3) ts.size
  let want : Array (String × Option Command) := #[("", none), ("Work Queue", some .blueprintWorkQueue), ("Sorry Tracker", some .sorryTracker)]  -- round 4 M3: Scratchpad in Lean
  check "B5 Blueprint menu's last group: Work Queue, Sorry Tracker" (bpTail == some want) s!"{repr bp}"
  check "B5 Script.parse: menu Blueprint Work Queue / Sorry Tracker" ((Script.parse "menu Blueprint Work Queue\nmenu Blueprint Sorry Tracker\n").toOption.any (·.size == 2)) ""
  -- the stub: the menu's Sorry Tracker opens the tab
  let r ← Stub.new 140 40
  let b := Stub.backend r
  r.menuRef.set #[(Menu.flat.findIdx? (·.cmd == some .sorryTracker)).getD 0]
  let some sh ← step b {} { st := g } | check "B5 step" false ""; return
  check "B5 stub: Blueprint ▸ Sorry Tracker shows the tab" (sh.st.panel.tab == .sorries && sh.st.focus == .panel && sh.st.build.visible) ""
  -- the scripts and their pinned cells
  let scx : ScriptCells := {}
  check "B5 script cells pinned: work queue" (wqRef == scx.wqRefresh && wrows 0 == scx.wqRow0) s!"refresh {wqRef} row0 {wrows 0}"
  check "B5 script cells pinned: sorry tracker" (soRef == scx.soRefresh && rows 2 == scx.soRow2 && sc == scx.soStatus) s!"refresh {soRef} row2 {rows 2} status {sc}"
  let scripts : List (String × List (Nat × Nat) × String) := [
    ("tests/gui/work_queue_mouse.txt", [scx.wqRefresh, scx.wqRow0], "menu Blueprint Work Queue"),
    ("tests/gui/sorry_tracker_mouse.txt", [scx.soRefresh, scx.soRow2, scx.soStatus], "menu Blueprint Sorry Tracker")]
  for (file, cs, m) in scripts do
    let script ← IO.FS.readFile file
    let steps := (Script.parse script).toOption.getD #[]
    check s!"B5 script {file}: mouse-only steps" (steps.size > 5 && (script.splitOn "\n").all fun ln =>
      let w := (ln.trimAscii.toString.splitOn " ").head!
      w.isEmpty || w.startsWith "#" || ["wait", "move", "mouse", "menu", "resize", "shot", "quit"].contains w) ""
    check s!"B5 script {file}: the menu item and the pinned cells" ((script.splitOn m).length > 1 &&
      cs.all fun (c, rw) => (script.splitOn s!"mouse press {c} {rw}").length > 1) s!"{cs}"

end B5Sorries
