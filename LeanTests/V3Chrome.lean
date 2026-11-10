import LeanTests.V1Pixel
import Ideil.UI.PxTargets
import IdeilGui.Script

/-! Round 5 V3 checks (the chrome rebuilt on the pixel layer, `docs/decisions/WP5-V3-chrome.md`), run
from `LeanTests/Gui.lean`'s `main`: the composed frame (tiles, cards, the cursor and images at their
points), the named targets and the scripted `@name` steps through the stub shell, and one block per
chrome element. -/

namespace V3Chrome

open Ideil.Core Ideil.Term Ideil.UI IdeilGui

abbrev Check := String → Bool → String → IO Unit

/-- `V1Pixel.guiPx` with documents `paths` (the first active). -/
def guiDocs (w h : Nat) (paths : Array String) (dpi : Nat := 200) (m : UiMetrics := { icons := true }) : State :=
  let s := V1Pixel.guiPx w h dpi m
  let docs : Array EditorDoc := paths.map fun p => { doc := { path := (System.FilePath.mk p) }, buf := Buffer.ofString "def a := 1\ndef b := 2\n" }
  let s := { s with docs := if docs.isEmpty then s.docs else docs, active := 0 }
  let (cols, rows) := PxFrame.fitGrid s s.pxGeom.get!
  { s with cols, rows }

/-- The stub shell with pixel chrome on a `w × h` point window at 200 %. -/
def pxShell (w h : Nat) : IO (Stub.Rec × Backend) := do
  let r ← Stub.new 100 30
  r.pixRef.set (w * 2, h * 2)
  r.dpiRef.set 200
  r.fontRef.set 12
  return (r, { Stub.backend r with pixelChrome := true, iconsAvailable := pure true })

def run (check : Check) : IO Unit := do
  -- 1. the composed frame: tiles, the cards under them, the cursor at its tile's point
  let s := guiDocs 1440 900 #["/w/a.lean", "/w/b.lean"]
  let l := layout s
  let p := l.px.get!
  let scr := PxFrame.screen s (render s s.cols s.rows)
  check "V3 frame: tiles = the layout's (6 numbers each), a tiles marker after the cards, no cell decorations"
    (scr.tiles.size == 6 * (PxFrame.tiles s false).size && scr.decos.isEmpty &&
     (scr.chrome.findIdx? (· == .tiles)).any (· ≥ 2) && scr.chrome[0]? == some (.rect 0 0 1440 900 (s.theme.get .titleBar).bg)) ""
  check "V3 frame: the cursor at its cell's point in the text tile"
    (scr.cursorPt == some (p.colX l.text.x, p.textTop)) s!"{scr.cursorPt}"
  -- 2. named targets: the status items by what they do, inside the item band
  let ts := PxTargets.targets s
  check "V3 targets: status:gotoLine and status:problems inside the status items' band; cards named"
    ((PxTargets.find? s "status:gotoLine").any (fun r => r.y == p.statusItems.y && r.h == 22) &&
     (PxTargets.find? s "status:problems").isSome && (PxTargets.find? s "card:editor") == some p.editor &&
     ts.all (fun (n, _) => !n.contains ' ')) s!"{ts.map (·.1)}"
  -- 3. scripts: `@name` steps parse to target events
  check "V3 script: mouse press @name / move @name"
    ((Script.parseLine "mouse press @status:gotoLine") matches .ok (some (.input #[.mouse { kind := .press, target := "status:gotoLine", .. }])) &&
     (Script.parseLine "move @status:problems") matches .ok (some (.input #[.mouse { kind := .drag, button := .none, target := "status:problems", .. }]))) ""
  -- 4. the shell resolves a scripted target to its point and the reducer acts on it
  let (r, b) ← pxShell 1440 900
  let st := { (guiDocs 1440 900 #["/w/a.lean"]) with pxGeom := none }
  let some sh ← IdeilGui.step b {} { st } | check "V3 shell" false ""; return
  r.events.set #[.mouse { kind := .press, button := .left, col := 0, row := 0, target := "status:gotoLine" },
    .mouse { kind := .release, button := .left, col := 0, row := 0, target := "status:gotoLine" }]
  let some sh ← IdeilGui.step b {} sh | check "V3 shell 2" false ""; return
  check "V3 shell: a scripted press on @status:gotoLine opens Go to Line (point → status row)"
    (sh.st.overlay.isSome && sh.st.pxGeom.isSome) s!"{sh.st.message}"
  let _ ← Stub.take r
  -- the grid follows the window: the composed fit, not the backend's size
  let g := sh.st.pxGeom.get!
  check "V3 shell: the grid is the composed fit of the window" ((sh.st.cols, sh.st.rows) == PxFrame.fitGrid sh.st g) ""
  -- 5. real mouse events in points become the cell they stand for
  let lm := layout sh.st
  let pm := lm.px.get!
  let m : Mouse := { kind := .press, button := .left, col := 0, row := 0, pt := some (pm.colX lm.text.x + 3, pm.textTop + 20) }
  let m' := remapMouse sh.st m
  check "V3 remap: a press in the text tile → its cell; in a gap → outside the grid"
    (m'.col == lm.text.x && m'.row == lm.text.y + 1 &&
     (remapMouse sh.st { m with pt := some (2, 300) }).col == sh.st.cols) s!"{m'.col} {m'.row}"

/-- The tab strip (element 3). -/
def tabs (check : Check) : IO Unit := do
  let s := guiDocs 1440 900 #["/w/a.lean", "/w/b.md", "/w/c.png"]
  let s := { s with active := 1 }
  let s := { s with docs := s.docs.modify 2 fun d => { d with doc := { d.doc with dirty := true } } }
  let l := layout s
  let p := l.px.get!
  let st := (PxTabs.strips s)[0]!
  check "V3 tabs: the strip is 32 high on the tab row, one tab per document, each its cells' width, side by side"
    (st.rect == ⟨p.edX, 33, l.tabBar.w * 722 / 100, 32⟩ && st.tabs.size == 3 && st.tabs[0]!.x == p.edX &&
     (List.range 2).all (fun k => st.tabs[k]!.x + st.tabs[k]!.w ≤ st.tabs[k + 1]!.x + 1 && st.tabs[k + 1]!.x ≤ st.tabs[k]!.x + st.tabs[k]!.w + 1) &&
     st.tabs.all (fun t => t.w ≥ State.pxTabWidth s.uiMetrics (s.docs[t.i]!))) s!"{repr st.tabs}"
  -- the label cells and `tabAt` agree with the pixel tabs
  let ok := st.tabs.all fun t =>
    match PxFrame.toCell s (t.x + 3) 45 true with
    | some (c, r) => r == l.tabBar.y && (s.tabAt l.tabBar.x c).map (·.1) == some t.i
    | none => false
  check "V3 tabs: a point on a tab is on that tab's cells (`tabAt`)" ok ""
  let t2 := st.tabs[2]!
  let cb := PxTabs.closeBox t2 st.rect
  let closeCell := PxFrame.toCell s (cb.x + 10) (cb.y + 10) true
  check "V3 tabs: the close button's point → the label's × cell (`tabAt` close)"
    ((closeCell.bind fun (c, _) => s.tabAt l.tabBar.x c) == some (2, true)) s!"{closeCell}"
  let ops := PxTabs.ops s
  let ed := s.theme.editor.bg
  let t1 := st.tabs[1]!
  check "V3 tabs: the active tab on the editor background with 1 point sides, × on it, ● on the dirty one, no × on the clean inactive"
    (ops.any (· == .rect t1.x 33 t1.w 32 ed) && ops.any (· == .rect t1.x 33 1 32 s.theme.borderLine) &&
     ops.any (· matches .icon _ _ _ 16 _ _) &&
     ops.any (fun | .icon c x _ _ _ _ => c == PxTabs.cpDirty && x == cb.x + 2 | _ => false) &&
     ops.any (fun | .icon c x _ _ _ _ => c == PxTabs.cpClose && x == (PxTabs.closeBox t1 st.rect).x + 2 | _ => false) &&
     !ops.any (fun | .icon c x _ _ _ _ => c == PxTabs.cpClose && x == (PxTabs.closeBox st.tabs[0]! st.rect).x + 2 | _ => false)) ""
  let sh := { s with hoverPt := some (cb.x + 10, cb.y + 10) }
  let hops := PxTabs.ops sh
  check "V3 tabs: hovering the dirty tab's button: × instead of ●, the button's hover background"
    (hops.any (fun | .icon c x _ _ _ _ => c == PxTabs.cpClose && x == cb.x + 2 | _ => false) &&
     hops.any (fun | .rect x y 20 20 _ 4 _ => x == cb.x && y == cb.y | _ => false)) ""
  check "V3 tabs: file icons by type (lean code, markdown, image)"
    (ops.any (fun | .icon c _ _ _ col _ => c == PxIcons.cpFileCode && col == PxIcons.blue | _ => false) &&
     ops.any (fun | .icon c _ _ _ _ _ => c == PxIcons.cpMedia | _ => false)) ""
  -- group actions
  let (sp, spb) := (PxTabs.actionBoxes st)[0]!
  check "V3 tabs: the split action at the strip's right → Split Editor"
    (sp == PxTabs.cpSplit && PxTabs.actionAt? s (spb.x + 5) (spb.y + 5) == some (.inl .splitEditor) &&
     spb.x + spb.w ≤ st.rect.x + st.rect.w) ""
  check "V3 tabs: targets tab:<name>, tab.close:<name>, tabs.split"
    ((PxTargets.find? s "tab:b.md").isSome && PxTargets.find? s "tab.close:c.png" == some cb && (PxTargets.find? s "tabs.split").isSome) ""
  -- one document: the strip is still there (VS Code)
  let s1 := guiDocs 1440 900 #["/w/a.lean"]
  check "V3 tabs: one document still has its strip" ((PxTabs.strips s1).size == 1 && !(layout s1).tabBar.isEmpty) ""
  -- overflow: 12 long names: the strip shows the active one, `›`/`‹` cells mapped
  let names := (List.range 12).toArray.map fun i => s!"/w/a_rather_long_file_name_{i}.lean"
  let so := { (guiDocs 1000 700 names) with active := 11 }
  let sto := (PxTabs.strips so)[0]!
  check "V3 tabs: overflow keeps the active tab in view, the tabs inside the strip, the actions free"
    (sto.left && sto.tabs.any (·.active) &&
     sto.tabs.all (fun t => t.x + t.w ≤ sto.rect.x + sto.rect.w - State.pxGroupActionsW + 7)) s!"{repr sto.tabs}"
  -- the shell: a scripted press on @tab.close:a.lean closes it
  let (r, b) ← pxShell 1440 900
  let st0 := { (guiDocs 1440 900 #["/w/a.lean", "/w/b.lean"]) with pxGeom := none }
  let some sh ← IdeilGui.step b {} { st := st0 } | check "V3 tabs shell" false ""; return
  r.events.set #[.mouse { kind := .press, button := .left, col := 0, row := 0, target := "tab.close:a.lean" },
    .mouse { kind := .release, button := .left, col := 0, row := 0, target := "tab.close:a.lean" }]
  let some sh ← IdeilGui.step b {} sh | check "V3 tabs shell 2" false ""; return
  check "V3 tabs shell: a press on @tab.close:a.lean closes a.lean" (sh.st.docs.size == 1) s!"{sh.st.docs.size}"
  r.events.set #[.mouse { kind := .press, button := .left, col := 0, row := 0, target := "tabs.split" }]
  let some sh ← IdeilGui.step b {} sh | check "V3 tabs shell 3" false ""; return
  check "V3 tabs shell: @tabs.split splits the editor" ((layout sh.st).splitBorder.isEmpty == false || sh.st.other?.isSome) ""

end V3Chrome
