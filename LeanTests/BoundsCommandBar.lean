/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import IdeilGui.Render
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.Support.Mouse
import Ideil.UI.Panel

/-!
# Boundaries, command bar and rounded decorations

Checks of boundaries, command bar, UI config and rounded decorations, run from
`LeanTests/Gui.lean`'s `main`: the pure layout / reducer parts and the stub backend's pointer
shapes and decorations (`docs/decisions/WP3-U9-boundaries-commandbar.md`).
-/

namespace BoundsCommandBar

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check evs)
open LeanTests.Support.Mouse (release)

private def press (c r : Nat) (clicks := 1) : Event :=
    .mouse { kind := .press, button := .left, col := c, row := r, clicks }
private def dragTo (c r : Nat) : Event :=
    .mouse { kind := .drag, button := .left, col := c, row := r }

private def doc (n text : String) : EditorDoc :=
    { doc := { path := s!"/w/{n}" }, buf := Buffer.ofString text }

private def base (gui : Bool := false) : State :=
  { docs := #[doc "a.lean" "def a := 1\ndef b := 2"], cols := 120, rows := 40, isGui := gui,
    prefs := { sidebar := true, infoview := true } }

private def saves (cs : Array Cmd) : Nat := (cs.filter fun c => c matches .io (.saveConfig _)).size

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  -- 1. the command bar shifts every rectangle one row down, nothing else changes
  let p : LayoutPrefs := { sidebar := true, infoview := true }
  let b : BuildPanel := { visible := true }
  let l0 := Layout.compute p 120 39 2 b 1
  let l1 := Layout.compute { p with commandBar := true } 120 40 2 b 1
  let sh := fun (r : Rect) => r.down
  check "U9 layout: the bar shifts every rect by one row"
    (l1.commandBar == ⟨0, 0, 120, 1⟩ && l1.sidebar == sh l0.sidebar && l1.tabBar == sh l0.tabBar &&
     l1.gutter == sh l0.gutter && l1.text == sh l0.text && l1.infoview == sh l0.infoview &&
     l1.panel == sh l0.panel && l1.find == sh l0.find && l1.message == sh l0.message &&
     l1.status == sh l0.status && l1.status.y == 39) s!"{repr l1}"
  check "U9 layout: unchanged with the bar off, dropped under its min columns"
    (Layout.compute p 120 40 2 b 1 == Layout.computeBase p 120 40 2 b 1 &&
     (Layout.compute { p with commandBar := true, commandBarMinCols := 100 } 90 40 2 b
       1).commandBar.isEmpty) ""
  -- 2. press -> drag -> release on each border (terminal, narrow hits)
  let s := base
  let (s1, _) := evs s [press 27 5, dragTo 33 5, release 33 5]
  check "U9 drag: sidebar border 28 -> 34" (s1.prefs.sidebarWidth == 34 && s1.drag.isNone)
      s!"{s1.prefs.sidebarWidth}"
  let (s2, _) := evs s [press 80 5, dragTo 90 5, release 90 5]
  check "U9 drag: infoview border 40 -> 30" (s2.prefs.infoWidth == 30 && s2.drag.isNone)
      s!"{s2.prefs.infoWidth}"
  let sp := { s with build := { visible := true }, prefs := { s.prefs with infoview := false } }
  let py := (layout sp).panel.y
  let (s3, _) := evs sp [press 110 py, dragTo 110 (40 - 2 - 5), release 110 (40 - 2 - 5)]
  check "U9 drag: panel header -> 5 rows" (s3.prefs.panelRows == some 5)
      s!"{s3.prefs.panelRows} {py}"
  -- 3. wide hits in the GUI only
  let (g4, _) := evs (base true) [press 26 5, dragTo 31 5]
  let (t4, _) := evs base [press 26 5]
  check "U9 wide hit: one cell left of the sidebar border drags in the GUI, not in the terminal"
    (g4.prefs.sidebarWidth == 32 && t4.drag != some .sidebarBorder &&
     (base true).hitAt 81 5 == some .infoBorder && base.hitAt 81 5 == some .infoview)
     s!"{g4.prefs.sidebarWidth}"
  -- 4. double click resets
  let (s5, _) := evs { s with prefs := { s.prefs with sidebarWidth := 34, infoWidth := 30 } }
    [press 33 5 2, release 33 5]
  let (s6, _) := evs s5 [press 90 5 2]
  let (s7, _) := evs { sp with prefs := { sp.prefs with panelRows := some 4 } }
    [press 110 ((layout { sp with prefs := { sp.prefs with panelRows := some 4 } }).panel.y) 2]
  check "U9 double click: sidebar 28, infoview 40, panel auto"
    (s5.prefs.sidebarWidth == 28 && s6.prefs.infoWidth == 40 && s7.prefs.panelRows.isNone)
    s!"{s5.prefs.sidebarWidth} {s6.prefs.infoWidth} {s7.prefs.panelRows}"
  -- 5. UIConfig round trip
  let c : UIConfig :=
      { sidebarWidth := 33, infoWidth := 31, panelRows := some 7, sidebar := some true, infoview :=
          some false }
  check "U9 config: round trip" (UIConfig.ofLines c.toLines == c &&
    UIConfig.ofText "# x\nsidebarWidth = 40\nbogus = 1\ninfoWidth = x\npanelRows = auto\n" ==
      { sidebarWidth := 40 }) s!"{c.toLines}"
  -- 6. the command bar's hit arms
  let bs := { base with prefs := { base.prefs with commandBar := true } }
  let (b1, _) := evs bs [press 1 0]
  let (b2, _) := evs bs [press 60 0]
  let (b3, _) := evs bs [press 114 0]
  let (b4, _) := evs bs [press 116 0]
  let (b5, _) := evs bs [press 118 0]
  check "U9 bar: back, quick open, sidebar / panel / infoview toggles"
    (b1.message == "No earlier location" && (b2.overlay matches some (.quickPick _)) &&
     !b3.prefs.sidebar && b4.build.visible && !b5.prefs.infoview && bs.prefs.sidebar)
    s!"{b1.message} {b3.prefs.sidebar} {b4.build.visible} {b5.prefs.infoview}"
  -- 7. the debounced save: one save, 2 s after the last change
  let cs := { s with configOn := true, configSaved := s.uiConfig, nowMs := 1000 }
  let (d1, c1) := evs cs [press 27 5, dragTo 30 5, .tick 1500, dragTo 32 5, release 32 5]
  let (d2, c2) := evs d1 [.tick 2000, .tick 3400]
  let (d3, c3) := evs d2 [.tick 3600, .tick 9000]
  check "U9 config: debounce emits one save" (saves c1 == 0 && saves c2 == 0 && saves c3 == 1 &&
    d3.configSaved.sidebarWidth == 33 && d3.configPending?.isNone)
    s!"{saves c1} {saves c2} {saves c3}"
  let (_, cq) := evs { cs with prefs := { cs.prefs with sidebarWidth := 40 } } [.key (.ctrl 'q')]
  check "U9 config: a quit saves at once" (saves cq == 1) ""
  -- GUI stub: pointer shapes, decorations
  let pr ← Stub.new 120 40
  let pb := Stub.backend pr
  let gs := { base true with build := { visible := true }, theme := Theme.gui }.ensureVisible
  let l := layout gs
  pr.pointerRef.set (some (l.panel.x + 30, l.panel.y))
  let some sh ← step pb {} { st := gs } | check "U9 pointer step" false ""; return
  check "U9 pointer: resize-ns over the panel header"
      ((← Stub.take pr).contains "cursor-shape resize-ns") ""
  pr.pointerRef.set (some (l.sidebar.w - 2, 5))
  let some sh ← step pb {} sh | check "U9 pointer step 2" false ""; return
  check "U9 pointer: resize-ew one cell left of the sidebar border"
      ((← Stub.take pr).contains "cursor-shape resize-ew") ""
  let some _ ← step pb {} { sh with st := { sh.st with drag := some .sidebarBorder }, prev := none }
    | check "U9 drag step" false ""; return
  let log ← Stub.take pr
  check "U9 deco: the dragged border is a thick accent line"
    (log.any fun t => t.startsWith s!"deco vline {l.sidebar.w - 1}" && t.endsWith " thick")
        s!"{log.filter (·.startsWith "deco")}"
  let tr ← Stub.new 120 40
  let ts0 := base true
  let ts := ({ ts0 with docs := #[doc "a.lean" "x", doc "b.lean" "y"], theme := Theme.gui, prefs :=
                          { ts0.prefs with commandBar := true } } : State).ensureVisible
  let some _ ← step (Stub.backend tr) {} { st := ts } | check "U9 tab step" false ""; return
  let log ← Stub.take tr
  check "U9 deco: rounded top box around the active tab, rounded bar box"
    ((log.any fun t => t.startsWith "deco box" && t.endsWith "r6 top") &&
     (log.any fun t => t.startsWith "deco box 30 0 60 1" && t.endsWith "r6 all"))
     s!"{log.filter (·.startsWith "deco")}"
  let (qs, _) := Command.quickOpen.run ts
  let (qs, _) := evs qs [.key (.char 'a')]
  let scr := render qs 120 40
  check "U9 bar: the quick pick's > query on row 0, cursor in the bar"
    ((scr.rowText 0).contains "> a" && scr.cursor.map (·.1) == some 0 &&
     scr.decos.any (· matches .box 30 0 60 _ _ 6 .all)) s!"{scr.rowText 0} {scr.cursor}"
  let tui := render { bs with cols := 120, rows := 40 } 120 40
  check "U9 bar: ◀ ▶ on the left, file — workspace in the centre"
    ((tui.rowText 0).startsWith " ◀ ▶" && (tui.rowText 0).contains "a.lean") s!"{tui.rowText 0}"

end BoundsCommandBar
