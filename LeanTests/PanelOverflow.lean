/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.PixelChrome
import LeanTests.PixelHitPath
import Ideil.UI.Panel

/-!
# The panel's overflow menu

In a window too narrow for every tab of the panel, the tabs that do not fit go into an overflow menu
behind a `...` button after the last pill, as VS Code's panel does: the button is a named target, a
press on it lists the hidden tabs (the active one marked), and a row shows its tab. These checks
press the button through the frame's hit map and read the menu and the panel's tab.
-/

namespace LeanTests.PanelOverflow

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-- The panel shown on Problems in a window `w` points wide. -/
def panelState (w : Nat) : State :=
  let s := PixelChrome.guiDocs w 700 #["/w/a.lean"]
  PixelHitPath.run1 s .problems

/-- The overflow menu's rows, when one is open. -/
def menuTitles (s : State) : Array String :=
  match s.overlay with
  | some (.contextMenu m) => m.items.map (·.title)
  | _ => #[]

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  let wide := panelState 1600
  check "panel overflow: a wide window shows every tab, no overflow button"
    (!(PxTargets.targets wide).any (·.1 == "panel.tab.more")) ""
  let s := panelState 460
  let ts := PxTargets.targets s
  let tabs := (ts.filter (·.1.startsWith "panel.tab:")).map (·.1)
  check "panel overflow: a narrow window shows the overflow button after the pills that fit"
    (ts.any (·.1 == "panel.tab.more") && tabs.contains "panel.tab:Problems" && tabs.size < 4)
    s!"{tabs}"
  let some b := PxTargets.findIn? ts "panel.tab.more" | return
  let h := VM.Hit.Map.of s
  check "panel overflow: a press on the button is the overflow command"
    (h.actionAt? (b.x + 5) (b.y + 5) == some (.cmd .panelTabsMore)) ""
  let s1 := PixelHitPath.run1 s .panelTabsMore
  let rows := menuTitles s1
  check "panel overflow: the menu lists the hidden tabs and none that is shown"
    (!rows.isEmpty && rows.size + tabs.size == 4 && !rows.any (·.startsWith "Problems"))
    s!"{rows} {tabs}"
  let some (.contextMenu m) := s1.overlay | check "panel overflow: menu" false ""; return
  let some k := m.items.findIdx? (·.title.startsWith "Terminal")
    | check "panel overflow: Terminal is hidden at 460 points" false s!"{rows}"; return
  let (s2, _) := State.runMenuItem Command.run { s1 with overlay := none } m m.items[k]!.action
  let s2 := PixelHitPath.settle s2
  check "panel overflow: a row shows its tab, which then has a pill"
    (s2.panel.tab == .terminal &&
      (PxTargets.targets s2).any (·.1 == "panel.tab:Terminal")) s!"{repr s2.panel.tab}"
  let s3 := PixelHitPath.run1 s2 .panelTabsMore
  check "panel overflow: Problems now hidden is listed; the active tab is marked only if hidden"
    ((menuTitles s3).any (·.startsWith "Problems") && !(menuTitles s3).any (·.startsWith "✓"))
    s!"{menuTitles s3}"

end LeanTests.PanelOverflow
