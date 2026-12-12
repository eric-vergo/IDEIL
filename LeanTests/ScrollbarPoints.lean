/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.PaneScroll
import LeanTests.OutlineHelpScratch
import LeanTests.ViewConsistency
import LeanTests.VisibleDefects
import LeanTests.ThPixel
import LeanTests.Library
import Ideil.UI.Panel

/-!
# Scroll bars by points, and presses against what is drawn

With pixel chrome every scroll bar the app draws is dragged and pressed in points, as VS Code's
scroll bars are (`AbstractScrollbar`, `ScrollbarState`): a drag keeps the point where the thumb was
grabbed under the pointer, and a press in the track off the thumb centres the thumb on the press and
holds it for a drag. Checked through the shell's hit map (`PaneScroll.at_`, `remapMouse`) and the
reducer on a 1440 × 900 point scene, on the drawn sliders (`PxScroll.sliders`):

1. **drag**: the thumb is grabbed and dragged in 1 point steps down past the track's end and back
   up past its top; at every step the drawn thumb's top is within 1 point of where the pointer put
   it (the grab offset kept, clamped to the track) and never moves against the pointer;
2. **track**: a press at seven heights of the track leaves the drawn thumb's centre within 1 point
   of the press (clamped at the ends); a drag from there moves the thumb with the pointer; the same
   on the Markdown preview (the editor's slider) and, through the shell's point pass
   (`PxScroll.overlayEvents`), on the sliders over the OUTLINE section, the key reference, the
   hover and the completion list;
3. **lists**: a press on a panel list's row after the wheel moved the list by part of a row selects
   the row drawn and leaves the list where it is drawn; a key that selects a row out of view
   reveals it; the same press on the theme designer's list and on the Library page;
4. **batch**: a press in the same batch as an earlier wheel event lands on the row drawn under the
   pointer (the editor, the Problems and Search lists, the Explorer, the quick pick), and the wheel
   still applies; a wheel after the press applies too.

The terminal UI keeps rows (its scroll bars are cells; `ScrollbarsTabsMouse`).
-/

namespace ScrollbarPoints

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-- A left-button mouse event of `kind` at window point (`x`, `y`), mapped by the shell's hit map
of `s` (the frame drawn last). -/
def at_ (s : State) (kind : MouseKind) (x y : Nat) : Mouse :=
  remapMouse (VM.Hit.Map.of s)
    { kind, button := .left, col := 0, row := 0, pt := some (x, y) }

/-- `s` after a left-button event of `kind` at (`x`, `y`), settled (the next frame). -/
def ev (s : State) (kind : MouseKind) (x y : Nat) : State :=
  PixelHitPath.settle (update s (.mouse (at_ s kind x y))).1

/-- The drawn slider of `pane`. -/
def slider? (s : State) (pane : Layout.ScrollPane) : Option PxScroll.Slider :=
  (PxScroll.sliders s).find? (·.pane == pane)

/-- `v` clamped to `[lo, hi]`. -/
def clampTo (v lo hi : Int) : Int := max lo (min hi v)

/-- The distance of two numbers. -/
def dist (a b : Int) : Nat := (a - b).natAbs

/-- A slider's band and drawn thumb in a state. -/
abbrev Look := State → Option (PxRect × PxRect)

/-- A left-button event of a kind at a point, applied to a state (the next frame). -/
abbrev Step := State → MouseKind → Nat → Nat → State

/-- The drawn slider of `pane` as a `Look`. -/
def paneLook (pane : Layout.ScrollPane) : Look := fun s =>
  (slider? s pane).map fun sl => (sl.band, sl.thumb)

/-- The drag check on the slider `look` finds in `s0`, with events applied by `step`: grab the
thumb at its centre, drag it in 1 point steps down to `slack` points past the track's end and back
up to `slack` points past its top; the steps where the drawn thumb's top is more than 1 point from
the pointer's place for it, or moved against the pointer. -/
def dragSweepBy (look : Look) (step : Step) (s0 : State) (slack : Nat := 20) :
    Option (Array String) := Id.run do
  let some (band, thumb) := look s0 | return none
  let room := band.h - min band.h thumb.h
  let x := thumb.x + thumb.w / 2
  let grab := thumb.h / 2
  let y0 := thumb.y + grab
  let lo : Int := band.y
  let hi : Int := band.y + room
  let mut s := step s0 .press x y0
  let mut bad : Array String := #[]
  let mut prev : Int := thumb.y
  let down := (List.range (room + slack + 1)).map fun k => (Int.ofNat y0 + Int.ofNat k, true)
  let top : Int := Int.ofNat (y0 + room + slack)
  let up := (List.range (2 * slack + room + 1)).map fun k => (top - Int.ofNat k, false)
  for (y, isDown) in down ++ up do
    if y < 0 then continue
    s := step s .drag x y.toNat
    let some (_, t) := look s | bad := bad.push s!"y {y}: no slider"; continue
    let want := clampTo (y - grab) lo hi
    let got : Int := t.y
    if dist got want > 1 then bad := bad.push s!"y {y}: top {got} want {want}"
    if (isDown && got < prev) || (!isDown && got > prev) then
      bad := bad.push s!"y {y}: top {got} moved against the pointer from {prev}"
    prev := got
  return some bad

/-- The drag check on `pane` of `s0` through the shell's hit map (`dragSweepBy`). -/
def dragSweep (s0 : State) (pane : Layout.ScrollPane) (slack : Nat := 20) :
    Option (Array String) :=
  dragSweepBy (paneLook pane) ev s0 slack

/-- The track check on the slider `look` finds in `s0`, with events applied by `step`: presses at
seven heights of the track; the presses after which the drawn thumb's centre is more than 1 point
from the press (clamped to where the centre can be), or a drag of 12 points from there does not
move it 12 points. -/
def trackPressesBy (look : Look) (step : Step) (s0 : State) : Option (Array String) := Id.run do
  let some (b, thumb0) := look s0 | return none
  let th := thumb0.h
  let room := b.h - min b.h th
  let x := b.x + b.w / 2
  let mut bad : Array String := #[]
  for f in [3, 15, 30, 50, 70, 85, 97] do
    let y := b.y + b.h * f / 100
    -- off the thumb only (a press on it grabs it)
    if thumb0.y ≤ y && y < thumb0.y + th then continue
    let s := step s0 .press x y
    let some (_, t) := look s | bad := bad.push s!"{f}%: no slider"; continue
    let want := clampTo y (b.y + th / 2) (b.y + room + th / 2)
    let got : Int := t.y + th / 2
    if dist got want > 1 then bad := bad.push s!"{f}% (y {y}): centre {got} want {want}"
    -- the press holds the thumb: a drag from it moves it with the pointer
    let y2 := if f < 50 then y + 12 else y - 12
    let s2 := step s .drag x y2
    let some (_, t2) := look s2 | bad := bad.push s!"{f}%: no slider after the drag"; continue
    let want2 := clampTo (Int.ofNat t.y + (Int.ofNat y2 - y)) b.y (b.y + room)
    if dist t2.y want2 > 1 then
      bad := bad.push s!"{f}% drag: top {t2.y} want {want2}"
  return some bad

/-- The track check on `pane` of `s0` through the shell's hit map (`trackPressesBy`). -/
def trackPresses (s0 : State) (pane : Layout.ScrollPane) : Option (Array String) :=
  trackPressesBy (paneLook pane) ev s0

/-- `s` after a pointer motion to the middle of `pane`'s track (as the pointer comes to the slider:
the frame that shows it), settled. -/
def approach (s : State) (pane : Layout.ScrollPane) : State :=
  match slider? s pane with
  | some sl =>
    let b := sl.band
    let s := (update { s with hoverPt := some (b.x + b.w / 2, b.y + b.h / 2) } (.tick 1000)).1
    PixelHitPath.settle s
  | none => s

/-- One scroll bar's checks: the drag and the track presses. -/
def slider (check : Check) (name : String) (s : State) (pane : Layout.ScrollPane) : IO Unit := do
  let s := approach s pane
  match dragSweep s pane with
  | none =>
    let why := s!"drawn: {(PxScroll.sliders s).map (fun sl => repr sl.pane)}"
    check s!"scroll bar {name}: a slider is drawn" false why
  | some bad =>
    check s!"scroll bar {name}: a drag in 1 point steps keeps the thumb under the pointer \
      (within 1 point), never against it" bad.isEmpty s!"{bad.size}: {bad.extract 0 5}"
  match trackPresses s pane with
  | none => pure ()
  | some bad =>
    check s!"scroll bar {name}: a press in the track centres the thumb on it (within 1 point) and \
      holds it for a drag" bad.isEmpty s!"{bad.size}: {bad.extract 0 5}"

/-- The editor on a file of 5,001 lines (the pass's `big5k.lean`). -/
def editorScene : State :=
  PixelHitPath.scene 1440 900 #["/w/big5k.lean"]
    (text := "\n".intercalate ((List.range 5001).map fun i => s!"def v{i} : Nat := {i}"))

/-- The Explorer on a folder of two hundred files. -/
def treeScene : State :=
  let base := PaneScroll.base
  let files := (Array.range 200).map fun i =>
    ({ name := s!"f{i}.lean", path := s!"/w/f{i}.lean", isDir := false } : TreeNode)
  let t := { base.tree with
    root := "/w", cwd := "/w", scroll := 0,
    rootNode := { name := "w", path := "/w", isDir := true, expanded := true,
                  children := some files } }
  PixelHitPath.settle { base with tree := t }

/-- The editor split in two groups, the right one on the 5,001-line file, the left one focused. -/
def splitScene : State :=
  let s := (PixelHitPath.run1 editorScene .splitEditor).focusGroup 0 |>.1
  let buf := editorScene.buf
  PixelHitPath.settle { s with other? := s.other?.map fun g =>
        { g with docs := g.docs.modify g.active fun d => { d with buf } } }

/-- The panel's Build tab on six hundred lines of output, scrolled to its top. -/
def buildScene : State :=
  let lines := (Array.range 600).map fun i => s!"build line {i}"
  let s := PaneScroll.base
  PixelHitPath.settle { s with build := { s.build with visible := true, scroll := some 0,
                                                       data := { lines } },
                               panel := { s.panel with tab := .build } }

/-- Every scroll bar's drag and track checks. -/
def sliders (check : Check) : IO Unit := do
  slider check "editor" editorScene .editor
  slider check "editor, other group" splitScene .editor2
  slider check "Explorer" treeScene .tree
  slider check "infoview" PaneScroll.infoScene .infoview
  slider check "Problems" (PaneScroll.panelScene .problems) .panel
  slider check "Search" (PaneScroll.panelScene .search) .panel
  slider check "Build output" buildScene .panel

/-- The panel list's drawn position in points: its first row and the part of it scrolled out. -/
def listPos (s : State) : Option Nat := do
  let p ← (layout s).px
  let (_, (st, sub), _) := PxScroll.listWindow s p
  return st * VsM.rowH + sub

/-- The item of the panel list's row drawn at height `y` (the list's display rows moved up by its
position, `listPos`). -/
def itemAt (s : State) (y : Nat) : Option Nat := do
  let p ← (layout s).px
  let b := PxPanel.bodyRect p
  let pos ← listPos s
  let d := (y - min y b.y + pos) / VsM.rowH
  if s.panel.tab == .problems then
    if d < s.problems.size then some d else none
  else (PxPanelList.drows s)[d]? >>= PxPanelList.DRow.item?

/-- The list tab's selected item. -/
def selOf (s : State) : Nat := ((s.panel.listPos).map (·.1)).getD 0

/-- A press on a Problems or Search row after the wheel moved the list by part of a row selects the
row drawn under it and leaves the list where it is drawn (VS Code's lists; the trace's `lp` too),
on the row shown in part at the top, a whole row and the row shown in part at the bottom; a key
that selects a row in view keeps the view, one that selects a row out of view reveals it whole. -/
def listPress (check : Check) : IO Unit := do
  for tab in [PanelTab.problems, .search] do
    let s0 := PaneScroll.panelScene tab
    let some p := (layout s0).px | check "list press: geometry" false ""; continue
    let b := PxPanel.bodyRect p
    let x := b.x + 120
    let s1 := PaneScroll.wheel s0 x (b.y + 30)
    let pos1 := listPos s1
    let mut bad : Array String := #[]
    for y in [b.y + 2, b.y + 4 * VsM.rowH, b.y + b.h - 3] do
      let want := itemAt s1 y
      let s2 := ev s1 .press x y
      let s2 := PixelHitPath.settle (update s2 (.mouse (at_ s2 .release x y))).1
      if some (selOf s2) != want || listPos s2 != pos1 ||
          IdeilGui.FrameTrace.paneField s2 != toString (pos1.getD 0 * 100) then
        bad := bad.push s!"y {y}: item {selOf s2} want {want}, at {listPos s2} want {pos1} \
          lp {IdeilGui.FrameTrace.paneField s2}"
    check s!"list press {repr tab}: after a notch a press selects the row drawn and the list stays \
      where it is drawn (lp too)" (bad.isEmpty && pos1 == some 50) s!"{pos1} {bad}"
    -- keys: the panel focused on the second whole row; Down to the next keeps the view, End
    -- reveals the last row whole (the view moves; the row ends at the body's bottom)
    let s2 := ev s1 .press x (b.y + VsM.rowH + 10)
    let s2 := { s2 with focus := .panel }
    let (s3, _) := LeanTests.Support.keys s2 [.down]
    let s3 := PixelHitPath.settle s3
    let (s4, _) := LeanTests.Support.keys s3 [.endKey]
    let s4 := PixelHitPath.settle s4
    let last := if tab == .problems then 79 else 59
    -- the last item's row drawn whole
    let shown := match listPos s4 with
      | some pos =>
        let d := if tab == .problems then some last else
          (PxPanelList.drows s4).findIdx? (· == .item last)
        d.any fun d => d * VsM.rowH ≥ pos && d * VsM.rowH + VsM.rowH ≤ pos + b.h
      | none => false
    check s!"list press {repr tab}: a key to a row in view keeps the view; one to a row out of \
      view reveals it" (listPos s3 == pos1 && selOf s3 == selOf s2 + 1 && selOf s4 == last &&
        shown && listPos s4 != pos1) s!"{listPos s3} {selOf s3} {selOf s2} {selOf s4} {listPos s4}"

/-- A press on the theme designer's list (its longest page) after two wheel notches selects the
row drawn under it and leaves the list where it is drawn (its first row and the part of it), on
the row shown in part at the top, whole rows and the row shown in part at the bottom; a key that
moves the selection still drops the wheel's view. -/
def designerPress (check : Check) : IO Unit := do
  let tabs := ThemeSlot.Tab.all
  let size (j : Nat) : Nat := (ThemeEditor.rows (tabs.getD j .palette)).size
  let i := (List.range tabs.size).foldl (init := 0) fun b j => if size j > size b then j else b
  let s := ThPixel.feedG (ThPixel.openAt 1440 900 .dark2026) [.key (.char (Char.ofNat (49 + i)))]
  let some lb := PxTargets.find? s "theme.list" | check "designer press: theme.list" false ""
  let wheel (s : State) : Event := .mouse (IdeilGui.remapMouse (VM.Hit.Map.of s)
    { kind := .wheelDown, col := 0, row := 0, pt := some (lb.x + 40, lb.y + 40) })
  let s1 := ThPixel.feedG s [wheel s]
  let s1 := ThPixel.feedG s1 [wheel s1]
  let view (s : State) : Nat × Nat :=
    let rg := s.themeRegions
    (ThemeEditor.listTop s rg, ThemeEditor.listSub s rg)
  let h := ThemeEditor.listRowPt s1
  let (t, sub) := view s1
  let mut bad : Array String := #[]
  let mut n := 0
  for y in [lb.y + 2, lb.y + 3 * h + 2, lb.y + lb.h / 2, lb.y + lb.h - 2 * h, lb.y + lb.h - 2] do
    let k := RowScroll.rowAt lb.y h sub y
    let some want := (ThemeEditor.rows (ThDesigner.ted s1).page)[t + k]? >>= ThemeEditor.Row.sel?
      | continue
    n := n + 1
    let s2 := ThPixel.clickPt s1 (lb.x + 60) y
    if (ThDesigner.ted s2).sel != want || view s2 != view s1 then
      bad := bad.push s!"y {y}: row {t + k}, at {view s2} want {view s1}"
  check "designer press: after two notches a press selects the row drawn and the list stays where \
    it is drawn" (bad.isEmpty && n ≥ 3 && sub > 0) s!"{n} presses, sub {sub}: {bad}"
  let (s3, _) := ThDesigner.feed s1 [.key .down]
  check "designer press: a key that moves the selection drops the wheel's view"
    (ThDesigner.ted s3).wheelTop?.isNone ""

/-- A press on the Library page after the wheel scrolled it by part of a row selects the item drawn
under it and leaves the page where it is drawn (its first row and the part of it), on every item row
the page draws, the one shown in part at the bottom too. -/
def libraryPress (check : Check) : IO Unit := do
  let (items, _) ← LeanTests.Library.shipped
  let s := PixelHitPath.run1 (PixelHitPath.scene 1440 900 #["/w/a.lean"]) .libraryOpen
  let s := PixelHitPath.runE s [.app (.libraryScanned
    { items, dir := "/lib", lean := "4.36.0", books := #["reference"] })]
  let some r := PxLibrary.area? s | check "library press: the page in points" false ""
  let view (s : State) : Nat × Nat :=
    let h := (Library.area (layout s)).h
    (Library.top s h, Library.subShown s h)
  -- notches until the page is scrolled by part of a row
  let mut s1 := s
  for _ in [0:4] do
    s1 := PixelHitPath.settle (update s1 (.mouse (at_ s1 .wheelDown (r.x + 100) (r.y + 100)))).1
    if (view s1).2 > 0 then break
  let mut bad : Array String := #[]
  let mut n := 0
  for pl in PxLibrary.placed s1 r do
    let some i := pl.row.item? | continue
    -- a point of the row that is drawn (the top row may start above the page)
    let y := max pl.box.y r.y + 2
    if y ≥ r.y + r.h then continue
    n := n + 1
    let s2 := ev s1 .press (pl.box.x + 4) y
    let s2 := PixelHitPath.settle (update s2 (.mouse (at_ s2 .release (pl.box.x + 4) y))).1
    if Library.selected? s2 != some i || view s2 != view s1 then
      bad := bad.push
        s!"y {y}: item {Library.selected? s2} want {i}, at {view s2} want {view s1}"
  check "library press: after the wheel a press selects the item drawn and the page stays where it \
    is drawn" (bad.isEmpty && n ≥ 3 && (view s1).2 > 0) s!"{n} presses, {view s1}: {bad}"

/-- A pointer event of `kind` at window point (`x`, `y`) as the back end hands it over (the shell
maps it with the frame drawn last). -/
def raw (kind : MouseKind) (x y : Nat) : Mouse :=
  { kind, button := if kind == .wheelDown then .none else .left, col := 0, row := 0,
    pt := some (x, y) }

/-- One batch through the GUI shell's loop on the stub back end (`ViewConsistency.shellStep`). -/
def batch (s : State) (ms : Array Mouse) : IO State := do
  return (← ViewConsistency.shellStep s ms).getD s

/-- A press in the same batch as a wheel event on one surface: with the wheel first, and with the
wheel after the press, the press acts as it does alone (`got`: what it picked) and the wheel moves
the view (`view`) as it does alone. -/
def batchSurface (check : Check) (name : String) (s0 : State) (x y : Nat)
    (got : State → Nat) (view : State → Nat) (viewMoves : Bool := true) : IO Unit := do
  -- the frame drawn: the shell's own geometry
  let s ← batch s0 #[]
  let pressOnly ← batch s #[raw .press x y, raw .release x y]
  let wheelOnly ← batch s #[raw .wheelDown x y]
  let wheelFirst ← batch s #[raw .wheelDown x y, raw .press x y, raw .release x y]
  let wheelAfter ← batch s #[raw .press x y, raw .release x y, raw .wheelDown x y]
  -- the same press on the frame after the wheel picks another row (what the batch must not do)
  let nextFrame ← batch wheelOnly #[raw .press x y, raw .release x y]
  let moved (t : State) : Bool := !viewMoves || view t != view pressOnly
  check s!"batch {name}: a press after a wheel event in its batch acts on the row drawn"
    (got wheelFirst == got pressOnly && got nextFrame != got pressOnly)
    s!"drawn {got pressOnly}, next frame's {got nextFrame}, wheel then press {got wheelFirst}"
  check s!"batch {name}: the wheel of the batch still moves the view, before or after the press"
    (moved wheelFirst && moved wheelAfter && got wheelAfter == got pressOnly &&
      (!viewMoves || view wheelOnly != view s))
    s!"{view s} {view pressOnly} {view wheelFirst} {view wheelAfter} {view wheelOnly}"

/-- The quick pick of the editor's lines: sixty rows that each move the caret to their line. -/
def pickScene : State :=
  let s := PixelHitPath.run1 PaneScroll.base .palette
  match PaneScroll.pickOf s with
  | some q =>
    let items : Array PickItem := (Array.range 60).map fun i =>
      { label := s!"line {i}", action := .jump ⟨i, 0⟩ }
    PixelHitPath.settle { s with overlay := some (.quickPick
          { q with items, filtered := (Array.range 60).map (·, 0), sel := 0, scroll := 0 }) }
  | none => s

/-- A press in the same batch as a wheel event lands on the row drawn under the pointer, on the
editor, the Problems and Search lists, the Explorer and the quick pick. -/
def batches (check : Check) : IO Unit := do
  -- the order: presses before the wheel events held since the last other event; a key keeps its
  -- place, each kind its own order
  let w (n : Nat) : Event := .mouse { raw .wheelDown 0 n with }
  let pr (k : MouseKind) : Event := .mouse (raw k 1 1)
  let key : Event := .key (.char 'a') {}
  let got := pointerFirst #[w 1, key, w 2, pr .press, w 3, pr .release, w 4]
  check "batch order: pointer button events before the wheel events held since the last other event"
    (got == #[w 1, key, pr .press, pr .release, w 2, w 3, w 4] &&
      pointerFirst #[w 1, w 2] == #[w 1, w 2] &&
      pointerFirst #[pr .press, key] == #[pr .press, key])
    s!"{got.size}"
  let s := editorScene
  if let some r := (ViewConsistency.edRect s) then
    batchSurface check "editor" s (r.x + 200) (r.y + 5 * 18 + 9) (·.buf.cur.line) (·.scrollPos)
  for tab in [PanelTab.problems, .search] do
    let s := PaneScroll.panelScene tab
    if let some p := (layout s).px then
      let b := PxPanel.bodyRect p
      batchSurface check (toString (repr tab)) s (b.x + 120) (b.y + 3 * VsM.rowH + 11) selOf
        fun t => (listPos t).getD 0
  let s := treeScene
  if let some p := (layout s).px then
    batchSurface check "Explorer" s (p.sidebar.x + 60) (p.sidebar.y + 140) (·.tree.sel)
      fun t => t.tree.scroll * 100 + t.tree.scrollSub
  let s := pickScene
  if let some g := PxPick.geo? s then
    -- the pick closes on the press: what is checked is the line its row moved the caret to
    batchSurface check "quick pick" s (g.list.x + 40) (g.list.y + 2 * 22 + 11) (·.buf.cur.line)
      (fun _ => 0) (viewMoves := false)

/-- The quick pick scrolled by part of a row: a click lands on the row drawn under the point. The
points are taken from the box (`@pick`), which does not move with the list (a row's own target
moves with it, and a point taken from it before the notch is off by the part of a row): every
point of the list, the rows shown in part at the top and at the bottom included, one and two
notches down. -/
def pickAfterNotch (check : Check) : IO Unit := do
  let s0 := pickScene
  let mut bad : Array String := #[]
  let mut clicks := 0
  for notches in [1, 2] do
    let wheel := (List.range notches).map fun _ => (MouseKind.wheelDown, "pick.row:3")
    let some s1 ← LeanTests.VisibleDefects.mouseAt 1440 900 s0 wheel
      | bad := bad.push "shell"; continue
    let some G := PxPick.geo? s1 | bad := bad.push "no pick"; continue
    let pos := G.q.scroll * 22 + G.q.scrollSub
    let (_, cy) := G.box.centre
    let lo := G.list.y
    -- the list's rows, moved up by the part of a row: the last one shown in part above the list's
    -- bottom edge, where the rows are cut
    let hi := G.list.y + G.list.h
    for y in [lo:hi:2] do
      let dy : Int := Int.ofNat y - cy
      let t := s!"pick by 0 {if dy < 0 then s!"-{dy.natAbs}" else toString dy}"
      let some s2 ← LeanTests.VisibleDefects.mouseAt 1440 900 s1 [(.press, t), (.release, t)]
        | bad := bad.push s!"{notches}: y {y}: shell"; continue
      clicks := clicks + 1
      let want := (y - lo + pos) / 22
      if s2.overlay.isSome || s2.buf.cur.line != want then
        bad := bad.push s!"{notches} notch(es), y {y}: line {s2.buf.cur.line} want {want}"
  check s!"quick pick after a notch: a click at a point of the list (taken from the box) opens the \
    row drawn there ({clicks} clicks)" (bad.isEmpty && clicks > 40) s!"{bad.extract 0 6}"

/-! ### Sliders over a popup, a page or a section -/

/-- `s` after a left-button event of `kind` at (`x`, `y`) through the GUI shell's point pass
(`IdeilGui.pxEvents`, which takes a press, drag and release on a slider over a popup, a page or a
section), the events it leaves applied by the reducer, settled. -/
def ovEv (s : State) (kind : MouseKind) (x y : Nat) : State :=
  let (s, rest) := pxEvents s #[raw kind x y]
  PixelHitPath.settle (rest.foldl (fun s m => (update s (.mouse m)).1) s)

/-- The drawn slider of kind `k` as a `Look`. -/
def overlayLook (k : PxScroll.Overlay) : Look := fun s =>
  ((PxScroll.overlaySliders s).find? (·.kind == k)).map fun sl => (sl.band, sl.thumb)

/-- One overlay slider's checks: the drag and the track presses through the point pass, and a
press on its band taken by the pass (the reducer does not see it). -/
def overlay (check : Check) (name : String) (s : State) (k : PxScroll.Overlay) : IO Unit := do
  match dragSweepBy (overlayLook k) ovEv s with
  | none =>
    let why := s!"drawn: {(PxScroll.overlaySliders s).map (fun sl => repr sl.kind)}"
    check s!"scroll bar {name}: a slider is drawn" false why
  | some bad =>
    check s!"scroll bar {name}: a drag in 1 point steps keeps the thumb under the pointer \
      (within 1 point), never against it" bad.isEmpty s!"{bad.size}: {bad.extract 0 5}"
  match trackPressesBy (overlayLook k) ovEv s with
  | none => pure ()
  | some bad =>
    check s!"scroll bar {name}: a press in the track centres the thumb on it (within 1 point) and \
      holds it for a drag" bad.isEmpty s!"{bad.size}: {bad.extract 0 5}"
  if let some (b, _) := overlayLook k s then
    let (_, rest) := pxEvents s #[raw .press (b.x + b.w / 2) (b.y + b.h - 2)]
    check s!"scroll bar {name}: a press on the band is the slider's, not the surface's"
      rest.isEmpty s!"{rest.size}"

/-- The hover over a docstring of thirty paragraphs, the pointer over its box. -/
def hoverScene : State :=
  let doc := "\n\n".intercalate ((List.range 30).map fun i =>
    s!"Paragraph {i} of the docstring, long enough to take a row of the box.")
  let h := Hover.ofAnswer { signature := "double (n : Nat) : Nat", doc } ⟨0, 4⟩
  let s := PixelHitPath.settle { PaneScroll.base with hover? := some h }
  match PxHover.hoverGeo? s with
  | some hg => PixelHitPath.settle { s with hoverPt := some hg.box.centre }
  | none => s

/-- The Markdown preview of a file of four hundred paragraphs (its slider is the editor's).
It takes `()`, so the program computes it in the check that uses it and not when it starts. -/
def markdownScene (_ : Unit) : State :=
  let s := PixelHitPath.scene 1440 900 #["/w/R.md"]
    (text := "\n\n".intercalate ((List.range 400).map fun i => s!"Paragraph {i} of the file."))
  PixelHitPath.settle (Command.run .mdPreview s).1

/-- The sliders drawn over a section, a page or a popup, and the Markdown preview's (the editor's):
dragged and pressed in points as the panes' are. -/
def overlays (check : Check) : IO Unit := do
  let markdownScene := markdownScene ()
  check "scroll bar Markdown preview: the tab is the preview" markdownScene.cur.kind.isMarkdown
    s!"{markdownScene.message}"
  slider check "Markdown preview" markdownScene .editor
  overlay check "OUTLINE section" OutlineHelpScratch.outlineScene .outline
  overlay check "key reference" (PixelHitPath.run1 PaneScroll.base .help) .help
  overlay check "hover" hoverScene .hover
  overlay check "completion list" PaneScroll.complScene .suggest

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  sliders check
  overlays check
  listPress check
  designerPress check
  libraryPress check
  batches check
  pickAfterNotch check

end ScrollbarPoints
