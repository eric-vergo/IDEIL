/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.PixelChrome
import LeanTests.PixelHitPath
import Ideil.UI.Panel
import LeanTests.Support.Said

/-!
# The status bar hidden by default

IDEiL hides the status bar unless the settings file says to show it (`statusBarVisible`, VS Code's
`workbench.statusBar.visible`); View > Status Bar and the palette's View: Toggle Status Bar
Visibility bring it back. These checks use the feature as a user meets it, through the reducer, the
layout and the frame: the toggle in both front ends, the rows and points the hidden bar frees, the
message as a toast or on the terminal's last row, each Lean tab's check state, the tab's hover with
the engine items, the setting's file key and its default for a file written before the key existed.
-/

namespace LeanTests.StatusBarHidden

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-- A GUI state on a `1280 × 800` point window with Lean documents `paths`, the status bar hidden
(`bar = false`) or shown. -/
def gui (paths : Array String) (bar : Bool) : State :=
  let s := PixelChrome.guiDocs 1280 800 paths
  let s := { s with prefs := { s.prefs with statusBar := bar } }
  let (cols, rows) := PxFrame.gridFor s s.pxGeom.get!
  { s with cols, rows }

/-- The terminal at 80 × 24 on one Lean document, the status bar hidden or shown. -/
def tui (bar : Bool) (engine : String := "supervised idle") : State :=
  let d : EditorDoc := { doc := { path := "/w/A.lean" }, buf := Buffer.ofString "def a := 1\n" }
  let s : State := { docs := #[d], cols := 80, rows := 24 }
  -- the engine's report as the bridge sends it and records it
  let s := s.reported
    { engineLabel := some engine, engineRun := some .ready, gen := some d.editGen }
  let s := { s with prefs := { s.prefs with statusBar := bar } }
  ((s.withBar none).withChrome none).ensureVisible

/-- The toggle and its two front ends. -/
def toggle (check : Check) : IO Unit := do
  check "status bar: the palette title is VS Code's and the View menu has Status Bar"
    (Command.toggleStatusBar.title == "View: Toggle Status Bar Visibility" &&
      (MenuTree.entries "View").any (fun e => e.title == "Status Bar" &&
        e.cmd == some .toggleStatusBar) && !Command.guiOnly .toggleStatusBar) ""
  -- GUI: hidden, then shown
  let s := gui #["/w/a.lean"] false
  let l := layout s
  let p := l.px.get!
  check "status bar (GUI): hidden, no status row, no band, the cards down to the window's margin"
    (l.status.isEmpty && p.statusItems.h == 0 && p.editor.y + p.editor.h == 800 - VsM.gap &&
      !(PxTargets.targets s).any (·.1.startsWith "status:") && (PxChrome.statusOps s).isEmpty)
    s!"{repr l.status} {repr p.editor}"
  let s2 := PixelHitPath.run1 s .toggleStatusBar
  let l2 := layout s2
  let p2 := l2.px.get!
  check "status bar (GUI): the toggle shows it: the 28 point area, its items, the cards above it"
    (s2.prefs.statusBar && !l2.status.isEmpty && p2.statusItems.h == VsM.statusItemH &&
      p2.editor.y + p2.editor.h == 800 - VsM.statusAreaH - VsM.gap &&
      (PxTargets.targets s2).any (·.1 == "status:gotoLine")) s!"{repr p2.editor}"
  check "status bar (GUI): hidden, the editor has more rows than shown"
    (l.text.h > l2.text.h) s!"{l.text.h} {l2.text.h}"
  let s3 := PixelHitPath.run1 s2 .toggleStatusBar
  check "status bar (GUI): a second toggle hides it again, and says how to show it"
    (!s3.prefs.statusBar && (layout s3).status.isEmpty &&
      (s3.message.splitOn "View > Status Bar").length > 1) s3.message
  -- the terminal: the row it frees
  let t := tui false
  let lt := layout t
  let t2 := PixelHitPath.run1 t .toggleStatusBar
  let lt2 := layout t2
  check "status bar (terminal): hidden, the message line is the last row and the editor gains it"
    (lt.status.isEmpty && lt.message.y == 23 && lt.text.h == 23 && lt2.status.y == 23 &&
      lt2.message.y == 22 && lt2.text.h == 22) s!"{repr lt.message} {repr lt.text}"
  let scr := render t 80 24
  check "status bar (terminal): hidden, the last row shows the file's check mark and the F1 hint"
    ((scr.rowText 23).trimAscii.toString == "–  F1 commands") (scr.rowText 23)
  let scr2 := render t2 80 24
  check "status bar (terminal): shown, the last row is the bar"
    ((scr2.rowText 23).startsWith "IDEiL  ") (scr2.rowText 23)

/-- What a tab says about its file's check. -/
def tabStates (check : Check) : IO Unit := do
  let base := LeanTests.Support.acknowledged (gui #["/w/a.lean", "/w/b.lean", "/w/c.md"] false)
  let err : Diag := { start := ⟨0, 0⟩, stop := ⟨0, 3⟩, severity := .error, message := "e" }
  let warn : Diag := { start := ⟨1, 0⟩, stop := ⟨1, 3⟩, severity := .warning, message := "w" }
  -- the engine's report as the bridge sends it with each label (`EngineUpdate.engineRun`)
  let runOf (l : String) : EngineRun :=
    if l.startsWith "engine: - (restricted" then .restricted
    else if l.startsWith "engine:" then .none
    else if (l.splitOn "✗").length > 1 then .stopped
    else if (l.splitOn "⟳").length > 1 then .busy else .ready
  let withLabel (l : String) (ds : Array Diag := #[]) : State :=
    -- a report as the bridge records it (`LeanTests.Support.report`)
    ((base.reported
      { engineLabel := some l, engineRun := some (runOf l), gen := some base.docs[0]!.editGen }
      ).setDiagnostics ds)
  let st (s : State) (i : Nat := 0) : Option TabCheck := s.tabCheck? i
  -- Lean's inline kernel alone is the weaker positive state, never `passed`
  let isElaborated : Option TabCheck → Bool
    | some (.elaborated _) => true
    | _ => false
  let isPassed : Option TabCheck → Bool
    | some (.passed _) => true
    | _ => false
  check "tab check: the active tab from the engine item and its diagnostics"
    (st (withLabel "engine: - (restricted)") == some .restricted &&
      st (withLabel "supervised ✗ stopped") == some .stopped &&
      st (withLabel "supervised ⟳ L4") == some (.checking none) &&
      st (withLabel "supervised idle" #[err, warn]) == some (.errors 1 1) &&
      st (withLabel "supervised idle" #[warn]) == some (.warnings 1) &&
      isElaborated (st (withLabel "supervised idle")) &&
      st (withLabel "engine: off") == none) ""
  let accepted := (withLabel "supervised idle").reported
    { checkRun := some .accepted, gen := some base.docs[0]!.editGen }
  check "tab check: a saved text the re-check accepted is passed, not merely elaborated"
    (isPassed (st accepted) && !isElaborated (st accepted)) s!"{repr (st accepted)}"
  let b := base.docs[1]!
  let other := { base with docs := base.docs.set! 1 { b with diagnostics := #[err, err] } }
  check "tab check: another tab from what it kept; a Markdown file has none"
    (st other 1 == some (.errors 2 0) && st base 2 == none && st base 1 == none) ""
  let ro := { base with docs := base.docs.set! 1 { b with readOnly := true } }
  check "tab check: a read-only file shows its lock" (st ro 1 == some (.readOnly false)) ""
  check "tab check: shown only while the status bar is hidden"
    (isElaborated ((withLabel "supervised idle").tabCheckShown? 0) &&
      ({ withLabel "supervised idle" with prefs := { base.prefs with statusBar := true } } :
        State).tabCheckShown? 0 == none) ""
  -- the pixel tab: the count after the label in the error colour, the label too; the width kept
  let s := withLabel "supervised idle" #[err, err, warn]
  let ops := PxTabs.ops s
  let red := (s.theme.diag .error).fg
  check "tab check (GUI): the error count after the label, label and count in the error colour"
    (ops.any (fun o => match o with | .text _ _ t _ c _ => t == "2" && c == red | _ => false) &&
      ops.any (fun o => match o with | .text _ _ t _ c _ => t == "a.lean" && c == red | _ => false))
    ""
  let w (s : State) := (List.range s.docs.size).map s.pxTabW
  check "tab check (GUI): a Lean tab keeps its width as its check goes on"
    (w (withLabel "supervised ⟳ L4") == w s && w s == w (withLabel "supervised idle")) ""
  -- the hover of the active tab: the state and the engine and check items
  let tip := PxTargets.tabCheckTip { s with checkLabel := "check: running" } 0
  check "tab check (GUI): the hover says the state and what the hidden bar said"
    (tip.any fun t => (t.splitOn "2 errors, 1 warning").length > 1 &&
      (t.splitOn "supervised idle").length > 1 && (t.splitOn "check: running").length > 1)
    s!"{tip}"
  check "tab check (GUI): the hover is the tab's named target"
    ((PxTargets.targets s).any (·.1 == "tab.check:0")) ""
  -- a long hover stays inside the window at every width: its lines wrap
  let long := "check: partly judged: con-leche accepted 1 declaration of this saved version; \
    1 item was not judged (an `example` (line 3)): not in the export, so only Lean's own kernel \
    can have checked it (580 ms)"
  for ww in [1440, 1100, 800, 600, 420] do
    let g := PixelChrome.guiDocs ww 800 #["/w/a.lean"]
    let g := { g with prefs := { g.prefs with statusBar := false } }
    let (cols, rows) := PxFrame.gridFor g g.pxGeom.get!
    let g := (({ g with cols, rows } : State).reported
      { engineLabel := some "supervised idle", engineRun := some .ready,
        gen := some g.docs[0]!.editGen }).setDiagnostics #[]
    let g := { g with checkLabel := long }
    let some r := PxTargets.find? g "tab.check:0"
      | check s!"tab check (GUI): the hover's target at {ww}" false ""
    let ops := PxTargets.tooltipOps
      { g with hoverPt := some r.centre, hoverSince := 0, nowMs := 2000 }
    let m := g.uiMetrics
    let right : ChromeOp → Nat
      | .rect x _ w .. | .stroke x _ w .. | .shadow x _ w .. => x + w
      | .text x _ t sz .. => x + m.widthPt sz 400 t
      | _ => 0
    let texts := ops.filterMap fun | .text _ _ t .. => some t | _ => none
    check s!"tab check (GUI): a long hover stays inside the window, wrapped: {ww} points wide"
      (!ops.isEmpty && ops.all (right · ≤ ww - 4) &&
        (" ".intercalate texts.toList).length ≥ long.length) s!"{ops.map right}"
  -- the terminal's tab bar: the mark after the name
  let t0 := tui false
  let bDoc : EditorDoc := { doc := { path := "/w/B.lean" }, diagnostics := #[err] }
  let t := { t0 with docs := t0.docs.push bDoc }
  let t := t.setDiagnostics #[err, err]
  let scr := render t 80 24
  check "tab check (terminal): the tab bar shows ⊗2 after the active file's name"
    (((scr.rowText 0).splitOn "A.lean ⊗2").length > 1) (scr.rowText 0)

/-- The message while the bar is hidden: the GUI's toast stands at the window's bottom. -/
def toast (check : Check) : IO Unit := do
  let s := (gui #["/w/a.lean"] false).withMessage "Saved a.lean"
  match PxDialog.toast? s with
  | some (b, _) =>
    check "status bar hidden: the message is a toast 7 points over the window's bottom"
      (b.y + b.h == 800 - 7) s!"{repr b}"
  | none => check "status bar hidden: the message is a toast" false ""

/-- The setting in the UI config file. -/
def setting (check : Check) : IO Unit := do
  check "setting: statusBarVisible is read and written"
    ((UIConfig.ofText "statusBarVisible = on").statusBarVisible == some true &&
      ({ statusBarVisible := some false } : UIConfig).toLines.contains "statusBarVisible = off") ""
  check "setting: a file without the key (an earlier version's) hides the bar; the key wins"
    (!State.statusBarAtLaunch (UIConfig.ofText "version = 1\nsidebar = on").statusBarVisible none &&
      State.statusBarAtLaunch (some true) none &&
      !State.statusBarAtLaunch (some false) (some "on")) ""
  check "setting: the test build's hook keeps it on when the file does not say"
    (State.statusBarAtLaunch none (some "on") && !State.statusBarAtLaunch none (some "off")) ""
  let s : State := { configOn := true }
  let s := s.withStatusBar none
  check "setting: not written until toggled, then written as the new value"
    (!s.prefs.statusBar && s.uiConfig.statusBarVisible == none &&
      (s.toggleStatusBar).uiConfig.statusBarVisible == some true &&
      s.toggleStatusBar.toggleStatusBar.uiConfig.statusBarVisible == none) ""

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  toggle check
  tabStates check
  toast check
  setting check

end LeanTests.StatusBarHidden
