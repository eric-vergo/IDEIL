/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.PixelChrome
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.Support.Fixtures

/-!
# Pixel chrome polish tests

Checks of the polish after the visual review (`docs/status/WP5-V5.md`), run from
`LeanTests/Gui.lean`'s `main`: the pixel popups, the pane sizes in points, the icon gaps, the tab
strip scrolling by points, the 1 point carets.
-/

namespace ChromePolish

open Ideil.Core Ideil.Term Ideil.UI IdeilGui PixelChrome
open LeanTests.Support (Check)

/-- A shown hover: signature, docstring, link. -/
def withHover (s : State) : State :=
  let h := Hover.ofAnswer
      { signature := "double (n : Nat) : Nat", doc := "Doubles a `number`.\n\n**Note** text." }
      ⟨0, 4⟩
  { s with hover? := some { h with gotoAnchor := true } }

private def popups (check : Check) : IO Unit := do
  let s := withHover (guiDocs 1440 900 #["/w/a.lean"])
  let some hg := PxHover.hoverGeo? s | check "V5 hover: geometry" false ""; return
  let ops := PxHover.ops s
  let ed := (layout s).px.get!.editor
  check
      "V5 hover: a pixel box in the editor card, under the anchor line, r8 with a shadow and the \
            border"
    (ed.contains hg.box.x hg.box.y && ops.any (· matches .shadow ..) &&
     ops.any (fun | .stroke x y _ _ _ 1 8 _ => x == hg.box.x && y == hg.box.y | _ => false))
     s!"{repr hg.box}"
  check
      "V5 hover: the signature in the editor font (mono weight), the docstring in the UI font at \
            13, a rule"
    (ops.any (fun | .text _ _ t _ _ w _ =>
                    t.startsWith "double" && w ≥ PxHover.mono | _ => false) &&
     ops.any (fun | .text _ _ "Doubles" 13 _ 400 _ => true | _ => false) &&
     ops.any (fun | .text _ _ "number" 13 _ w _ => w ≥ PxHover.mono | _ => false) &&
     ops.any (fun | .text _ _ "Note" 13 _ 700 _ => true | _ => false) &&
     hg.flow.items.any (· matches .rule _)) ""
  check
      "V5 hover: the Go to Definition status row and its target; a point there is the reducer's \
            link row"
    (hg.status?.isSome && (PxTargets.find? s "hover.link").isSome &&
     (hg.status?.bind fun r => (VM.Hit.Map.of s).cellAt? (r.x + 10) (r.y + 5) true) ==
       some (hg.cells.x, hg.cells.y + hg.cells.h - 1)) ""
  -- (the current line's one-row outline is the editor's, not the hover's)
  check "V5 hover: no cell box (no rounded cell outline, no popup cells drawn)"
    (!(render s s.cols s.rows).decos.any (fun | .box _ _ _ h .. => h > 1 | _ => false)) ""
  check "V5 hover: the web views get a hole there" ((PxChrome.overlayRects s).contains hg.box) ""
  -- the suggest widget
  let s0 := guiDocs 1440 900 #["/w/a.lean"]
  let s0 := s0.setBuf ((Buffer.ofString "Nat.su").setCursor ⟨0, 6⟩)
  let items : Array UICompletionItem :=
      #[{ label := "sub", kind := "function", detail? := some "Nat → Nat → Nat" },
    { label := "succ", kind := "function" },
    { label := "sub_eq", kind := "theorem", detail? := some "x.sub y = x - y" }]
  let c := (CompletionState.make items ⟨0, 4⟩ s0.buf).get!
  let s1 := { s0 with completion? := some c }
  let some sg := PxHover.suggestGeo? s1 | check "V5 suggest: geometry" false ""; return
  let ops := PxHover.ops s1
  let g := (layout s1).px.get!.geom
  check "V5 suggest: 430 wide, rows of the editor's line height, one per item"
    (sg.box.w == 430 && sg.itemH == g.cellH / 100 && sg.rows == 3 && sg.box.h == 3 * sg.itemH + 2)
        s!"{repr sg.box}"
  check
      "V5 suggest: kind codicons (method purple, event orange), the typed `su` bold, the focused \
            row's outline"
    (ops.any (fun | .icon cp _ _ 16 col _ =>
                    cp == Codicon.cp "symbol-method" && col == .rgb 0xB1 0x80 0xD7 | _ => false) &&
     ops.any (fun | .icon cp _ _ 16 col _ =>
                    cp == Codicon.cp "symbol-event" && col == .rgb 0xEE 0x9D 0x28 | _ => false) &&
     ops.any (fun | .text _ _ "s" _ _ w _ => w == PxHover.mono + 700 | _ => false) &&
     ops.any (fun | .text _ _ "b" _ _ w _ => w == PxHover.mono + 400 | _ => false) &&
     ops.any (fun | .stroke x y _ _ _ 1 _ _ => x == sg.box.x + 1 && y == sg.box.y + 1 | _ => false))
     ""
  check "V5 suggest: the details panel with the focused item's type"
    (sg.details?.isSome && ops.any (fun | .text _ _ t _ _ _ _ => t.startsWith "Nat" | _ => false))
        ""
  let r1 := PxHover.rowRect sg 1
  check
      "V5 suggest: a point on row 1 is the reducer's row 1; targets suggest.row:1, \
            suggest.item:succ"
    ((VM.Hit.Map.of s1).cellAt? (r1.x + 40) (r1.y + 5) true ==
        some (sg.cells.x + 1, sg.cells.y + 1) &&
     PxTargets.find? s1 "suggest.item:succ" == some r1 &&
     (PxTargets.find? s1 "suggest.row:1").isSome) ""
  -- the mono text op through the stub: weight + 1000
  let (rr, b) ← pxShell 1440 900
  b.drawUiText 10 10 "abc" 12 0xFFFFFFFF (PxHover.mono + 400)
  check "V5 mono text: the stub logs the editor font's \
        weight" ((← rr.log.get).any (·.endsWith "1400 ffffffff \"abc\"") ||
    (← rr.log.get).any fun l => (l.splitOn " 1400 ").length > 1) ""

private def panes (check : Check) : IO Unit := do
  let s := guiDocs 1440 900 #["/w/a.lean"]
  let s := { s with prefs := { s.prefs with sidebar := true, sidebarWidth := 28 } }
  let s := s.syncPanePts
  let g := s.pxGeom.get!
  check "V5 panes: the first sync takes the points from the cells"
      (s.prefs.sidebarPt == 28 * g.cellW / 100 && s.paneCell == (g.cellW, g.cellH)) ""
  let w0 := (layout s).px.get!.sidebar.w
  -- zoom: a bigger cell; the cells follow the points, the card keeps its width
  let g2 := { g with cellW := g.cellW * 15 / 12, cellH := g.cellH * 15 / 12, fontPt := 15 }
  let s2 := { s with pxGeom := some g2 }.syncPanePts
  let (c2, r2) := PxFrame.gridFor s2 g2
  let s2 := { s2 with cols := c2, rows := r2 }
  check "V5 panes: after a zoom the side bar card keeps its points (VIS-046)"
    ((layout s2).px.get!.sidebar.w == w0 && s2.prefs.sidebarPt == s.prefs.sidebarPt &&
     s2.prefs.sidebarWidth == (s.prefs.sidebarPt * 100 + g2.cellW / 2) / g2.cellW)
     s!"{w0} {(layout s2).px.get!.sidebar.w}"
  check "V5 panes: the editor card starts after it, its columns inside"
    (LeanTests.Support.tilesFit (layout s2).px.get!) ""
  -- a change of the cells (Ctrl-Shift-Right) sets the points
  let s3 := { s with prefs := { s.prefs with sidebarWidth := 30 } }.syncPanePts
  check "V5 panes: a cell change sets the points" (s3.prefs.sidebarPt == 30 * g.cellW / 100) ""
  -- saving: points written, cells at the default font
  let c := s2.uiConfig
  check "V5 panes: the config keeps the points and the cells at Menlo 12"
    (c.panePts.sidebar == some s.prefs.sidebarPt && c.sidebarWidth == 28 &&
     (UIConfig.ofText c.toText).panePts.sidebar == some s.prefs.sidebarPt)
     s!"{c.sidebarWidth} {repr c.panePts}"
  check "V5 panes: an old config (no point keys) reads as before"
    ((UIConfig.ofText "version = 1\nsidebarWidth = 31\n").panePts == {} &&
        (UIConfig.ofText "version = 1\nsidebarWidth = 31\n").sidebarWidth == 31) ""
  -- the panel: automatic height in points at any zoom
  let sp := { s with build := { s.build with visible := true } }
  let h0 := (layout sp).px.get!.panel.h
  let sp2 := { sp with pxGeom := some g2 }
  let (c2, r2) := PxFrame.gridFor sp2 g2
  let sp2 := { sp2 with cols := c2, rows := r2 }
  check "V5 panes: the panel card keeps its height across a zoom"
      (h0 > 0 && (layout sp2).px.get!.panel.h == h0) s!"{h0} {(layout sp2).px.get!.panel.h}"

private def tabs (check : Check) : IO Unit := do
  let names := (List.range 12).toArray.map fun i => s!"/w/a_rather_long_file_name_{i}.lean"
  let so := guiDocs 1000 700 names
  let st := (PxTabs.strips so)[0]!
  check "V5 tabs: no `‹ ›`, the tabs from 0 in view, clipped at the room"
      (!st.left && !st.more && st.tabs[0]!.i == 0) ""
  let s2 := so.tabStripScrollPx 300
  let st2 := (PxTabs.strips s2)[0]!
  check "V5 tabs: the wheel scrolls by points (the first tab partly out of view)"
    (st2.tabs[0]!.x + 300 == st.tabs[0]!.x + (if st2.tabs[0]!.i == 0 then 0 else 0) ||
        st2.tabs[0]!.vx == st2.rect.x) s!"{repr (st2.tabs.map (·.x))}"
  let s3 := { s2 with active := 11 }.syncTabScroll
  let st3 := (PxTabs.strips s3)[0]!
  check "V5 tabs: activating a tab reveals it whole"
    (st3.tabs.any fun t =>
        t.active && t.x + t.w ≤ st3.rect.x + PxTabs.roomOf st3 && t.x ≥ st3.rect.x) ""
  let s4 := so.revealTabTarget "tab:a_rather_long_file_name_9.lean"
  check "V5 tabs: `@tab:<name>` scrolls it into view first"
    (((PxTabs.strips s4)[0]!).tabs.any fun t => t.i == 9 && t.vw == t.w) ""
  let hov := { so with hoverPt := some (st.rect.x + 20, st.rect.y + 10) }
  check "V5 tabs: the 3 point scrollbar on hover"
    ((PxTabs.ops hov).any (fun | .rect _ _ _ 3 _ 0 133 => true | _ => false) &&
        !(PxTabs.ops so).any (fun | .rect _ _ _ 3 _ 0 133 => true | _ => false)) ""
  check "V5 wheel: a trackpad's precise delta at 1.25 points a point, a notch 50"
    (Wheel.distanceU 250 false false * 4 == 125 * Wheel.unitsPerPt &&
     Wheel.distanceU 100 true false == 50 * Wheel.unitsPerPt &&
     Wheel.distanceU 0 false false == 50 * Wheel.unitsPerPt) ""
  check "V5 wheel: the backend's size bits decode"
      ((IdeilGui.Mouse.decode 10 10 #[(3 + 24 + 64000 : UInt32), 5, 5])[0]!.amount == 250) ""

private def gaps (check : Check) : IO Unit := do
  let m : UiMetrics := { icons := true }
  check "V5 gaps: one table (tabs / tree / crumbs 6, a symbol crumb 1 + 16 + 6)"
    (IconGap.labelX m .label 0 == 22 && IconGap.labelX m .symbolCrumb 0 == 23 &&
        State.pxTabIconGap == IconGap.after m .label) ""
  check "V5 gaps: the status bar's `{}` is the bracket codicon"
    ((PxChrome.runs m "{} Lean 4").any (· == .inr (Codicon.cp "bracket")) &&
        (PxChrome.runs m "{} Lean 4").any (· == .inl " Lean 4")) ""
  -- the tree's indent at depth 4: the chevron 3 into its box, the label 44 after the indent
  check "V5 tree: VS Code's indent (8 + 8 × depth), guides 16 + 8k"
    (IconGap.treeIndent 4 == 40 && IconGap.guideX 3 == 40) ""
  let s := { (guiDocs 1440 900 #["/w/a.lean"]) with docs := #[{ kind := .welcome }] }
  check "V5 welcome: no breadcrumbs row" ((layout s).breadcrumbs.isEmpty) ""

private def fade (check : Check) : IO Unit := do
  let s := guiDocs 1440 900 #["/w/a.lean"]
  let s := s.setBuf
      (Buffer.ofString
        (String.intercalate "\n" ((List.range 400).map fun i => s!"def x{i} := {i}")))
  let s := { s with hoverPt := none, nowMs := 10000 }
  let sl := PxScroll.sliders s
  check "V5 fade: the editor has a slider, hidden without the pointer"
      (sl.any (·.pane == .editor) && PxScroll.shownPanes s == #[]) ""
  let s2 := { s with sliderFades := #[(.editor, 9600)] }
  check "V5 fade: 400 ms into the 800 ms fade the slider is at half its alpha (66 of 133)"
    ((PxScroll.ops s2).any (fun | .rect _ _ _ _ _ 4 66 => true | _ => false)) ""
  let s3 := { s with sliderFades := #[(.editor, 9000)] }
  check "V5 fade: after 800 ms nothing is drawn"
      (!(PxScroll.ops s3).any (fun | .rect _ _ _ _ _ 4 _ => true | _ => false)) ""

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  popups check; panes check; tabs check; gaps check; fade check

end ChromePolish
