/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.PixelChromeBase
import Ideil.UI.PxTargets
import IdeilGui.Script
import LeanTests.Support.Check
import LeanTests.Support.Events
import Ideil.UI.Panel
import Ideil.Project.SiteGenerator  -- the build message's replay clause, for the toast

/-!
# Pixel chrome tests

Checks of the chrome on the pixel layer (`docs/design/chrome.md`), run
from `LeanTests/Gui.lean`'s `main`: the composed frame (tiles, cards, the cursor and images at their
points), the named targets and the scripted `@name` steps through the stub shell, and one block per
chrome element.
-/

namespace PixelChrome

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-- `PixelChromeBase.guiPx` with documents `paths` (the first active). -/
def guiDocs (w h : Nat) (paths : Array String) (dpi : Nat := 200)
    (m : UiMetrics := { icons := true }) : State :=
  let s := PixelChromeBase.guiPx w h dpi m
  let docs : Array EditorDoc := paths.map fun p =>
      { doc := { path := (System.FilePath.mk p) }, buf :=
          Buffer.ofString "def a := 1\ndef b := 2\n" }
  let s := { s with docs := if docs.isEmpty then s.docs else docs, active := 0 }
  let (cols, rows) := PxFrame.gridFor s s.pxGeom.get!
  { s with cols, rows }

/-- The stub shell with pixel chrome on a `w × h` point window at 200 %. -/
def pxShell (w h : Nat) : IO (Stub.Rec × Backend) := do
  let r ← Stub.new 100 30
  r.pixRef.set (w * 2, h * 2)
  r.dpiRef.set 200
  r.fontRef.set 12
  return (r, { Stub.backend r with pixelChrome := true, iconsAvailable := pure true })

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  -- 1. the composed frame: tiles, the cards under them, the cursor at its tile's point
  let s := guiDocs 1440 900 #["/w/a.lean", "/w/b.lean"]
  let l := layout s
  let p := l.px.get!
  let scr := PxFrame.screen s (render s s.cols s.rows)
  check
      "frame: tiles = the layout's but those drawn by ops (6 numbers each), a tiles marker \
            after the cards, no cell decorations"
    -- the editor tiles that show a row in part are drawn by ops (`PxFrame.scrolledOps`)
    -- (all of them by ops: one empty tile, so the frame still has a pixel layout)
    (scr.tiles.size == 6 * max 1 ((PxFrame.tiles s).filter (!PxFrame.scrolled ·)).size &&
     scr.tiles.size > 0 &&
     scr.decos.isEmpty &&
     (scr.chrome.findIdx? (· == .tiles)).any (· ≥ 2) && scr.chrome[0]? ==
     some (.rect 0 0 1440 900 (s.theme.get .titleBar).bg)) ""
  check "frame: the cursor at its cell's point in the text tile"
    (scr.cursorPt == some (p.colX l.text.x, p.textTop)) s!"{scr.cursorPt}"
  -- 2. named targets: the status items by what they do, inside the item band
  let ts := PxTargets.targets s
  check "targets: status:gotoLine and status:problems inside the status items' band; cards named"
    ((PxTargets.find? s "status:gotoLine").any (fun r => r.y == p.statusItems.y && r.h == 22) &&
     (PxTargets.find? s "status:problems").isSome && (PxTargets.find? s "card:editor") ==
     some p.editor &&
     ts.all (fun (n, _) => !n.contains ' ')) s!"{ts.map (·.1)}"
  -- 3. scripts: `@name` steps parse to target events
  check "script: mouse press @name / move @name"
    ((Script.parseLine "mouse press @status:gotoLine") matches .ok
        (some (.input #[.mouse { kind := .press, target := "status:gotoLine", .. }])) &&
     (Script.parseLine "move @status:problems") matches .ok
     (some (.input #[.mouse { kind := .drag, button := .none, target := "status:problems", .. }])))
     ""
  -- 4. the shell resolves a scripted target to its point and the reducer acts on it
  let (r, b) ← pxShell 1440 900
  let st := { (guiDocs 1440 900 #["/w/a.lean"]) with pxGeom := none }
  let some sh ← IdeilGui.step b {} { st } | check "shell" false ""; return
  r.events.set #[.mouse
      { kind := .press, button := .left, col := 0, row := 0, target := "status:gotoLine" },
    .mouse { kind := .release, button := .left, col := 0, row := 0, target := "status:gotoLine" }]
  let some sh ← IdeilGui.step b {} sh | check "shell 2" false ""; return
  check "shell: a scripted press on @status:gotoLine opens Go to Line (point → status row)"
    (sh.st.overlay.isSome && sh.st.pxGeom.isSome) s!"{sh.st.message}"
  let _ ← Stub.take r
  -- the grid follows the window: the point layout's cells, not the backend's size
  let g := sh.st.pxGeom.get!
  check "shell: the grid is the one the point layout derives for the window"
      ((sh.st.cols, sh.st.rows) == PxFrame.gridFor sh.st g) ""
  -- 5. real mouse events in points become the cell they stand for
  let lm := layout sh.st
  let pm := lm.px.get!
  let m : Mouse :=
      { kind := .press, button := .left, col := 0, row := 0, pt :=
          some (pm.colX lm.text.x + 3, pm.textTop + 20) }
  let m' := remapMouse (VM.Hit.Map.of sh.st) m
  let s1 := guiDocs 1440 900 #["/w/a.lean"]
  let l1 := layout s1
  let lm1 := (legacyCell s1
      { kind := .press, button := .left, col := l1.text.x + 2, row := l1.text.y }).row
  check
      "legacy cells: a scripted cell press in the editor (no strip with one document) moves \
            one row down; the status row stays"
    (lm1 == l1.text.y + 1 && (legacyCell s1 { kind := .press, col := 3, row := s1.rows - 1 }).row ==
        s1.rows - 1) s!"{lm1}"
  check "remap: a press in the text tile → its cell; in a gap → outside the grid"
    (m'.col == lm.text.x && m'.row == lm.text.y + 1 &&
     (remapMouse (VM.Hit.Map.of sh.st) { m with pt := some (2, 300) }).col == sh.st.cols)
     s!"{m'.col} {m'.row}"

/-- The tab strip (element 3). -/
def tabs (check : Check) : IO Unit := do
  let s := guiDocs 1440 900 #["/w/a.lean", "/w/b.md", "/w/c.png"]
  let s := { s with active := 1 }
  let s := { s with docs := s.docs.modify 2 fun d =>
                      { d with doc := { d.doc with dirty := true } } }
  let l := layout s
  let p := l.px.get!
  let st := (PxTabs.strips s)[0]!
  check
      "tabs: the strip is 32 high on the tab row, one tab per document, each its cells' width, \
            side by side"
    (st.rect == ⟨p.edX, 33, l.tabBar.w * 722 / 100, 32⟩ && st.tabs.size == 3 && st.tabs[0]!.x ==
        p.edX &&
     (List.range 2).all
     (fun k => st.tabs[k]!.x + st.tabs[k]!.w ≤ st.tabs[k + 1]!.x + 1 &&
       st.tabs[k + 1]!.x ≤ st.tabs[k]!.x + st.tabs[k]!.w + 1) &&
     st.tabs.all (fun t => t.w ≥ State.pxTabWidth s.uiMetrics (s.docs[t.i]!))) s!"{repr st.tabs}"
  -- the label cells and `tabAt` agree with the pixel tabs
  let ok := st.tabs.all fun t =>
    match (VM.Hit.Map.of s).cellAt? (t.x + 3) 45 true with
    | some (c, r) => r == l.tabBar.y && (s.tabAt l.tabBar.x c).map (·.1) == some t.i
    | none => false
  check "tabs: a point on a tab is on that tab's cells (`tabAt`)" ok ""
  let t2 := st.tabs[2]!
  let cb := PxTabs.closeBox t2 st.rect
  let closeCell := (VM.Hit.Map.of s).cellAt? (cb.x + 10) (cb.y + 10) true
  check "tabs: the close button's point → the label's × cell (`tabAt` close)"
    ((closeCell.bind fun (c, _) => s.tabAt l.tabBar.x c) == some (2, true)) s!"{closeCell}"
  let ops := PxTabs.ops s
  let ed := s.theme.editor.bg
  let t1 := st.tabs[1]!
  check
      "tabs: the active tab connected (editor background, caps and shoulders of 7, 1 point \
            outline), × on it, ● on the dirty one, no × on the clean inactive"
    (ops.any (fun | .rect x 32 w _ c 7 _ => x == t1.x && w == t1.w && c == ed | _ => false) &&
     ops.any (fun | .stroke x 32 w _ c 1 7 _ =>
                    x == t1.x && w == t1.w && c == s.theme.borderLine | _ => false) &&
     ops.any (fun | .stroke x _ 14 21 _ 1 7 _ => x + 13 == t1.x | _ => false) &&
     ops.any (· matches .icon _ _ _ 16 _ _) &&
     ops.any (fun | .icon c x _ _ _ _ => c == PxTabs.cpDirty && x == cb.x + 2 | _ => false) &&
     ops.any (fun | .icon c x _ _ _ _ =>
                    c == PxIcons.cpClose && x == (PxTabs.closeBox t1 st.rect).x + 2 | _ => false) &&
     !ops.any (fun | .icon c x _ _ _ _ =>
                     c == PxIcons.cpClose && x ==
                     (PxTabs.closeBox st.tabs[0]! st.rect).x + 2 | _ => false)) ""
  let sh := { s with hoverPt := some (cb.x + 10, cb.y + 10) }
  let hops := PxTabs.ops sh
  check "tabs: hovering the dirty tab's button: × instead of ●, the button's hover background"
    (hops.any (fun | .icon c x _ _ _ _ => c == PxIcons.cpClose && x == cb.x + 2 | _ => false) &&
     hops.any (fun | .rect x y 20 20 _ 4 _ => x == cb.x && y == cb.y | _ => false)) ""
  check "tabs: file icons by type (lean code, markdown, image)"
    (ops.any (fun | .icon c _ _ _ col _ =>
                    c == PxIcons.cpFileCode && col == PxIcons.blue | _ => false) &&
     ops.any (fun | .icon c _ _ _ _ _ => c == PxIcons.cpMedia | _ => false)) ""
  -- group actions
  let (sp, spb) := (PxTabs.actionBoxes st)[0]!
  check "tabs: the split action at the strip's right → Split Editor"
    (sp == PxTabs.cpSplit && PxTabs.actionAt? s (spb.x + 5) (spb.y + 5) ==
        some (.inl .splitEditor) &&
     spb.x + spb.w ≤ st.rect.x + st.rect.w) ""
  check "tabs: targets tab:<name>, tab.close:<name>, tabs.split"
    ((PxTargets.find? s "tab:b.md").isSome && PxTargets.find? s "tab.close:c.png" == some cb &&
        (PxTargets.find? s "tabs.split").isSome) ""
  -- one document: the strip is still there (VS Code)
  let s1 := guiDocs 1440 900 #["/w/a.lean"]
  check "tabs: one document still has its strip"
      ((PxTabs.strips s1).size == 1 && !(layout s1).tabBar.isEmpty) ""
  -- overflow: 12 long names: the strip shows the active one, `›`/`‹` cells mapped
  let names := (List.range 12).toArray.map fun i => s!"/w/a_rather_long_file_name_{i}.lean"
  let so := { (guiDocs 1000 700 names) with active := 11 }
  let sto := (PxTabs.strips so)[0]!
  -- The strip scrolls by points (no `‹ ›`): the active tab whole inside the room, the
  -- group actions free (the tabs are clipped under them)
  check
      "tabs: overflow keeps the active tab in view, the tabs inside the strip, the actions free"
    (!sto.left && !sto.more && sto.tabs.any (·.active) &&
     sto.tabs.all (fun t => !t.active || t.x + t.w ≤ sto.rect.x + PxTabs.roomOf sto))
     s!"{sto.left} {sto.more} {sto.rect.x} {PxTabs.roomOf sto} \
           {repr (sto.tabs.map fun t => (t.i, t.x, t.w, t.active))}"
  -- the shell: a scripted press on @tab.close:a.lean closes it
  let (r, b) ← pxShell 1440 900
  let st0 := { (guiDocs 1440 900 #["/w/a.lean", "/w/b.lean"]) with pxGeom := none }
  let some sh ← IdeilGui.step b {} { st := st0 } | check "tabs shell" false ""; return
  r.events.set #[.mouse
      { kind := .press, button := .left, col := 0, row := 0, target := "tab.close:a.lean" },
    .mouse { kind := .release, button := .left, col := 0, row := 0, target := "tab.close:a.lean" }]
  let some sh ← IdeilGui.step b {} sh | check "tabs shell 2" false ""; return
  check "tabs shell: a press on @tab.close:a.lean closes a.lean" (sh.st.docs.size == 1)
      s!"{sh.st.docs.size}"
  r.events.set #[.mouse
      { kind := .press, button := .left, col := 0, row := 0, target := "tabs.split" }]
  let some sh ← IdeilGui.step b {} sh | check "tabs shell 3" false ""; return
  check "tabs shell: @tabs.split splits the editor"
      ((layout sh.st).splitBorder.isEmpty == false || sh.st.other?.isSome) ""

/-- The activity bar and the side bar (element 4). -/
def side (check : Check) : IO Unit := do
  let s := guiDocs 1440 900 #["/w/a.lean"]
  let s := { s with tree :=
                      (s.tree.setChildren "/w"
                        #[("src", true), ("a.lean", false), ("README.md", false)]).1 }
  let l := layout s
  let p := l.px.get!
  let its := PxSide.items p
  check "activity: 6 items 44 apart from the card's top, the gear at the bottom"
    (its.size == 6 && its[0]!.2 == ⟨4, 32, 44, 44⟩ && its[1]!.2.y == 76 && its[5]!.2.y + 44 ==
        p.activity.y + p.activity.h) ""
  let aops := PxSide.activityOps s p
  check "activity: Explorer active (side bar shown): its rounded background, 24 point icons"
    (aops.any (· == .rect 10 38 32 32 (s.theme.get .listInactiveSel).bg 4) &&
        aops.any (· matches .icon _ _ _ 24 _ _)) s!"{repr (aops.extract 0 3)}"
  let sg := { s with git :=
                       { s.git with marks :=
                                      #[("/w/a.lean", .modified), ("/w/README.md", .untracked)] } }
  check "activity: the Source Control badge counts the changed files"
    ((PxSide.activityOps sg p).any (· matches .text _ _ "2" 9 _ 600 _)) ""
  check
      "activity: Explorer toggles the side bar, Search is Find in Files, the gear the Manage \
            menu"
    (PxSide.actionAt? s 20 50 none == some (.cmd .toggleSidebar) && PxSide.actionAt? s 20 95 none ==
        some (.cmd .findInFiles) &&
     PxSide.actionAt? s 20 (its[5]!.2.y + 5) none == some (.cmd .manageMenu)) ""
  -- the side bar: 22 point rows under the 35 title, each the cell of its row
  check "side bar: the reducer's rows cut to the 22 point rows of the card"
    (l.sidebar.h == Layout.sidebarRowsPx l p.geom || l.sidebar.h < Layout.sidebarRowsPx l p.geom)
        s!"{l.sidebar.h}"
  let r1 := PxSide.rowRectS s p 1
  check
      "side bar: row 1 at 32 + 1 + 35 + 28 (the folder's 28 point header), its point → the cell \
            of row sidebar.y + 1; the title → no cell"
    (r1.y == 96 && (VM.Hit.Map.of s).cellAt? (r1.x + 30) (r1.y + 5) true ==
        some (l.sidebar.x + (r1.x + 30 - r1.x) * 100 / 722, l.sidebar.y + 1) &&
     (VM.Hit.Map.of s).cellAt? (r1.x + 30) 50 true == some (s.cols, s.rows))
     s!"{(VM.Hit.Map.of s).cellAt? (r1.x + 30) (r1.y + 5) true}"
  let rows := PxSide.rows s l
  check
      "side bar: the root as a 12 point semibold header, folders with twisties and folder \
            icons, files with their icons"
    (rows[0]!.header && rows[0]!.label == "w" && rows[0]!.weight == 600 && rows[1]!.twistie ==
        some false && rows[1]!.icon.map (·.1) == some PxIcons.cpFolder &&
     rows[2]!.icon.map (·.1) == some PxIcons.cpFileCode && rows[3]!.icon.map (·.1) ==
     some PxIcons.cpMarkdown) s!"{rows.map (·.label)}"
  let rg := PxSide.rows sg l
  check "side bar: git letters coloured (M, U for untracked)"
      (rg[2]!.right == "M" && rg[3]!.right == "U") s!"{rg.map (·.right)}"
  let sops := PxSide.sidebarOps s p
  check
      "side bar: the Explorer title at 12 points semibold (modern UI), rows' labels at 13, the \
            active file's row in the inactive selection"
    (sops.any (· matches .text _ _ "Explorer" 12 _ 600 _) &&
        sops.any (· matches .text _ _ "a.lean" 13 _ _ _) &&
     sops.any (· == .rect r1.x (r1.y + 22) r1.w 22 (s.theme.get .listInactiveSel).bg)) ""
  let sf := { s with focus := .sidebar, tree := { s.tree with sel := 2 } }
  let fops := PxSide.sidebarOps sf p
  check "side bar: focused: the selected row in the active selection with the focus outline"
    (fops.any (· == .rect r1.x (r1.y + 22) r1.w 22 (s.theme.get .listActiveSel).bg) &&
     fops.any (fun | .stroke x y _ 22 _ 1 0 _ => x == r1.x && y == r1.y + 22 | _ => false)) ""
  let sh := { s with hoverPt := some (r1.x + 10, r1.y + 22 + 30) }
  check
      "side bar: hover background on the row under the pointer, the title actions while over \
            the side bar"
    ((PxSide.sidebarOps sh p).any
        (· == .rect r1.x (r1.y + 44) r1.w 22 (s.theme.get .listHover).bg) &&
     (PxSide.sidebarOps sh p).any (fun | .icon c _ _ 16 _ _ => c == PxSide.cpNewFile | _ => false))
     ""
  check "side bar targets: tree:<label>, activity:explorer, side.action:newFile"
    ((PxTargets.find? s "tree:a.lean") == some (PxSide.rowRectS s p 2) &&
        (PxTargets.find? s "activity:explorer").isSome &&
     (PxTargets.find? s "side.action:newFile").isSome) ""
  -- the shell: @activity:explorer hides the side bar
  let (r, b) ← pxShell 1440 900
  let st0 := { s with pxGeom := none }
  let some sh ← IdeilGui.step b {} { st := st0 } | check "side shell" false ""; return
  r.events.set #[.mouse
      { kind := .press, button := .left, col := 0, row := 0, target := "activity:explorer" }]
  let some sh ← IdeilGui.step b {} sh | check "side shell 2" false ""; return
  check "side shell: a press on @activity:explorer hides the side bar" (!sh.st.prefs.sidebar) ""

/-- The breadcrumbs (element 5). -/
def crumbs (check : Check) : IO Unit := do
  let s := guiDocs 1440 900 #["/w/src/a.lean"]
  let l := layout s
  let p := l.px.get!
  let b := (PxCrumbs.bars s)[0]!
  check "crumbs: the 22 point row under the tab strip, segments from 20 in, 16 point separators"
    (b.rect == ⟨p.edX, 65, l.breadcrumbs.w * 722 / 100, 22⟩ && b.segs.size ≥ 2 && b.segs[0]!.x ==
        p.edX + 20 &&
     (List.range (b.segs.size - 1)).all
     (fun i => b.segs[i]!.x + b.segs[i]!.w + 16 == b.segs[i + 1]!.x)) s!"{b.segs.map (·.text)}"
  let ok := b.segs.all fun g =>
    match (VM.Hit.Map.of s).cellAt? (g.x + 1) 70 true with
    | some (c, _) => Chrome.crumbAt s (c - l.breadcrumbs.x) == some g.crumb
    | none => false
  check "crumbs: a point on a segment → its first cell (`crumbAt` agrees)" ok ""
  let ops := PxCrumbs.ops s
  check "crumbs: the file with its icon, chevrons between, 13 point text"
    (ops.any (fun | .icon c _ _ 16 _ _ => c == PxCrumbs.cpSep | _ => false) &&
     ops.any (fun | .icon c _ _ 16 _ _ => c == PxIcons.cpFileCode | _ => false) &&
     ops.any (· matches .text _ _ "a.lean" 13 _ _ _)) ""
  check "pixel chrome: the breadcrumbs are targets" ((PxTargets.find? s "crumb:0").isSome) ""

/-- The panel header (element 6). -/
def panel (check : Check) : IO Unit := do
  let s := guiDocs 1440 900 #["/w/a.lean"]
  let s := { s with build := { s.build with visible := true }, panel :=
                      { s.panel with tab := .problems } }
  let l := layout s
  let p := l.px.get!
  let ps := PxPanel.pills s p
  let h := PxPanel.header p
  check "panel: the card under the editor card 4 apart, the 35 header, the body tile under it"
    (!p.panel.isEmpty && p.panel.y == p.editor.y + p.editor.h + 4 && h.h == 35 &&
     p.tiles.any (fun t => t.name == "panel" && t.y == p.panel.y + 36))
     s!"{repr p.panel} {repr p.editor}"
  check "panel: pills from 5 in, 24 high, 4 apart, title case labels"
    (ps.size ≥ 4 && ps[0]!.box.x == h.x + 5 && ps[0]!.box.h == 24 &&
     (List.range (ps.size - 1)).all
     (fun i => ps[i]!.box.x + ps[i]!.box.w + 4 == ps[i + 1]!.box.x) &&
     ps.any (·.label == "Problems") && ps.any (·.label == "Terminal")) s!"{ps.map (·.label)}"
  let ok := ps.all fun pl =>
    match (VM.Hit.Map.of s).cellAt? (pl.box.x + 2) (pl.box.y + 5) true with
    | some (c, r) =>
        r == l.panel.y && s.panel.tabAt s.build s.problems.size (c - l.panel.x) == some pl.tab
    | none => false
  check "panel: a pill's point → its tab's cell (`Panel.tabAt`)" ok ""
  let ops := PxPanel.ops s
  let act := ps.find? (·.tab == .problems) |>.get!
  check
      "panel: the active tab on its pill (list.inactiveSelectionBackground, radius 4), the \
            close / maximize icons"
    (ops.any (· == .rect act.box.x act.box.y act.box.w 24 (s.theme.get .listInactiveSel).bg 4) &&
     ops.any (fun | .icon c _ _ 16 _ _ => c == PxIcons.cpClose | _ => false) &&
     ops.any (fun | .icon c _ _ 16 _ _ => c == PxPanel.cpMax | _ => false)) ""
  let (_, cb, _) := (PxPanel.actions s p)[0]!
  check
      "panel: the close icon → the × cell (`panelButtonAt` false), the sash → a free header cell"
    (((VM.Hit.Map.of s).cellAt? (cb.x + 5) (cb.y + 5) true).bind
        (fun (c, _) => RunChrome.panelButtonAt s l c) == some false &&
     ((VM.Hit.Map.of s).cellAt? (p.panel.x + 300) (p.panel.y - 2) true).any
     (fun (c, r) =>
       r == l.panel.y && (s.panel.tabAt s.build s.problems.size (c - l.panel.x)).isNone)) ""
  check "pixel chrome: the panel tabs are targets"
      ((PxTargets.find? s "panel.tab:Problems").isSome &&
        (PxTargets.find? s "panel.action:close").isSome && (PxTargets.find? s "panel.sash").isSome)
        ""

/-- Scrollbars and sashes (element 7). -/
def scroll (check : Check) : IO Unit := do
  let s := guiDocs 1440 900 #["/w/a.lean"]
  let text := "\n".intercalate ((List.range 300).map fun i => s!"def x{i} := {i}")
  let s := { s with docs := s.docs.modify 0 fun d => { d with buf := Buffer.ofString text } }
  let l := layout s
  let p := l.px.get!
  let sls := PxScroll.sliders s
  match sls.find? (·.pane == .editor) with
  | none => check "scroll: an editor slider" false s!"{s.scrollThumbs.size}"
  | some sl =>
    let txt := (p.tiles.find? (·.name == "editor")).get!
    let right := (p.tileRect txt).x + (p.tileRect txt).w
    check "scroll: the editor's slider 14 wide at the text tile's right edge, from its top"
      (sl.thumb.w == 14 && sl.thumb.x + 14 == right && sl.band.y == p.textTop && sl.thumb.h ≥ 10)
          s!"{repr sl.thumb} {right}"
    let c := (VM.Hit.Map.of s).cellAt? (sl.thumb.x + 2) (sl.thumb.y + 3) true
    check "scroll: a point on the slider → the track's cell (`scrollbarAt` finds the thumb)"
      ((c.bind fun (col, row) => s.scrollbarAt col row).any (·.2.2 matches .thumb _)) s!"{c}"
    let hops := PxScroll.ops { s with hoverPt := some (sl.thumb.x + 2, sl.thumb.y + 3) }
    check "scroll: the hover colour under the pointer, the active one while dragged (r4)"
      (hops.any (· ==
            .rect sl.thumb.x sl.thumb.y 14 sl.thumb.h
            (PxIcons.sliderUnblend (s.theme.get .scrollbarSliderHoverBg).bg s.theme.editor.bg) 4
            133) &&
       (PxScroll.ops { s with drag := some (.scrollbar .editor) }).any
       (· == .rect sl.thumb.x sl.thumb.y 14 sl.thumb.h
         (PxIcons.sliderUnblend (s.theme.get .scrollbarSliderActiveBg).bg s.theme.editor.bg) 4
         133) &&
       !(PxScroll.ops { s with hoverPt := some (5, 5) }).any (· matches .rect _ _ 14 _ _ _ _)) ""
    check
        "scroll: the slider shows only while the pointer is over its pane (VS Code's auto \
              visibility)"
      ((PxScroll.ops { s with hoverPt := some (sl.band.x - 300, sl.band.y + 40) }).any
          (· matches .rect _ _ 14 _ _ _ 133)) ""
  -- the side bar's sash: the gap → the border cell (a wide-border hit); highlighted while dragged
  let ss := PxScroll.sideSash p
  check "sash: the side bar's 4 point gap → its border, the sash colour while dragged"
    (ss.w == 4 && (((VM.Hit.Map.of s).cellAt? (ss.x + 1) 300 true).bind fun (c, r) =>
          l.hit c r true) == some .sidebarBorder &&
     (PxScroll.ops { s with drag := some .sidebarBorder }).any
     (· == .rect ss.x ss.y ss.w ss.h (s.theme.get .sashHover).fg)) s!"{repr ss}"

/-- The quick pick (element 8). -/
def pick (check : Check) : IO Unit := do
  let s := guiDocs 1440 900 #["/w/a.lean"]
  let (s1, _) := update s (.app (.command .palette))
  match PxPick.geo? s1 with
  | none => check "pick: the palette open has a pixel widget" false s!"{s1.overlay.isSome}"
  | some G =>
    check "pick: 600 wide, centred, under the title bar, the input 26, rows 22"
      (G.box.w == 600 && G.box.x == 420 && G.box.y == 32 && G.input.h == 26 && G.rows.size ==
          G.g.nRows &&
       G.rows.all (·.h == 22) && G.rows[0]!.y == G.input.y + 30) s!"{repr G.box}"
    let ops := PxPick.ops s1
    check
        "pick: radius 8 (modern UI), the input with the focus border, the focused row on \
              quickInputList.focusBackground"
      (ops.any (· == .rect 420 32 600 G.box.h (s.theme.get .popup).bg 8) &&
       ops.any (· == .stroke G.input.x G.input.y G.input.w 26 (s.theme.get .focusBorder).fg 1 6) &&
       ops.any (· == .rect G.rows[0]!.x G.rows[0]!.y G.rows[0]!.w 22 (s.theme.get .popupSel).bg 3))
       ""
    check "pick: key caps on the rows (11 point text in a 1 point box)"
        (ops.any (· matches .stroke _ _ _ 18 _ 1 3 _)) ""
    check "pick: the first alternative's caps in macOS's order; menus show macOS glyphs"
      (PxPick.caps "Cmd-Shift-M, F10" == #["⇧", "⌘", "M"] && PxPick.macKeys "Cmd-Shift-P" ==
          "⇧⌘P" && PxPick.isKeys "Cmd-Shift-Z, Cmd-Y" && !PxPick.isKeys "recently used") ""
    let c := (VM.Hit.Map.of s1).cellAt? (G.rows[2]!.x + 30) (G.rows[2]!.y + 5) true
    check "pick: a point on row 2 → the cell of item row 2 (`rowAt`)"
      ((c.bind fun (col, row) => G.q.rowAt G.g col row) == some (G.q.scroll + 2, false)) s!"{c}"
    check "pick: the cursor in the input (a 1 point caret op)"
        (let sc := PxFrame.screen s1 (render s1 s1.cols s1.rows)
      sc.cursorPt == none && (PxPick.cursor? s1).any fun (cx, _) =>
      sc.chrome.any fun | .rect x _ 1 _ _ _ _ => x == cx | _ => false) ""
    let (s2, _) := update s1 (.key (.char 's') {})
    let (s2, _) := update s2 (.key (.char 'a') {})
    let ops2 := PxPick.ops s2
    check "pick: the matched characters bold in list.highlightForeground"
      (PxPick.matchIdx "sa" "File: Save" == #[6, 7] && ops2.any (· matches .text _ _ _ 13 _ 700 _))
          ""
  -- the shell: press @pick.row:0 runs the first command, the pick closes
  let (r, b) ← pxShell 1440 900
  let st0 := { s1 with pxGeom := none }
  let some sh ← IdeilGui.step b {} { st := st0 } | check "pick shell" false ""; return
  r.events.set #[.mouse
      { kind := .press, button := .left, col := 0, row := 0, target := "pick.input" }]
  let some sh ← IdeilGui.step b {} sh | check "pick shell 2" false ""; return
  check "pick shell: a press on the input keeps the pick open" (sh.st.overlay.isSome) ""
  r.events.set #[.mouse
      { kind := .press, button := .left, col := 0, row := 0, target := "card:status" }]
  let some sh ← IdeilGui.step b {} sh | check "pick shell 3" false ""; return
  check "pick shell: a press outside the widget closes it" (sh.st.overlay.isNone) ""

/-- Context menus (element 9). -/
def menus (check : Check) : IO Unit := do
  let s := guiDocs 1440 900 #["/w/a.lean", "/w/b.lean"]
  let l := layout s
  -- a right press on the first tab: its menu
  let (s1, _) :=
      update s (.mouse
        { kind := .press, button := .right, col := l.tabBar.x + 2, row := l.tabBar.y })
  let bs := PxMenu.boxes s1
  match bs[0]?, s1.overlay with
  | some b, some (.contextMenu m) =>
    check
        "menu: one box at the press's point, rows 24, padding 4, at least 160 wide, inside the \
              window"
      (bs.size == 1 && b.box.h == 8 + b.cells.h * 24 && b.box.w ≥ 160 && b.box.x + b.box.w ≤ 1440 &&
       b.box.y + b.box.h ≤ (layout s1).px.get!.status.y) s!"{repr b.box}"
    let r1 := PxMenu.rowRect b 1
    let c := (VM.Hit.Map.of s1).cellAt? (r1.x + 30) (r1.y + 5) true
    check "menu: a point on row 1 → the cell of item 1 (`rowAt`)"
        ((c.bind fun (col, row) => m.rowAt col row) == some 1) s!"{c}"
    let ops := PxMenu.ops s1
    check
        "menu: radius 8, the selected row on menu.selectionBackground (radius 6), 13 point \
              titles"
      (ops.any (· == .rect b.box.x b.box.y b.box.w b.box.h (s.theme.get .menu).bg 8) &&
       ops.any (· == .rect (PxMenu.rowRect b 0).x (PxMenu.rowRect b 0).y (PxMenu.rowRect b 0).w 24
         (s.theme.get .menuSel).bg 6) &&
       ops.any (· matches .text _ _ _ 13 _ _ _)) ""
    check "pixel chrome: the menu items are targets named menu.item and title"
        ((PxTargets.targets s1).any (·.1.startsWith "menu.item:")) ""
  | _, _ => check "menu: the tab menu opens" false ""
  -- the ≡ menu: a submenu beside its parent
  let (s2, _) :=
      update s (.mouse
        { kind := .press, button := .left, col := Layout.barMenuCol, row := l.commandBar.y })
  let (s3, _) := update s2 (.key .right {})
  let bs3 := PxMenu.boxes s3
  check "menu: the ≡ tree's submenu beside its parent (overlapping by 4)"
    (bs3.size == 2 && bs3[1]!.box.x + 4 == bs3[0]!.box.x + bs3[0]!.box.w)
        s!"{bs3.size} {bs3.map (·.box.x)}"

/-- The find widget (element 10). -/
def find (check : Check) : IO Unit := do
  let s := guiDocs 1440 900 #["/w/a.lean"]
  let (s1, _) := update s (.app (.command .find))
  match PxFind.frame? s1 with
  | none => check "find: a widget" false s!"{s1.find?.isSome}"
  | some (vm, hs) =>
    let l := layout s1
    let p := l.px.get!
    let ed := p.tileRect ((p.tiles.find? (·.name == "editor")).get!)
    let box := (hs.get? .box).getD {}
    let input := (hs.get? .input).getD {}
    let toggle := (hs.get? .toggle).getD {}
    check "find: 419 × 34, 4 under the editor's top right (14 in), the input 24"
      (box.w == 419 && box.h == 34 && box.x + box.w + 14 == ed.x + ed.w && box.y == ed.y + 4 &&
        input.h == 24) s!"{repr box} {repr ed}"
    let cellHits := CellFind.cellHits vm l.find
    let ok := hs.all fun
      | (.button b, r) =>
        (((VM.Hit.Map.of s1).cellAt? (r.x + 5) (r.y + 5) true).bind fun (c, rw) =>
          match cellHits.at? c rw with | some (.button b') => some b' | _ => none) == some b
      | _ => true
    check "find: every button's point → its cell (`FindState.buttonAt`)" ok ""
    check "find: the cursor in the focused input, the chevron is Replace"
      ((let sc := PxFrame.screen s1 (render s1 s1.cols s1.rows)
        sc.cursorPt == none && (PxFind.cursor? vm s1 hs).any fun (cx, _) =>
        sc.chrome.any fun | .rect x _ 1 _ _ _ _ => x == cx | _ => false) &&
       (VM.Hit.Map.of s1).actionAt? (toggle.x + 3) (toggle.y + 3) == some (.cmd .findReplace))
       ""
    let ops := PxFind.ops vm s1 hs
    check "find: the widget's ops (radius 8, a soft shadow, the focused input's border)"
      (ops.any (· == .rect box.x box.y 419 34 (s.theme.get .widget).bg 8) &&
       ops.any (· matches .shadow _ _ 419 34 _ 8 12 _) &&
       ops.any (· == .stroke input.x input.y input.w 24 (s.theme.get .focusBorder).fg 1 2)) ""
  let (s2, _) := update s1 (.app (.command .findReplace))
  check "find: the replace row: 64 high, its input and buttons"
    ((PxFind.frame? s2).any fun (_, hs) =>
        (hs.get? .box).any (·.h == 64) && (hs.get? .replaceInput).isSome &&
          (hs.get? (.button .replaceAll)).isSome) ""

/-- The message of a quit whose Save All failed for two tabs (`State.notSavedQuitText`, which
shortens each long name in its middle by design), with long names (one without a blank, one in
Japanese) and reasons, as its toast is drawn at window widths from 1440 to 420 points: every text
of the toast is inside its box, left of the close button; the lines, joined without blanks, equal
that shortened message joined so, and no line ends with `…` (the toast did not cut it); the toast
shows the warning icon in the warning colour. -/
def toastTwoNames (check : Check) : IO Unit := do
  let msg := State.notSavedQuitText
    #[("Wwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwww.lean", "is read-only"),
      ("数学定理の証明についての非常に長いモジュール名前空間ファイル名称一号.lean",
        "Permission denied (error code: 13)")] 2
  let squeeze (t : String) : String := String.ofList (t.toList.filter (· != ' '))
  for (ww, wh) in [(1440, 900), (1000, 700), (600, 700), (420, 700)] do
    let s := { guiDocs ww wh #["/w/a.lean"] with message := msg }
    let m := s.uiMetrics
    let some t := (PxDialog.toasts s).find? (·.stack?.isNone)
      | check s!"toast: the two names' message at {ww} × {wh}" false ""
    let b := t.box
    let texts := (PxDialog.toastOps s).filterMap fun
      | .text x _ txt sz .. => some (x, x + m.widthPt sz 400 txt, txt)
      | _ => none
    let inBox := texts.all fun (l, r, _) => b.x ≤ l && r ≤ (PxDialog.closeBox b).x
    let warn := s.theme.fgOr .msgWarning (.rgb 0xCC 0xA7 0)
    let icon := (PxDialog.toastOps s).any fun
      | .icon cp _ _ _ c => cp == Codicon.warning && c == warn
      | _ => false
    check s!"toast: a quit that a failed save stopped shows the warning icon at {ww} × {wh}" icon ""
    check s!"toast: a message naming two items wraps inside its box at {ww} × {wh}, whole"
      (inBox && t.whole && texts.size ≥ 2 && texts.all (!·.2.2.endsWith "…") &&
        squeeze (String.join (texts.toList.map (·.2.2))) == squeeze msg)
      s!"box {b.x}+{b.w}, close at {(PxDialog.closeBox b).x}; {texts.map fun (l, r, _) => (l, r)}"

/-- The build message with the replay clause beside changed sources (`qualifyReplay`, the longest
message a blueprint build gives) as a toast at every window width: inside the window, wrapped,
and whole where the window is tall enough; in a window too short for it, its last line ends with
`…` and the toast's hover shows the whole message, inside the window. -/
def toastWrap (check : Check) : IO Unit := do
  let msg := "Blueprint generated from the code: 12 declarations in 3 modules; 10 Lean complete, \
    2 with sorry" ++ Ideil.Project.SiteGenerator.qualifyReplay
      "; kernel replay: accepted by both checkers, 1,509 constants" true
  let words (t : String) : List String := (t.splitOn " ").filter (!·.isEmpty)
  for (ww, wh) in [(1440, 900), (1100, 800), (800, 700), (600, 700), (420, 700), (1100, 160)] do
    let s := { guiDocs ww wh #["/w/a.lean"] with message := msg }
    let m := s.uiMetrics
    let right : ChromeOp → Nat
      | .rect x _ w .. | .stroke x _ w .. | .shadow x _ w .. => x + w
      | .text x _ t sz .. => x + m.widthPt sz 400 t
      | .icon _ x _ sz .. => x + sz
      | _ => 0
    let ops := PxDialog.toastOps s
    let texts := ops.filterMap fun | .text _ _ t .. => some t | _ => none
    let some (b, ls) := PxDialog.toast? s
      | check s!"toast: the replay message's toast at {ww} × {wh}" false ""
    let inside := ops.all (right · ≤ ww) && b.x + b.w ≤ ww && b.y + b.h ≤ wh
    if wh ≥ 700 then
      check s!"toast: the replay message at {ww} × {wh} is inside the window and shown whole, \
          its qualification included (\"not the sources\")"
        (inside && words (" ".intercalate texts.toList) == words msg &&
          texts.all (!·.endsWith "…") && PxDialog.toastFull? s "toast" == none)
        s!"{ops.map right} {texts}"
    else
      let s1 := { s with hoverPt := some (b.x + 40, b.y + b.h / 2), hoverSince := 0, nowMs := 2000 }
      let tip := PxTargets.tooltipOps s1
      let tipTexts := tip.filterMap fun | .text _ _ t .. => some t | _ => none
      check s!"toast: the replay message in a {ww} × {wh} window: inside it, its last line ends \
          with …, and its hover shows it whole, inside the window"
        (inside && ls.size ≥ 1 && (ls.back?.any (·.endsWith "…")) &&
          PxDialog.toastFull? s "toast" == some msg &&
          words (" ".intercalate tipTexts.toList) == words msg && tip.all (right · ≤ ww))
        s!"{ls} {tipTexts}"

/-- The title bar, dialogs, the toast (element 11). -/
def overlays (check : Check) : IO Unit := do
  let s := guiDocs 1440 900 #["/w/a.lean"]
  let l := layout s
  let its := PxTitle.items s
  let ok := its.all fun (k, _, b, _) =>
    let hit := ((VM.Hit.Map.of s).cellAt? (b.x + 5) (b.y + 5) true).bind fun (c, r) => l.barHit? c r
    match VM.Named.name k with
    | "title.back" => hit == some .back
    | "title.forward" => hit == some .forward | "title.menu" => hit == some .menu
    | "title.sidebar" => hit == some .sidebar
    | "title.panel" => hit == some .panel | "title.infoview" => hit == some .infoview
    | _ => false
  check
      "title: every item's point → its bar cell (`barHit?`), the command center → quick open's \
            box"
    (ok && its.size == 6 &&
        ((PxTitle.centre s).bind fun c =>
          ((VM.Hit.Map.of s).cellAt? (c.x + 10) (c.y + 5) true).bind fun (cc, r) =>
          l.barHit? cc r) == some .centre) s!"{its.map fun i => VM.Named.name i.1}"
  -- a dialog: close a dirty tab
  let sd := { s with docs := s.docs.modify 0 fun d =>
                       { d with doc := { d.doc with dirty := true } } }
  let (s1, _) := update sd (.app (.command .closeTab))
  match PxDialog.geo? s1 with
  | none => check "dialog: the close prompt is a pixel dialog" false s!"{s1.overlay.isSome}"
  | some G =>
    check
        "dialog: 480 wide, centred, buttons 26 high at the bottom right, the selected one \
              primary"
      (G.box.w == 480 && G.box.x == 480 && G.buttons.all (·.2.h == 26) &&
       (PxDialog.dialogOps s1).any (· matches .rect _ _ _ 26 _ 4 _)) s!"{repr G.box}"
    let ok := G.buttons.all fun (i, r) =>
      (((VM.Hit.Map.of s1).cellAt? (r.x + 5) (r.y + 5) true).bind fun (c, rw) =>
          G.d.buttonAt G.cells c rw) == some i
    check "dialog: each button's point → its cell (`Dialog.buttonAt`); elsewhere no cell"
      (ok && (VM.Hit.Map.of s1).cellAt? 5 5 true == some (s1.cols, s1.rows)) ""
  -- the toast
  let st := { s with message := "Saved /w/a.lean" }
  match PxDialog.toast? st with
  | none => check "toast" false ""
  | some (b, ls) =>
    let p := l.px.get!
    check "toast: 450 wide at the bottom right above the status bar, the message, an info icon"
      (b.w == 450 && b.x + b.w + 7 == 1440 && b.y + b.h + 7 == p.status.y && ls ==
          #["Saved /w/a.lean"] &&
       (PxDialog.toastOps st).any (· matches .icon _ _ _ 16 _ _)) s!"{repr b}"
  check "toast: errors get the error icon" (PxDialog.severityOf "Error: build failed" == .error)
      ""
  -- The blueprint item in the packed status bar: one item; a press on it opens its menu
  let sb := { s with blueprint :=
                       { s.blueprint with detected := true, freshness := .building, freshLabel :=
                                            "rebuilding: Main" } }
  match PxTargets.find? sb "status:blueprint" with
  | none => check "status: the blueprint item is a packed item" false (statusText sb)
  | some r =>
    let (sb1, _) :=
        update sb (.mouse
          { kind := .press, button := .left, col := 0, row := sb.rows - 1, pt := some r.centre })
    check
        "status: a press on the blueprint item (· rebuilding: …) opens its menu, drawn as a pixel \
              menu above the status bar"
      ((match sb1.overlay with | some (.contextMenu _) => true | _ => false) &&
       (PxMenu.boxes sb1).all (fun b => b.box.y + b.box.h ≤ (layout sb1).px.get!.status.y))
       s!"{repr r}"

end PixelChrome
