/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import IdeilGui.Menu
import Ideil.UI.EngineBridge
import Ideil.Project.Build
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.Support.Fixtures
import Ideil.UI.Panel

/-!
# QA fixes: second pass of the fourth round

Regression checks for the fixes of the second QA pass of the fourth round (the rows of
`docs/qa/BUGS.md`), run from `LeanTests/Gui.lean`'s `main`: the manifest's realpath respelled
under the workspace root and the shell's "same file never open twice" across spellings, a
blueprint run's dependency warnings and progress lines kept out of Problems, the panel header hint
cut before the right-hand buttons, an untitled tab's breadcrumbs.

## References

* `docs/decisions/WP4-F2-fixes.md`
-/

namespace SameFileRegressions

open Ideil.Core Ideil.Term Ideil.UI IdeilGui Ideil.Project
open LeanTests.Support (guiDocs Check evs)

private def key (k : Key) (m : Mods := {}) : Event := .key k m
private def tdoc (p : String) (text : String := "a\nb\nc") : EditorDoc :=
  { doc := { path := p }, buf := Buffer.ofString text }

/-- The GUI state (140×40, sidebar, command bar and chrome on). -/
def gui (docs : Array EditorDoc) (root : System.FilePath := "") (cols := 140) (rows := 40)
  (cwd : System.FilePath := "/") : State :=
  guiDocs docs cols rows (if root.toString.isEmpty then { cwd } else FileTree.ofRoot root cwd)

/-- The terminal state (chrome on, no sidebar). -/
def tui (docs : Array EditorDoc) (root : System.FilePath := "") (cols := 120) (rows := 40) :
  State :=
  let s : State := { docs, cols, rows }
  let s :=
    { s with tree := if root.toString.isEmpty then { cwd := "/" } else FileTree.ofRoot root "/" }
  (s.withChrome (some "on")).ensureVisible

private def has (s needle : String) : Bool := (s.splitOn needle).length > 1

/-- The regression checks of the second QA pass of the fourth round. -/
def run (check : Check) : IO Unit := do
  let tmpRoot : System.FilePath := s!"/tmp/ideil-f2r4-{← IO.monoNanosNow}"
  try
    IO.FS.createDirAll tmpRoot
    let real ← IO.FS.realPath tmpRoot
    IO.FS.writeFile (tmpRoot / "A.lean") "namespace Test\n-- x\ntheorem thm_a : True := trivial\n"
    -- the shell's openFile: a tab holds the file under one spelling, a jump names the other
    let s0 := gui #[tdoc (tmpRoot / "A.lean").toString] tmpRoot
    let r ← Stub.new 140 40
    r.events.set #[.app (.declFound "Test.thm_a" (some (real / "A.lean", 2)))]
    match ← step (Stub.backend r) {} { st := s0 } with
    | none => check "F2 QA7-201 step" false ""
    | some sh =>
      check
        "F2 QA7-201 openFile: the real-path spelling focuses the open tab (no second tab), cursor \
        at the line"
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
      check "F2 QA7-201 openFile: another file still opens a tab" (sh.st.allDocs.size == 2)
        s!"{sh.st.allDocs.map (·.doc.path)}"

    -- a blueprint run's output: dependency warnings and progress lines are not problems
    let vbpLines : Array String := #[
      "$ lake exe vbp build --verbose",
      "warning: src/VersoBlueprint/Data.lean:443:0: `instFromJsonExcept_versoBlueprint.fromJson`: \
        universes `u_1`, `u_2` only occur together.",
      "✔ [600/929] Replayed VersoBlueprint.Data",
      "warning: src/VersoBlueprint/Data.lean:443:0: `instFromJsonExcept_versoBlueprint`: universes \
        `u_1`, `u_2` only occur together.",
      "Blueprint: starting multi-page HTML traversal",
      "error: blueprint/Chapter.lean:3:1: unknown label 'thm:missing'",
      "Blueprint: finished multi-page HTML traversal in 46ms"]
    check "F2 QA7-203 parseOutputFor: the located lines, never a progress line"
      ((Ideil.Project.parseOutputFor .blueprint vbpLines).map (·.file) ==
        #["src/VersoBlueprint/Data.lean", "src/VersoBlueprint/Data.lean", "blueprint/Chapter.lean"]
        &&
       Ideil.Project.parseOutputFor .lake vbpLines == Ideil.Project.parseOutput vbpLines &&
       (Ideil.Project.parseOutputFor .blueprintServe
         (vbpLines.push "Blueprint: skipping blueprint/Chapter.lean:3:1: error: stale")).size == 3)
         ""
    IO.FS.createDirAll (tmpRoot / "blueprint")
    IO.FS.writeFile (tmpRoot / "blueprint" / "Chapter.lean") "def chapter := 1\n"
    let runB ← Ideil.Project.Run.message tmpRoot vbpLines .blueprint 1
    let dB ← EngineBridge.buildData s0 runB (← runB.snapshot)
    check
      "F2 QA7-203 buildData (vbp build): only this project's file is an entry; the summary counts \
      it"
      (dB.entries.map (·.file) == #[(tmpRoot / "blueprint" / "Chapter.lean").toString] &&
        dB.summary == "vbp build: exit 1 in 0.0 s, 1 error")
      s!"{dB.entries.map (·.file)} {dB.summary}"
    let runS ← Ideil.Project.Run.message tmpRoot vbpLines .blueprintServe 1
    let dS ← EngineBridge.buildData s0 runS (← runS.snapshot)
    check "F2 QA7-203 buildData (vbp serve): the same" (dS.entries.size == 1)
      s!"{dS.entries.map (·.file)}"
    let runL ← Ideil.Project.Run.message tmpRoot vbpLines .lake 1
    let dL ← EngineBridge.buildData s0 runL (← runL.snapshot)
    check "F2 QA7-203 buildData (lake build): unchanged, every located line" (dL.entries.size == 3)
      s!"{dL.entries.map (·.file)}"
    check "F2 QA7-203 Problems: a blueprint run's entries, none about the dependency"
      (((({ s0 with build := { data := dB, visible := true } } : State).problems).map (·.label)) ==
        #["blueprint/Chapter.lean"]) ""

    -- the header hint stops before the right-hand buttons
    check "F2 QA7-205 fitHint: whole, cut to `…`, dropped under the minimum"
      (Panel.fitHint "(F7 rebuild, Esc hides)" 40 == "(F7 rebuild, Esc hides)" &&
       Panel.fitHint "(F7 rebuild, Esc hides)" 12 == "(F7 rebuild…" && Panel.fitHint
         "(F7 rebuild, Esc hides)" 7 == "") ""
    let hintRow (s : State) : String :=
      let l := layout s
      ((render s s.cols s.rows).rowText l.panel.y).drop l.panel.x |>.toString
    -- the terminal at 80 × 24 with the Scratchpad tab (QA: `(Ente ⤢ ×`)
    let t80 :=
      { tui #[tdoc "/w/A.lean"] "/w" 80 24 with build := { visible := true },
                                                panel := { tab := .scratch } }
    let h80 := hintRow t80
    check "F2 QA7-205 80 cols, Scratchpad: the hint ends in `…` before ` ⤢ ×`, never `(Ente ⤢`"
      (h80.endsWith " ⤢ ×" && has h80 "… ⤢ ×" && !has h80 "(Ente ⤢" && has h80 "[Scratchpad]") h80
    let t120 :=
      { tui #[tdoc "/w/A.lean"] "/w" 120 24 with build := { visible := true },
                                                 panel := { tab := .scratch } }
    let h120 := hintRow t120
    check "F2 QA7-205 120 cols, Scratchpad: the hint is whole or cut, never clipped"
      (h120.endsWith " ⤢ ×" &&
        (has h120 "(Enter runs, Up/Down history, Ctrl-L clears, Esc leaves)" || has h120 "… ⤢ ×"))
        h120
    -- the GUI at 140 × 40 after a vbp build (QA: `(F7 rebuild, Esc hi [⟳] ⤢ ×`)
    let bd : BuildData := { summary := "vbp build: exit 0 in 22.3 s, 0 errors", kind := .blueprint,
                            lines := #["$ lake exe vbp build --verbose"] }
    let g140 :=
      { gui #[tdoc "/w/A.lean"] "/w" with build := { data := bd, visible := true },
                                          panel := { tab := .build } }
    let hg := hintRow g140
    check
      "F2 QA7-205 GUI 140 cols, Build tab: `[⟳] ⤢ ×` on the right, the hint whole or cut to `…` \
      before it"
      (hg.endsWith " [⟳] ⤢ ×" && (has hg "(F7 rebuild, Esc hides) [⟳]" || has hg "… [⟳]") &&
        !has hg "hi [⟳]") hg
    let g100 :=
      { gui #[tdoc "/w/A.lean"] "/w" 100 40 with build := { data := bd, visible := true },
                                                 panel := { tab := .build } }
    let hg100 := hintRow g100
    check "F2 QA7-205 GUI 100 cols: cut or dropped, the buttons intact"
      (hg100.endsWith " [⟳] ⤢ ×" && !has hg100 "hi [⟳]" && !has hg100 "hid [⟳]") hg100
    -- no reserve (chrome off): the hint uses the whole row as before
    let plain :=
      ({ tui #[tdoc "/w/A.lean"] "/w" 80 24 with build := { visible := true },
                                                 panel := { tab := .scratch } } : State).withChrome
      (some "off")
    let hp := hintRow plain
    check "F2 QA7-205 chrome off: nothing reserved" (!hp.endsWith " ⤢ ×") hp

    -- an untitled tab's breadcrumbs are its name (the cwd is another directory)
    let sw := gui #[tdoc "/w/A.lean"] "/w" (cwd := "/Users/eric/Github/proj")
    let (sp, _) := sw.splitEditor
    let crumbs := Chrome.breadcrumbParts sp
    check "F2 QA7-207 split: the blank tab's crumb is `untitled-1.lean` alone"
      (sp.cur.untitled && crumbs.map (·.1) == #["untitled-1.lean"] && crumbs[0]!.2 == .file)
        s!"{crumbs.map (·.1)}"
    let (sn, _) := RunDisk.newFile sw
    check "F2 QA7-207 New File: the same" ((Chrome.breadcrumbParts sn).map (·.1) ==
      #["untitled-1.lean"]) s!"{(Chrome.breadcrumbParts sn).map (·.1)}"
    check "F2 QA7-207 a named file keeps its directories" ((Chrome.breadcrumbParts sw).map (·.1) ==
      #["A.lean"]) ""
    let sOther := gui #[tdoc "/Users/eric/Github/proj/x/A.lean"] "/w"
      (cwd := "/Users/eric/Github/proj")
    check "F2 QA7-207 a file outside the root still shows its path"
      ((Chrome.breadcrumbParts sOther).map (·.1) ==
      #["Users", "eric", "Github", "proj", "x", "A.lean"]) ""

    -- the copy is removed
  finally
    try IO.FS.removeDirAll tmpRoot catch _ => pure ()

end SameFileRegressions
