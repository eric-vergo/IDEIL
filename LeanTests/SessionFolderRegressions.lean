/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import Ideil.UI.EngineBridge
import Ideil.Project.Session
import LeanTests.SplitEditor
import LeanTests.Support.Check
import LeanTests.Support.TempDir
import LeanTests.Support.Events
import LeanTests.Support.Mouse
import Ideil.UI.Panel

/-!
# QA fixes: real-input verification of the fourth round

Regression checks for the fixes after the real-input verification of the fourth round (the rows
of `docs/qa/BUGS.md`), run from `LeanTests/Gui.lean`'s `main`: one session per folder whatever its
spelling, the embedded engine's scratch guard (the engine side is `embeddedScratchGuardTests` in
`LeanTests/Engine.lean`), a middle press on the unfocused group's tab, the chrome status bar's
file label slot. The macOS menu fix is covered by `scripts/mac-menu-check.sh`.

## References

* `docs/decisions/WP4-FV-fixes.md`
-/

namespace SessionFolderRegressions

open Ideil.Core Ideil.Term Ideil.UI IdeilGui Ideil.Project
open LeanTests.Support (Check evs withTempDir)
open LeanTests.Support.Mouse (click mouse)

/-- a rok4-like GUI state (chrome on): `RokickiConstant/Defs.lean`, three tabs, `⑂ main`.
-/
def rok (cols : Nat) (eng : String) : State :=
  let d : EditorDoc := { doc := { path := "/tmp/rok4/RokickiConstant/Defs.lean", existed := true,
                                  displayName := "RokickiConstant/Defs.lean" },
                         buf := Buffer.ofString "def a := 1\n" }
  let s : State := { docs := #[d, d, d], cols, rows := 40, isGui := true }
  let s := { s with engineLabel := eng, kernelLabel := "kernel: -", checkLabel := "check: -",
                    git := { s.git with branch := "main" } }
  (s.withBar none).withChrome (some "on")

/-- The status item under each column (`.` for none). -/
def hitRow (s : State) : String := String.ofList ((List.range s.cols).map fun c =>
  match RunChrome.statusHit s c with
  | some .engine => 'E' | some .file => 'F' | some .gotoLine => 'L' | some .kernel => 'K'
  | some .check => 'C' | some .problems => 'P' | some .gitRefresh => 'G' | some .help => 'H'
  | some .lang => 'l' | some _ => '?' | none => '.')

/-- The regression checks of the real-input verification of the fourth round. -/
def run (check : Check) : IO Unit := do
  -- one session per folder, whatever its spelling
  withTempDir fun tmp => do
    let proj := tmp / "proj"
    IO.FS.createDirAll proj
    IO.FS.writeFile (proj / "A.lean") "def a := 1\n"
    let link := tmp / "link"
    discard <| IO.Process.output { cmd := "ln", args := #["-s", proj.toString, link.toString] }
    let real ← Session.canonical proj.toString
    check "QA7-501 canonical: /tmp and /private/tmp are one key"
      ((← Session.canonical "/tmp") == (← Session.canonical "/private/tmp") &&
       Session.fileName (← Session.canonical "/tmp") == Session.fileName
         (← Session.canonical "/private/tmp"))
      s!"{← Session.canonical "/tmp"} {← Session.canonical "/private/tmp"}"
    check
      "QA7-501 canonical: a symlinked folder and its target are one key; a missing folder as given"
      ((← Session.canonical link.toString) == real && (← Session.canonical "/nonexistent/fv") ==
        "/nonexistent/fv")
      s!"{← Session.canonical link.toString} {real}"
    let sdir := tmp / "sessions"
    Session.testDir.set (some sdir)
    try
      let sess : Session :=
        { root := link.toString, tabs := #[{ path := (link / "A.lean").toString }] }
      let (ok, f) ← Session.save sess
      let back ← Session.load proj
      let back2 ← Session.load link
      check "QA7-501 save under one spelling, load under the other: the same file, the tabs back"
        (ok && f == (sdir / Session.fileName real).toString && back.map (·.tabs.size) == some 1 &&
         back2.map (·.tabs.size) == some 1 && (← Session.fileFor proj) == (← Session.fileFor link))
        s!"{ok} {f} {repr back}"
      check "QA7-501 another folder's file is still not ours"
        ((← Session.loadFrom (sdir / Session.fileName real) "/elsewhere").isNone) ""
    finally
    Session.testDir.set none
  -- the guard in front of the embedded engine's scratch evaluation
  let called ← IO.mkRef 0
  let fake : String → IO (Array Ideil.Engine.Diagnostic) := fun _ =>
    do called.modify (· + 1); pure #[]
  let ds ← Ideil.Engine.guardEmbeddedScratch fake "#eval (List.range 100000000000).length"
  let ds2 ← Ideil.Engine.guardEmbeddedScratch fake "#check Nat.add_comm"
  check "QA7-502 guardEmbeddedScratch: #eval refused without running, #check goes through"
    (ds.size == 1 && ds[0]!.message == Ideil.Engine.embeddedEvalRefusedMsg && ds2.isEmpty &&
      (← called.get) == 1)
    s!"{repr ds} {← called.get}"
  -- a middle press on a tab of the unfocused group closes it (C4's refocus + re-dispatch)
  let g0 := SplitEditor.guiState (SplitEditor.three 140 36) 140 36
  let g1 := SplitEditor.cmd g0 .splitEditor  -- G2 focused (blank), G1 = a b c
  let g1f := (g1.focusGroup 0).1
  let l1f := layout g1f
  let bCells := (List.range 140).filter fun c => g1f.tabAt l1f.tabBar.x c == some (1, false)
  let bCol := bCells[bCells.length / 2]?
  match bCol with
  | none => check "QA7-503 b.lean's tab cell in G1" false s!"{repr l1f.tabBar}"
  | some bc =>
    let l1 := layout g1
    check "QA7-503 the cell is on the unfocused group's strip"
      (l1.hit bc l1.tabBar.y g1.isGui == some .tabBar2)
      s!"{repr (l1.hit bc l1.tabBar.y g1.isGui)}"
    let (g2, _) := evs g1 (click bc l1.tabBar.y .middle)
    check "QA7-503 middle press on G1's b.lean while G2 is focused: closed, a and c stay"
      (g2.isSplit && g2.activeGroup == 0 && g2.docs.map (·.tabName) == #["a.lean", "c.lean"])
      s!"{g2.activeGroup} {g2.docs.map (·.tabName)} \
        {(g2.other?.map fun o => o.docs.map (·.tabName))}"
    -- the focused group's middle press still closes there
    let (g3, _) := evs g1f (click bc l1f.tabBar.y .middle)
    check "QA7-503 the focused group's middle press is unchanged"
      (g3.activeGroup == 0 && g3.docs.map (·.tabName) == #["a.lean", "c.lean"])
        s!"{g3.docs.map (·.tabName)}"
  -- V's case: G1 holds one tab (Defs), G2 one (Chi4, dragged there), G2 focused
  let h0 := SplitEditor.guiState
    { docs := #[SplitEditor.tab "a", SplitEditor.tab "b"], cols := 140, rows := 36 } 140 36
  let h1 := SplitEditor.cmd h0 .splitEditor
  let h1 := (h1.focusGroup 0).1
  let (h1, _) := h1.moveTabToOther 1
  let hf := (h1.focusGroup 0).1
  let aCells := (List.range 140).filter fun c => hf.tabAt (layout hf).tabBar.x c == some (0, false)
  -- the label's middle cell (the strip's first cell is also the sidebar border's)
  let aCol := aCells[aCells.length / 2]?
  match aCol with
  | none => check "QA7-503 a.lean's tab cell in G1 (one tab)" false ""
  | some ac =>
    let (h2, _) := evs h1 (click ac (layout h1).tabBar.y .middle)
    check
      "QA7-503 one tab per group: middle press on the unfocused G1's only tab closes it (the split \
      joins)"
      (h1.isSplit && h1.activeGroup == 1 && !h2.isSplit && h2.docs.map (·.tabName) == #["b.lean"])
      s!"{h1.isSplit} {h1.activeGroup} {h1.docs.map (·.tabName)} \
        → {h2.isSplit} {h2.docs.map (·.tabName)} {h2.message}"
  -- the file label keeps its slot as the engine text changes length
  let engs := ["external idle", "external ◦ L1 [v4.34.1]", "external ◦ L1 [v4.34.1] (updating…)"]
  for cols in [120, 140, 160] do
    let rows := engs.map fun e => hitRow (rok cols e)
    let texts := engs.map fun e => statusText (rok cols e)
    -- up to the engine item's start plus the shortest engine label (`external idle`, its cells)
    let engAt := ((rows.headD "").toList.findIdx? (· == 'E')).getD 0
    let upto := engAt + "| external idle |".length
    let pre := rows.map fun r => String.ofList (r.toList.take upto)
    check
      s!"QA7-505 {cols} cols: the hit table up to the engine item is the same for the three engine \
      texts"
      (pre.all (· == pre.headD "") && engAt > 0) s!"{texts}\n{rows}"
    let labels := texts.map fun t => (t.splitOn "Defs.lean").headD ""
    check s!"QA7-505 {cols} cols: one file label spelling for the three engine texts"
      (labels.all (· == labels.headD "")) s!"{texts}"
    check s!"QA7-505 {cols} cols: a click on `external idle` lands on the engine item in each frame"
      (rows.all fun r => (List.range "| external idle |".length).all fun j =>
        r.toList[engAt + j]? == some 'E') s!"{rows}"
  check "QA7-505 120 cols: the short spelling, 160 cols: the whole path"
    ((statusText (rok 120 "external idle")).contains "…/Defs.lean" &&
     (statusText (rok 160 "external ◦ L1 [v4.34.1] (updating…)")).contains
       "RokickiConstant/Defs.lean")
    s!"{statusText (rok 120 "external idle")}"

end SessionFolderRegressions
