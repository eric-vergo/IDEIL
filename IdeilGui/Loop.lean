/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.App
import Ideil.UI.KeyMap
import IdeilGui.Render
import IdeilGui.Mouse
import IdeilGui.Menu
import IdeilGui.Keys
import IdeilGui.WebSync
import Ideil.UI.PxChrome
import IdeilGui.Palette
import Ideil.UI.PxFrame
import Ideil.UI.VM.Hit
import Ideil.UI.PxTargets
import Ideil.UI.Draw.Frame
import IdeilGui.Probe
import IdeilGui.FrameTrace
import Ideil.UI.MathView

/-!
# The GUI frame loop

A thin adapter over the terminal's shared loop (`Ideil.UI.App`: `applyEvents`, `runCmds`,
`afterTick`, `tickOnce`): events come from a `Backend` instead of stdin, frames go through
`IdeilGui.Render` instead of ANSI, and the `Platform` is the backend's clipboard, font, panels and
web views.

One iteration (`step`) is one GUI frame: the window system's event poll runs first
(`Backend.gatherInput`), then `readInput` gathers the frame's events (keys, mouse, menu choices,
documents, web events, the close button) and turns pixel positions into cells through the
frame's hit map (`VM.Hit.Map`); `zoomEvents` takes the zoom keys; the shared loop updates the
state and runs the commands and the engine hooks (polled every `pollMs`, 100 ms, the terminal's
tick); `present` draws the frame, or waits in `Backend.idle` when nothing changed. The
close button becomes `Event.closeRequest`, which the reducer treats like Ctrl-Q: a dirty buffer
asks first, and the loop ends only on `Cmd.quit`. The crash-recovery file is the shared loop's
(`App.syncRecovery`, 1 s after the last change, at most 3 s after the first one not copied yet);
only the terminal also has the signal handler (`Raw.setRecovery`), which the GUI never installs.

GUI-only pieces live here: zoom (the zoom keys and View menu items are taken before the reducer
and become `Platform.setFontSize`, then a resize), the window title `name • — IDEiL` (the
terminal keeps `State.title`), the title bar's appearance, the theme's palette, the pointer shape
from the pane under the mouse, the hover point and tooltip timing of the pixel chrome, and the
scripted runs' named targets.

## Main definitions

* `run`: the editor in a window of a backend, until quit.
* `step`, `readInput`, `present`: one frame, its events, its drawing.
* `tickPlan`: whether a tick draws, waits for input or holds a background frame (pure).
* `liveResize`: a frame drawn from inside a window resize.

## Implementation notes

**Threads.** The loop runs on one Lean thread. While a window resize runs inside the event poll
at the start of a step (`Backend.gatherInput`: AppKit's live-resize loop, the zoom animation,
full screen) or inside the idle wait (`Backend.idle`, where AppKit performs a menu item chosen
through Accessibility), that same thread draws live frames (`liveResize`, installed with
`Backend.setLiveHook`): they lay out the state last drawn (`liveShown`) at the new size and keep
nothing but the web views' positions (`liveAfter`); the same step then handles the real resize
event and draws its frame at the new size, repainting everything.

**Pace and idle.** `tickPlan` decides each tick. A frame is drawn only when something changed or
the backend wants one; frames that follow each other are spaced by the display's refresh interval
(the backend's `endFrame`: 120 per second on a 120 Hz display while the view moves). Otherwise no
frame is drawn and the loop waits for input in `Backend.idle`: 16 ms while input is recent, else
`bgIdleMs`. The event that ends the wait is polled at the start of the next step, so it is drawn
in that step's frame, and an event for a native view (a web page's scroll) is dispatched without
a frame. An open web tab does not shorten the wait: the wait runs the main run loop, where
WebKit's work happens, and every event a page sends Lean (`c/ideil_gui_webview.m`) ends it at
once (`ideil_gui_wake`). Frames for background work alone (engine progress) come at most every
`bgFrameMs`.

## References

* `docs/design/live-resize.md`: the live resize.
* `docs/design/view-models.md`: the per-frame hit map.
* `docs/design/mac-bundle.md`: the launch phases `launchTrace` logs.
* `docs/design/frame-pacing.md`: the frame trace (`IdeilGui.FrameTrace`).
* `docs/design/frame-pacing.md`: the display-rate pace and the poll at the step's start.
-/

namespace IdeilGui

open Ideil.Core Ideil.Term Ideil.UI

/-- The default font size in points: VS Code's Menlo 12 (line height 18); zoom moves it in steps
of 1 point. -/
def defaultFontPx : Nat := editorFontPt
/-- The smallest zoomed font size, in points. -/
def minFontPx : Nat := 6
/-- The largest zoomed font size, in points. -/
def maxFontPx : Nat := 40

/-- The font size after zoom command `c` at `px`; `none` for other commands. -/
def zoomPx (c : Command) (px : Nat) : Option Nat :=
  match c with
  | .zoomIn => some (min maxFontPx (px + 1))
  | .zoomOut => some (max minFontPx (px - 1))
  | .zoomReset => some defaultFontPx
  | _ => none

/-- The window title: `name • — IDEiL` (`•` while the active tab is dirty). -/
def guiTitle (s : State) : String :=
  s!"{s.cur.tabName}{if s.doc.dirty then " •" else ""} — IDEiL"

/-- The pointer shape over screen cell (`col`, `row`) (`pt?`: the pointer's window point, for the
pixel status bar): a hand over menus, quick-pick rows, buttons, links and tabs, the I-beam over
text, resize arrows over the pane borders and the panel header. -/
def shapeAt (s : State) (col row : Nat) (pt? : Option (Nat × Nat) := none) : CursorShape :=
  -- An open context menu.
  if (match s.overlay with | some (.contextMenu m) => m.rect.contains col row | _ => false) then
    .pointingHand else
  match s.pickPointer? col row with  -- the quick pick's rows
  | some h => if h then .pointingHand else .default
  | none =>
  -- dialog buttons, [×], popups, find bar buttons
  if let some h := s.overlayPointer? col row then (if h then .pointingHand else .default) else
  -- scrollbar thumbs, gutter marks, ‹ ›, panel header buttons
  if let some h := s.barsPointer? col row then (if h then .pointingHand else .default) else
  if ThemeEditor.clickable s col row then .pointingHand else
  if Welcome.clickable s col row then .pointingHand else  -- the Welcome rows and their ×
  if Library.clickable s col row then .pointingHand else  -- the Library page's buttons
  -- an image tab's toolbar
  if let some btn := s.imagePointer? col row then (if btn then .pointingHand else .default) else
  -- a Markdown preview's toolbar, headings and links
  if let some h := s.mdPointer? col row then (if h then .pointingHand else .default) else
  -- The pane under the cell: the wide border hits, the panel header's resize, the command bar's
  -- targets.
  match s.hitAt col row with
  | some .text | some .findBar => .ibeam
  | some .sidebarBorder | some .infoBorder => .resizeEW
  | some .panelHeader =>
      if (RunChrome.panelButtonAt s (layout s) col).isSome then .pointingHand else .resizeNS
  | some .breadcrumbs => .pointingHand
  -- the status items; with pixel chrome, found by the pointer's point
  | some .status =>
      if (RunChrome.statusHitM s { kind := .drag, col, row, pt := pt? }).isSome then
      .pointingHand else .default
  | some .commandBar => if ((layout s).barHit? col row).isSome then .pointingHand else .default
  | some .tabBar => .pointingHand
  | some .splitBorder => .resizeEW  -- between the two editor groups
  | some .text2 => .ibeam
  | some .tabBar2 | some .breadcrumbs2 => .pointingHand
  | some .infoview =>
      if RunInfoview.clickable s col row || RunChrome.infoClickable s col row then
      .pointingHand else .default
  -- the panel's button row and the scratch rows
  | some .panel =>
      if RunChrome.panelRowButton s col row || s.scratchClickable col row then .pointingHand else
      .default
  -- the outline in the side bar
  | some .sidebar =>
      if (Chrome.outlineRect s (layout s)).contains col row then .pointingHand else .default
  | _ => .default

/-- The backend's side of the shared loop. The reducer's `Cmd.setTitle` (`State.title`, the
terminal's format) is not used: `present` sets `guiTitle`. -/
def platformOf (b : Backend) : Platform where
  setClipboard := b.setClipboard
  getClipboard := b.getClipboard
  setFontSize px := do
    discard <| b.setFontSize px
    return some (← b.size)
  -- The native panel; without dialogs, the reducer's path prompt.
  pickPath k dir := do
    -- there is no native save panel: the export's path is typed in the path prompt
    if !(← b.hasDialogs) || k == .themeExport then return .unsupported
    match ← b.pickPath (k == .folder) dir.toString with
    | some p => return if p.isEmpty then .cancelled else .picked p
    | none => return .cancelled
  -- Web tabs (`front` raises a detached tab's window).
  webTabGo := some fun id v => if v == "front" then b.webViewDetach id "" "" else b.webViewGo id v
  webTabEval := some fun id tag js => b.webViewEval id tag js

/-- Documents sent to the running app, each with `true` for a folder. With no folder open and
none among them, the first file's project (or its folder, `Tree.rootOfDir`) becomes the workspace
first, as for a file picked in the native panel. -/
def openPathsOf (root : System.FilePath) (ps : Array String) :
    IO (Array (System.FilePath × Bool)) := do
  let mut out : Array (System.FilePath × Bool) := #[]
  for p in ps do
    let fp : System.FilePath := p
    if ← fp.pathExists then out := out.push (fp, ← fp.isDir)
  if root.toString.isEmpty && !out.any (·.2) then
    if let some (f, _) := out[0]? then
      out := #[(← Ideil.Project.Tree.rootOfDir (f.parent.getD "/"), true)] ++ out
  return out

/-- The events of a `kind\tid\targ` line of `Backend.webViewPoll`: `key` (an IDEiL key the focused
page left: `IdeilGui.Keys` packing) becomes that key, the rest `AppMsg.webEvent kind id arg`. -/
def webTabEventsOf (l : String) : Array Event :=
  match l.splitOn "\t" with
  | ["key", _, n] => Keys.decodeEvents #[(n.toNat?.getD 0).toUInt32]
  | k :: i :: rest => #[.app (.webEvent k (i.toNat?.getD 0) ("\t".intercalate rest))]
  | _ => #[]

/-- The UI font's width table from the backend (`UiMetrics.faceKeys`), with whether the icons and
the logo are there and whether the drawn file icons are stored (read and stored the first time,
`IdeilGui.FileIconStore.load`). -/
def uiMetricsOf (b : Backend) : IO UiMetrics := do
  let cs := String.ofList UiMetrics.chars.toList
  let mut faces := #[]
  for (size, wt) in UiMetrics.faceKeys do
    faces := faces.push (UiMetrics.faceOf size wt (← b.uiAdvances cs size wt))
  let fileIcons ← if (← FileIconStore.stored.get).1.isEmpty then
      FileIconStore.load b (← b.fileIconsPath) else pure true
  return { faces, icons := ← b.iconsAvailable, logo := ← b.logoPath, fileIcons }

/-- With pixel chrome, `State.pxGeom` follows the window (points), the cell and the DPI scale (the
width table is measured again when the scale changes); a new cell height brings every part-row
position below it at once (`State.normRowSubs`), so the step's events see what the next frame
draws. -/
def pxSync (b : Backend) (sh : Shell) : IO Shell := do
  if !b.pixelChrome then return sh
  let (w, h) ← b.windowPt
  let (cw, ch) := cellOf (← b.fontMetrics)
  let dpi := max 1 (← b.dpiScale)
  let g : PxGeom :=
    { winW := w, winH := h, cellW := cw * 10000 / dpi, cellH := ch * 10000 / dpi, dpi,
      statusH := statusBarPt, titleInset := ← b.titleInset, focused := ← b.windowFocused,
      fontPt := sh.fontPx, monoBase := (← b.monoBase) * 100 / dpi }
  if sh.st.pxGeom == some g then return sh
  let um ←
    if sh.st.pxGeom.map (·.dpi) == some dpi && !sh.st.uiMetrics.faces.isEmpty then
    pure sh.st.uiMetrics else uiMetricsOf b
  let st := { sh.st with pxGeom := some g, uiMetrics := um }
  let st := if sh.st.pxGeom.map (·.cellH) == some g.cellH then st else st.normRowSubs
  return { sh with st, needFrame := true }

/-- A mouse event in window points as the grid cell it stands for in the composed layout (the
frame's hit map `h`, `VM.Hit.Map.cellAt?`; a press in a gap between the cards lands outside the
grid). Events without a point (scripted cells, the terminal) are kept. -/
def remapMouse (h : VM.Hit.Map) (m : Ideil.Term.Mouse) : Ideil.Term.Mouse :=
  match m.pt, h.s.pxGeom with
  | some (x, y), some _ =>
    let strict := m.kind == .press || m.kind == .wheelUp || m.kind == .wheelDown
    match h.cellAt? x y strict with
    | some (c, r) => { m with col := c, row := r, frac := h.frac x c r,
                              nextRow := h.nextRow x y strict }
    | none => { m with col := h.s.cols, row := h.s.rows }
  | _, _ => m

/-- A left press on a pixel action as its event (`VM.Hit.Map.actionAt?`: the tab strips' split
and `…`, the find widget's chevron, the activity bar, the side bar's title actions). -/
def pixelAction (h : VM.Hit.Map) (m : Ideil.Term.Mouse) : Option Event := do
  if m.kind != .press || m.button != .left then none
  let (x, y) ← m.pt
  match ← h.actionAt? x y with
  | .cmd c => return .app (.command c)
  | .rightCell c r => return .mouse { m with button := .right, col := c, row := r }
  | .pressCell c r => return .mouse { m with col := c, row := r }
  | .pressPt a b => return .mouse (remapMouse h { m with pt := some (a, b) })

/-- Set when a scripted right press that `legacyCell` shifted opened the overlay now open (a
context menu at that cell): the overlay's cells are shifted too while it stays open. -/
initialize legacyAnchor : IO.Ref Bool ← IO.mkRef false

/-- A scripted cell (no point, no target) names a cell of the older cell layout, which had no tab
strip with one document: with the strip always shown (`LayoutPrefs.tabsAlways`) the editor
column's rows under it are one lower, so such a cell moves down one row (the scripts and the cell
tests that pin them stay valid). -/
def legacyCell (st : State) (m : Ideil.Term.Mouse) (anchoredShifted : Bool := false) :
    Ideil.Term.Mouse :=
  if st.pxGeom.isNone || m.pt.isSome || !m.target.isEmpty then m else
  -- an overlay a shifted press opened (a context menu at that cell) is one row lower too; other
  -- overlays (the pick under the bar, dialogs) and modes keep their own cells
  if st.overlay.isSome || st.mode != .normal then
    if anchoredShifted then { m with row := m.row + 1 } else m else
  let l := layout st
  let legacy := layout { st with pxGeom := none }
  if !legacy.tabBar.isEmpty || l.tabBar.isEmpty then m else
  let x0 := l.tabBar.x
  let x1 := l.tabBar.x + l.tabBar.w
  let y0 := l.tabBar.y
  let y1 := legacy.gutter.y + legacy.gutter.h
  if x0 ≤ m.col && m.col < x1 && y0 ≤ m.row && m.row < y1 then { m with row := m.row + 1 } else m

/-- A scripted target with an offset, `<name> by <dx> <dy>` (`IdeilGui.Script`: `mouse drag
@sash:sidebar by 56 0`), as the name and the offset in points from its centre; a target without
one has offset `(0, 0)`. -/
def targetOffset (t : String) : String × Int × Int :=
  match t.splitOn " by " with
  | [n, d] =>
    match (d.splitOn " ").map fun s => match s.toList with
        | '-' :: ds => (String.ofList ds).toNat?.map fun k => -(k : Int)
        | _ => s.toNat?.map Int.ofNat with
    | [some dx, some dy] => (n, dx, dy)
    | _ => (t, 0, 0)
  | _ => (t, 0, 0)

/-- Scripted mouse events at a named target (`Mouse.target`, `PxTargets`) get the target's centre
(moved by the target's offset, `targetOffset`) as their point and the cell it stands for; the names
not found are returned (their events dropped). Motion to a target also moves `hoverPt`. The hit map
of `st` is built on the first named target. -/
def resolveTargets (st : State) (evs : Array Event) (anchoredShifted : Bool := false) :
    Array Event × Array String :=
  let h := Thunk.mk fun _ => VM.Hit.Map.of st
  evs.foldl (init := (#[], #[])) fun (out, bad) e =>
    match e with
    | .mouse m =>
      if m.target.isEmpty then (out.push (.mouse (legacyCell st m anchoredShifted)), bad) else
      let (name, dx, dy) := targetOffset m.target
      match h.get.find? name with
      | some r =>
        let (cx, cy) := r.centre
        let pt := ((cx + dx).toNat, (cy + dy).toNat)
        let m := remapMouse h.get { m with pt := some pt }
        (out.push ((pixelAction h.get m).getD (.mouse m)), bad)
      -- a release whose target went with the press (a tab's close button) is dropped
      | none => if m.kind == .release then (out, bad) else (out, bad.push m.target)
    | _ => (out.push e, bad)

/-- The pointer events the GUI shell handles in points (the tab strip's scrollbar thumb, the
sliders over a popup, a page or a section, the search tree's twisties, the hover's scroll range,
the toasts' close buttons): taken from the events, their effect on the state. -/
def pxEvents (st : State) (ms : Array Ideil.Term.Mouse) : State × Array Ideil.Term.Mouse :=
  let (st, ms) := PxTabs.thumbEvents st ms
  let (st, ms) := PxScroll.overlayEvents st ms
  let (st, ms) := PxPanelList.twistieEvents st ms
  let (st, ms) := PxHover.wheelEvents st ms
  PxDialog.toastEvents st ms

/-- The GUI shell's point pass as one step (`pxEvents`), the one the shell runs and the stub tests
drive: the whole state it returns, the events it leaves for the reducer, and whether it changed
anything (it took an event, or its state is not the very state it was given: each step hands back
the state it got when an event is not its own), which asks for a frame. The shell keeps the whole
returned state, so whatever field a step changes reaches the reducer and the frame: there is no
list of fields to keep up to date. -/
def pxPass (st : State) (ms : Array Ideil.Term.Mouse) : State × Array Ideil.Term.Mouse × Bool :=
  let (st', ms') := pxEvents st ms
  (st', ms', ms'.size != ms.size || !Ideil.Core.samePtr st st')

/-- Scripted mouse events at `@text:<s>` (a cell showing `s` in the last frame:
`Probe.findText?`) or `@chrome:<s>` (a pixel chrome label: `Probe.findChrome?`) get that cell and,
with pixel chrome, its point (so `legacyCell` does not shift it); not found: the target is kept,
and `resolveTargets` reports it. -/
def textTargets (st : State) (evs : Array Event) : IO (Array Event) := do
  if !(evs.any fun e => match e with
      | .mouse m => m.target.startsWith "text:" || m.target.startsWith "chrome:"
      | _ => false) then
    return evs
  let some scr ← Probe.lastScreen.get | return evs
  let h := VM.Hit.Map.of st
  return evs.map fun e => match e with
    | .mouse m =>
      if m.target.startsWith "text:" then
        -- `text:<s>@<target>`: only cells whose point lies in that named target (e.g.
        -- `@tile:infoview`)
        let within (r : PxRect) (cr : Nat × Nat) : Bool := match h.l.px with
          | some (p : PxLayout) =>
              let (x, y) := p.cellPt h.tiles cr.1 cr.2; r.contains (x + 1) (y + 1)
          | none => true
        let (t, inside) : String × Option (Nat × Nat → Bool) :=
          match ((m.target.drop 5).toString.splitOn "@") with
          | [t, n] => (t, (h.find? n).map within)
          | _ => ((m.target.drop 5).toString, none)
        match Probe.findText? scr t (inside.getD fun _ => true) with
        | some (c, r) =>
          let pt := h.l.px.map fun (p : PxLayout) =>
            let (x, y) := p.cellPt h.tiles c r
            (x + p.geom.cellW / 200, y + p.geom.cellH / 200)
          .mouse { m with target := "", col := c, row := r, pt }
        | none => e
      else if m.target.startsWith "chrome:" then
        match Probe.findChrome? scr (m.target.drop 7).toString with
        | some (x, y) => .mouse (remapMouse h { m with target := "", pt := some (x, y) })
        | none => e
      else e
    | _ => e

/-- One frame's events: a resize when the cell grid changed, keys, mouse (pixel positions as
cells, pixel actions as their commands, scripted targets resolved), menu-bar choices, documents
sent to the app, web tab events, the close button; and the shell's own updates (the geometry, the
hover point and its fades, rendered formulas). Pointer motion reaches the reducer once per new
cell (`Mouse.dedupMotion`). -/
def readInput (b : Backend) (sh : Shell) : IO (Shell × Array Event) := do
  let sh ← pxSync b sh  -- first: the grid follows from the geometry
  -- With pixel chrome the grid is the one the point layout derives from the window's points.
  let (cols, rows) ← match sh.st.pxGeom with
    | some g => pure (PxFrame.gridFor sh.st g)
    | none => b.size
  let mut evs : Array Event := #[]
  if cols != sh.st.cols || rows != sh.st.rows then evs := evs.push (.resize cols rows)
  let (ms, lastMotion) := IdeilGui.Mouse.dedupMotion sh.lastMotion (← b.pollMouse)
  -- The tab strip's scrollbar thumb, dragged in points, and the toasts' close buttons: their
  -- events never reach the reducer.
  let (st1, ms, moved) := if sh.st.pxGeom.isSome then pxPass sh.st ms else (sh.st, ms, false)
  let sh := { sh with st := st1, needFrame := sh.needFrame || moved }
  -- The points as cells, a press on a pixel action (the tab strips' split / more) as its
  -- command: one hit map for the frame's pointer events.
  let (actEvs, ms) := if ms.isEmpty then (#[], ms) else
    let h := VM.Hit.Map.of sh.st
    (ms.map (remapMouse h)).foldl (init := (#[], #[])) fun (a, k) m =>
      match pixelAction h m with | some e => (a.push e, k) | none => (a, k.push m)
  -- Undo what the dead key Alt-` leaves pending (`Keys.undoDeadGrave`).
  let (deadGraveAt, keys) := Keys.undoDeadGrave sh.deadGraveAt (← IO.monoMsNow) (← b.pollInput)
  -- Scripted `@name` steps; cell steps (`legacyCell`): a shifted right press that opened a menu
  -- keeps shifting the menu's cells while it is open.
  if sh.st.overlay.isNone then legacyAnchor.set false
  let anch ← legacyAnchor.get
  -- A scripted `@tab:<name>` off the scrolled strip is scrolled into view first.
  let sh := { sh with st := keys.foldl (init := sh.st) fun st (e : Ideil.Term.Event) => match e with
    | .mouse m => if m.target.startsWith "tab" then st.revealTabTarget m.target else st
    | _ => st }
  let keys ← textTargets sh.st keys  -- `@text:` / `@chrome:`
  let (keys, named) := resolveTargets sh.st keys anch
  -- A scripted press / drag / release at `@tabs.thumb` (points) drags the thumb too.
  let (st2, keys, moved2) := if sh.st.pxGeom.isNone then (sh.st, keys, false) else
    keys.foldl (init := (sh.st, #[], false)) fun (st, out, mv) e => match e with
      | .mouse m => if m.pt.isNone then (st, out.push e, mv) else
        let (st', kept, mv') := pxPass st #[m]
        (st', out ++ kept.map Event.mouse, mv || mv')
      | e => (st, out.push e, mv)
  let sh := { sh with st := st2, needFrame := sh.needFrame || moved2 }
  if sh.st.overlay.isNone && keys.any (fun e => match e with
      | .mouse m => m.kind == .press && m.button == .right && m.pt.isNone && m.target.isEmpty &&
          (legacyCell sh.st m).row != m.row
      | _ => false) then legacyAnchor.set true
  -- a script naming a target the frame does not have fails (gui-drive then reports its exit code)
  if let some n := named[0]? then throw (IO.userError s!"ideil-gui script: no target '{n}'")
  -- The pointer for the pixel chrome's hover states (a frame only when the chrome changes); a
  -- scripted move to a target moves it too, and it stays when the backend has none.
  let movedTo := keys.foldl (init := none) fun a e => match e with
    -- A scripted press / release at a point hovers there first, as a real pointer does: the
    -- pixel widgets act on the hovered item.
    | .mouse m =>
        if m.pt.isSome && (!m.target.isEmpty || m.kind == .press || m.kind == .release) then
        m.pt else a
    | _ => a
  let sh ← if sh.st.pxGeom.isNone then pure sh else do
    -- The window moved away from under a still pointer: no hover.
    let left ← b.pointerLeft
    let known ← b.pointerPt
    let pt := if left && movedTo.isNone then none else
      (movedTo.orElse fun _ => none) <|> known <|> sh.st.hoverPt
    -- The scripted point becomes the backend's last known one, which otherwise would put the
    -- hover back at an older real pointer point in the next frame (a foreground run).
    if movedTo.isSome then b.setPointerPt movedTo
    if pt == sh.st.hoverPt then pure sh else
    -- A move restarts the tooltips' hover delay.
    let st' := { sh.st with hoverPt := pt, hoverSince := sh.st.nowMs, tooltipShown := false }
    -- A scrollbar slider no longer shown starts fading out.
    let now := sh.st.nowMs
    let shownNow := PxScroll.shownPanes st'
    let gone := (PxScroll.shownPanes sh.st).filter (!shownNow.contains ·)
    let st' :=
      { st' with sliderFades :=
          (st'.sliderFades.filter fun (q, _) => !shownNow.contains q && !gone.contains q) ++
          gone.map (·, now) }
    -- The tab strip's scrollbar fades out too.
    let st' := match PxTabs.barShown sh.st, PxTabs.barShown st' with
      | some k, none => { st' with tabBarFade? := some (k, now) }
      | _, some _ => { st' with tabBarFade? := none }
      | _, _ => st'
    pure { sh with st := st', needFrame := sh.needFrame || PxChrome.ops st' != PxChrome.ops sh.st }
  evs := evs ++ keys ++ ms.map Event.mouse ++ actEvs
  -- A key or a press hides the tooltip until the pointer moves again (as VS Code's hovers do).
  let active := (keys ++ ms.map Event.mouse ++ actEvs).any fun e => match e with
    | .mouse m => m.kind == .press | .key .. => true | .app _ => true | _ => false
  let sh :=
    if active && sh.st.pxGeom.isSome then
      { sh with
        st := { sh.st with hoverSince := sh.st.nowMs + 1_000_000_000, tooltipShown := true } }
    else sh
  -- Menu-bar choices, as `AppMsg.command` (the reducer closes modes first); a choice taken from
  -- its key equivalent comes back as that key (`Menu.eventOf`).
  evs := evs ++ (← b.pollMenu).filterMap Menu.eventOf
  -- Documents sent to the running app (`open -a IDEiL x`).
  let opened ← b.pollOpen
  if !opened.isEmpty then
    let ps ← openPathsOf sh.st.tree.root opened
    if !ps.isEmpty then evs := evs.push (.app (.openPaths ps))
  evs := evs ++ (← b.webViewPoll).flatMap webTabEventsOf
  if ← b.shouldClose then evs := evs.push .closeRequest
  return ({ sh with lastMotion, deadGraveAt }, evs)

/-- Whether `th` is a light theme: its editor (active tab) background is bright. -/
def themeIsLight (th : Theme) : Bool :=
  match th.tabActiveBg with
  | .rgb r g b => r.toNat * 299 + g.toNat * 587 + b.toNat * 114 > 128000
  | .std 7 | .bright 7 => true
  | _ => false

/-- The shortest time between two frames drawn for background work alone (2 Hz), once no input
came for `bgQuietMs`, in ms. -/
def bgFrameMs : Nat := 500
/-- The longest idle wait once input is not recent (the engine poll's cadence then), in ms. -/
def bgIdleMs : Nat := 200
/-- How long without input before frames for background work alone are spaced by `bgFrameMs`, in
ms. -/
def bgQuietMs : Nat := 300

/-- What `present` does in a tick (`tickPlan`). -/
inductive Tick where
  /-- Draw the frame now. -/
  | draw
  /-- Nothing to draw: wait up to `ms` for input (`Backend.idle`); the next step polls it. -/
  | idle (ms : Nat)
  /-- A frame that only background work wants, held back: wait up to `ms` (input ends the wait
  early), then draw it. -/
  | hold (ms : Nat)
deriving BEq, Repr

/-- What `tickPlan` decides from. -/
structure TickIn where
  /-- Something drawn changed (`Shell.needFrame`). -/
  needFrame : Bool
  /-- A timed change is due: a stacked toast expired, or the pointer rested for the tooltip. -/
  due : Bool := false
  /-- A frame was drawn before (`Shell.prev`); the first frame is always drawn. -/
  drawn : Bool := true
  /-- The backend wants a frame (`Backend.frameWanted`: fallback glyphs pending, a script). -/
  wanted : Bool := false
  /-- A scrollbar slider or the tab strip's scrollbar is fading out, or a smooth scroll eases. -/
  fading : Bool := false
  /-- An engine answer changed what the infoview shows (`Shell.answerFrame`): it answers the user's
  move, so it is drawn at once. -/
  answer : Bool := false
  /-- The last frame left work that only a drawn frame finishes (`Shell.framePending`: a formula's
  mask filled in the background); the screen comparison cannot see it. -/
  pending : Bool := false
  /-- The time now, in ms of the monotonic clock. -/
  now : Nat
  /-- Short idle waits until then (`Shell.activeUntil`, 500 ms after the last drawn frame). -/
  activeUntil : Nat := 0
  /-- The last input's time (`Shell.inputAt`). -/
  inputAt : Nat := 0
  /-- The last drawn frame's time (`Shell.frameAt`). -/
  frameAt : Nat := 0

/-- The pacing decision of one tick, pure. No frame when nothing changed, nothing is due and the
backend wants none: the loop then waits for input, 16 ms while input is recent (in the last
second, and a frame drawn in the last 500 ms), else `bgIdleMs`. A frame that only background work
wants (no input for `bgQuietMs`, nothing fading or due, no engine answer that changed the goals)
is held until `bgFrameMs` after the last one. Otherwise the frame is drawn now; frames that
follow each other are spaced by the display's refresh interval in the backend
(`Backend.endFrame`), so a moving view draws at the display's rate and a still one draws
nothing. -/
def tickPlan (i : TickIn) : Tick :=
  if !i.needFrame && !i.due && i.drawn && !i.wanted then
    .idle (if i.now < i.activeUntil && i.now < i.inputAt + 1000 then 16 else bgIdleMs)
  else if i.drawn && !i.due && !i.wanted && !i.fading && !i.answer &&
      i.now ≥ i.inputAt + bgQuietMs && i.now < i.frameAt + bgFrameMs then
    .hold (i.frameAt + bgFrameMs - i.now)
  else .draw

/-- The pacing flags of `i` that ask for a frame, for the frame trace's `why` field. -/
def traceFlags (i : TickIn) : Array String :=
  #[("first", !i.drawn), ("due", i.due), ("fade", i.fading), ("want", i.wanted),
    ("answer", i.answer)].filterMap fun (n, b) => if b then some n else none

/-- Whether a frame `i` asked for comes from background work alone, so that it may be left
undrawn when its screen is the one shown (`sameScreen`: the cells, the chrome and pixel ops, the
images, the tiles, the cursor, the web views and the formulas' count). A frame was drawn before,
nothing is due, fading, wanted by the backend, answering a move or pending (work only a drawn frame
finishes: a background mask is stored by the frame that draws it), and no input came for
`bgQuietMs`. Every other producer of a later frame either changes the state the screen is made from
(so an unchanged screen is a frame with nothing new) or forgets the shown frame (`Shell.prev`: a
resize, a zoom, a native dialog, a web view's change), which is always drawn. -/
def sameShown (i : TickIn) : Bool :=
  i.drawn && !i.due && !i.wanted && !i.fading && !i.answer && !i.pending &&
    i.now ≥ i.inputAt + bgQuietMs

/-- The frame of `st` as `present` draws it: the window's frame (`Draw.frame`: the cells, with
pixel chrome the composed window with the theme designer's preview embedded, and the tooltip once
the pointer rested). -/
def screenOf (st : State) (l : Layout := layout st) : Screen := Draw.frame st l

/-- The shell last drawn, while the step's event poll or the idle wait runs (a live frame lays it
out again). -/
initialize liveShown : IO.Ref (Option Shell) ← IO.mkRef none
/-- Whether the next step polls the window system's events: after a drawn frame, a held background
frame or an idle wait that an event ended. An idle wait that timed out saw an empty queue, so the
step after it skips the poll (an idle editor makes no extra trip to the main thread); an event
that comes after the timeout ends the next wait at once. -/
initialize pollDue : IO.Ref Bool ← IO.mkRef true
/-- Set by a live frame: the web views as it left them (the loop's next frame starts from them and
repaints everything). -/
initialize liveAfter : IO.Ref (Option WebSync) ← IO.mkRef none

/-- Draws the frame when `tickPlan` says so: something changed (`needFrame`, as in the
terminal), a timed change is due (a toast expiring, the tooltip delay) or the backend wants one
(the stub, a running script); unchanged cells are not redrawn. Before the frame: the title, the
appearance, the palette and the pointer shape, when they changed. Otherwise no frame at all, and
`Backend.idle` waits for input (a web page's events end the wait early); what woke it is polled
by the next step's `gatherInput` and drawn in that step's frame if it changed anything. -/
def present (b : Backend) (sh : Shell) : IO Shell := do
  let now ← IO.monoMsNow
  -- A stacked toast that expired takes one frame (checked every tick, no frame otherwise).
  let expired := sh.st.pxGeom.isSome && PxDialog.toastExpired sh.st sh.st.nowMs
  -- The pointer rested for the tooltip delay: one frame (the tooltip, if a control is there).
  let expired := expired || (sh.st.pxGeom.isSome && sh.st.hoverPt.isSome && !sh.st.tooltipShown &&
    sh.st.nowMs ≥ sh.st.hoverSince + PxTargets.tooltipDelay)
  let plan0 : TickIn :=
    { needFrame := sh.needFrame, due := expired, drawn := sh.prev.isSome,
      wanted := ← b.frameWanted, fading := !sh.st.sliderFades.isEmpty || sh.st.tabBarFade?.isSome ||
        sh.st.smooth.active, answer := sh.answerFrame, pending := sh.framePending,
      now, activeUntil := sh.activeUntil, inputAt := sh.inputAt, frameAt := sh.frameAt }
  let plan := tickPlan plan0
  match plan with
  | .idle ms | .hold ms =>
    -- The short idle waits only while input is recent: a frame drawn for background work alone,
    -- or an open web tab, does not keep the loop at 60 wakeups a second (the wait itself serves
    -- WebKit's run loop, and a page's events wake it). A held background frame (the engine's
    -- progress at 2 Hz; its messages are still applied as they come) stays wanted.
    -- The wait runs the run loop, where AppKit performs a menu item chosen through
    -- Accessibility and animates a zoom: a resize there draws the shown state live, as in the poll.
    if sh.prev.isSome then liveShown.set (some sh)
    let woke ← b.idle ms
    liveShown.set none
    FrameTrace.noteWake woke ms  -- the frame trace's wake time
    pollDue.set (woke || (← liveAfter.get).isSome || plan matches .hold _)
    return sh
  | .draw => pollDue.set true
  let mut sh := { sh with activeUntil := now + 500, frameAt := now, answerFrame := false }
  -- With pixel chrome: the tab strips' scroll as shown (the active tab revealed from there), the
  -- panes' sizes in points,
  if sh.st.pxGeom.isSome then sh := { sh with st := sh.st.syncTabScroll.syncPanePts }
  -- and the stacked toasts.
  if sh.st.pxGeom.isSome then sh := { sh with st := PxDialog.noteMessage sh.st }
  let t := Ideil.Term.Screen.safeText (guiTitle sh.st)  -- a file name's markers
  if t != sh.shownTitle then
    b.setTitle t
    sh := { sh with shownTitle := t }
  -- The title bar follows the theme (Light+ gets the light title bar).
  let light := themeIsLight sh.st.theme
  if sh.shownLight != some light then
    b.setAppearance light
    Probe.lastAppearance.set (some light)
    sh := { sh with shownLight := some light }
  -- The backend's palette (clear colour, cursor, default colours, ANSI) from the theme.
  let pal := Palette.ofTheme sh.st.theme
  if sh.shownPalette != pal then
    b.setPalette pal
    sh := { sh with shownPalette := pal }
  -- the frame's hit map (its layout and named targets serve the whole frame)
  let h := VM.Hit.Map.of sh.st
  let ptr ← match sh.st.pxGeom, ← b.pointerPt with  -- with pixel chrome, the cell under the point
    | some _, some (x, y) => pure ((h.cellAt? x y true).getD (sh.st.cols, sh.st.rows) |> some)
    | _, _ => b.pointer
  if let some (c, r) := ptr then
    let shape := shapeAt sh.st c r (← b.pointerPt)
    if shape.code.toNat != sh.pointerShape then
      b.setCursorShape shape
      sh := { sh with pointerShape := shape.code.toNat }
  let mut scr := screenOf sh.st h.l  -- the same frame a live frame draws
  -- formulas with characters KaTeX's faces lack: their advances measured in the font that draws
  -- them, the formulas laid out again before the frame (once per character)
  let wants := sh.st.texWants scr
  if !wants.isEmpty then
    let got ← wants.mapM fun (f, c) => return ((f, c), ← b.glyphAdvance (TexMath.faceOf f) c)
    sh := { sh with st := (sh.st.texMeasured got).prepareFrame }
    scr := screenOf sh.st h.l
  if sh.st.pxGeom.isSome && sh.st.nowMs ≥ sh.st.hoverSince + PxTargets.tooltipDelay then
    sh := { sh with st := { sh.st with tooltipShown := true } }
  if let some g := sh.st.pxGeom then
    if ← b.wantsTargets then b.setTargets h.lines  -- only while a driver reads them
    b.setTitleNoDrag (PxTitle.noDrag sh.st h.l)  -- the unified title bar's controls
    -- the grid of this window and its extras (not the state's: a resize may still be on its way)
    let (fc, fr) := PxFrame.gridFor sh.st g
    b.setGrid fc fr (g.winW - min g.winW (fc * g.cellW / 100))
      (g.winH - min g.winH (fr * g.cellH / 100))
  let tl ← FrameTrace.stamp  -- (the frame trace: the Lean side's end)
  -- a frame that background work alone asked for and that would show what is shown already (an
  -- engine update the hidden status bar would have shown) is not drawn: no swap, no frame
  let same := sameShown plan0 && sh.prev.any (sameScreen · scr)
  -- a mask not filled yet (a large one fills in the background) asks for another frame
  let later ← if same then pure false else frame b sh.prev scr
  unless same do FrameTrace.emitMain sh.st h.l tl (traceFlags plan0)
  -- what a script's `expect` / `probe` steps read (the test build only: `Probe.wanted`)
  if ← Probe.wanted then Probe.record sh.st scr
  -- The native web views follow the frame, with holes where the pixel overlays are.
  let webSync ←
    webSync b sh.st scr sh.webSync
      (if sh.st.pxGeom.isSome then (PxFrame.webRect sh.st · h.l) else fun _ => none)
      ((PxChrome.overlayRects sh.st h.l).flatMap fun r => #[r.x, r.y, r.w, r.h])
      sh.st.overlay.isSome
  -- Frames while a slider fades out; none once every fade has ended.
  let now := sh.st.nowMs
  let fading := sh.st.sliderFades.any fun (_, t0) => now < t0 + Ideil.UI.PxIcons.sliderFadeMs
  let st := if fading || sh.st.sliderFades.isEmpty then sh.st else { sh.st with sliderFades := #[] }
  -- And while the tab strip's scrollbar fades out.
  let tabFading := st.tabBarFade?.any fun (_, t0) => now < t0 + Ideil.UI.PxIcons.sliderFadeMs
  let st := if tabFading || st.tabBarFade?.isNone then st else { st with tabBarFade? := none }
  let fading := fading || tabFading
  -- And while a smooth scroll eases (`Ideil.UI.RunSmooth`; the next tick moves it on).
  let fading := fading || st.smooth.active
  return { sh with st, prev := some scr, needFrame := fading || later, framePending := later,
                   webSync }

/-- A frame drawn from inside a window resize (AppKit's live-resize loop, the zoom animation, full
screen, a display with another scale), while the loop waits in the step's event poll
(`Backend.gatherInput`, `Backend.setLiveHook`). The shown state `sh` is laid out at the window's
new size as the resize event will lay it out (`pxSync`, `gridFor`, the reducer's pure
`closeMenu.resize`, `prepareFrame`; the theme designer's preview composed again at its new size,
`ThemePreview.kick`'s live step) and drawn whole, ending in `drawOnly`; no input is read, the
reducer, the commands and the engine do not run, and nothing is kept but the web views' positions
(`liveAfter`): the same step, once the poll returns, handles the real resize. -/
def liveResize (b : Backend) (sh : Shell) : IO Shell := do
  let t0 ← FrameTrace.liveStamp
  let sh ← pxSync b sh
  let (cols, rows) ← match sh.st.pxGeom with
    | some g => pure (PxFrame.gridFor sh.st g)
    | none => b.size
  let st :=
    if cols != sh.st.cols || rows != sh.st.rows then (sh.st.closeMenu.resize cols rows) else sh.st
  let st := st.prepareFrame
  let st := if st.pxGeom.isSome then PxDialog.noteMessage st.syncTabScroll.syncPanePts else st
  -- the theme designer's preview at the new size (its probes wait for the next step)
  let st := (ThemePreview.kick st (live := true)).1
  let l := layout st
  let scr := screenOf st l
  let tl ← FrameTrace.liveStamp
  let _ ← frame b none scr (live := true)
  FrameTrace.emitLive st l t0 tl
  let ws ←
    webSync b st scr sh.webSync (if st.pxGeom.isSome then (PxFrame.webRect st ·) else fun _ => none)
    ((PxChrome.overlayRects st).flatMap fun r => #[r.x, r.y, r.w, r.h]) st.overlay.isSome
  liveAfter.set (some ws)
  return { sh with st, prev := some scr, webSync := ws }

/-- Take the zoom keys out of `evs` (the GUI owns its font): each one reloads the font
(`Platform.setFontSize`) and becomes `.app (.fontChanged cols rows)` plus the resize. -/
def zoomEvents (pf : Platform) (sh : Shell) (evs : Array Event) : IO (Shell × Array Event) := do
  let mut sh := sh
  let mut out : Array Event := #[]
  for e in evs do
    -- View > Zoom In / Out / Reset from the menu bar too; keys through the macOS GUI key map,
    -- where Control-minus is Go Back.
    let cmd? := match e with
      | .app (.command c) => some c
      | _ => KeyMap.lookup sh.st.focus e (KeyMap.macGui true)
    -- In an image tab the zoom keys go to the reducer, which zooms the image.
    match (if sh.st.cur.kind.isImage then none else cmd?).bind (zoomPx · sh.fontPx) with
    | none => out := out.push e
    | some px =>
      if px == sh.fontPx then continue
      if let some (c, r) ← pf.setFontSize px then
        -- With pixel chrome the panes keep their sizes in points (`syncPanePts`).
        sh :=
          { (if sh.st.pxGeom.isSome then sh else zoomPanes sh px) with fontPx := px, prev := none }
        out := out ++ #[.app (.fontChanged c r), .resize c r]
  return (sh, out)

/-- `present`; with `IDEIL_GUI_TRACE=1` each drawn frame logs `frame <µs>` on stderr (the Lean
side of a frame: composition and the backend calls). -/
def presentTraced (b : Backend) (sh : Shell) : IO Shell := do
  let t0 ← IO.monoNanosNow
  let sh' ← present b sh
  if sh'.frameAt != sh.frameAt then
    if (← IO.getEnv "IDEIL_GUI_TRACE") == some "1" then
      IO.eprintln s!"frame {((← IO.monoNanosNow) - t0) / 1000}"
  return sh'

/-- The time of the last read of the system's appearance (`appearanceEvents`). -/
initialize appearAt : IO.Ref Nat ← IO.mkRef 0

/-- How often the system's appearance is read while the theme follows it, in ms. -/
def appearMs : Nat := 500

/-- While the theme follows the macOS appearance, the system's appearance (`Backend.systemLight`),
read at most every `appearMs` (the idle wait wakes at least as often): a change, or the first
read, joins the step's events as `AppMsg.appearance`, which applies the matching theme
(`State.followSystem`). Nothing is read while following is off. -/
def appearanceEvents (b : Backend) (sh : Shell) (evs : Array Event) : IO (Array Event) := do
  if !sh.st.themeFollow.on then return evs
  let now ← IO.monoMsNow
  if now < (← appearAt.get) + appearMs then return evs
  appearAt.set now
  match ← b.systemLight with
  | some light =>
    return if sh.st.sysLight? == some light then evs else evs.push (.app (.appearance light))
  | none => return evs

/-- One frame: size, events (zoom keys taken), update, hooks, draw. `none` when the user
quits. -/
def step (b : Backend) (hooks : Hooks) (sh : Shell) (pollMs : Nat := 100) : IO (Option Shell) := do
  let pf := platformOf b
  -- The event poll first, so the input that woke the idle wait is read and drawn in this step;
  -- a window resize inside it draws the shown state live (`liveResize`).
  if ← pollDue.get then
    if sh.prev.isSome then liveShown.set (some sh)
    b.gatherInput
    liveShown.set none  -- (the state stays unshared for this step's update)
  -- (the frame trace's step start: after the poll, so live frames are not this frame's work)
  let t0 ← FrameTrace.stamp
  -- After live frames the canvas and the web views are as they left them: repaint from there.
  let sh := match ← liveAfter.modifyGet (·, none) with
    | some ws => { sh with prev := none, needFrame := true, webSync := ws }
    | none => sh
  -- A restored session's window size, once.
  let sh ← match sh.st.windowWant with
    | some (w, h) => do b.setWindowPt w h; pure { sh with st := { sh.st with windowWant := none } }
    | none => pure sh
  let (sh, evs) ← readInput b sh
  FrameTrace.noteStep t0 evs
  -- the time of the last input, for the idle waits
  let sh ← if evs.isEmpty then pure sh else do pure { sh with inputAt := ← IO.monoMsNow }
  let (sh, evs) ← zoomEvents pf sh evs
  let evs ← appearanceEvents b sh evs
  tickOnce hooks pf (fun _ => pure evs) (presentTraced b) pollMs sh

/-- With `IDEIL_GUI_TRACE=1`, a launch phase on stderr as `gui-launch <monotonic ms> <phase>`, so
the time to the menu bar splits into its parts. -/
def launchTrace (phase : String) : IO Unit := do
  if (← IO.getEnv "IDEIL_GUI_TRACE") == some "1" then
    IO.eprintln s!"gui-launch {← IO.monoMsNow} {phase}"

/-- The code points the editor's glyph atlas holds before a file is drawn (`Backend.warmGlyphs`):
printable ASCII and the symbols Lean source uses most, so the first frame of the first file does not
rasterise them one by one. -/
def warmGlyphSet : String := Id.run do
  let mut s := ""
  for c in [0x21:0x7f] do s := s.push (Char.ofNat c)
  return s ++ "→←↔∀∃λ·×∘≤≥≠⟨⟩⊢∧∨¬ℕℤℚℝℂ∑∏∫∈∉⊆⊂∪∩∅↦⁻¹₀₁₂ₙ²αβγδεζηθικμνξπρστφχψω\
    ΓΔΘΛΣΦΨΩ∞≃≅∣ᶜ⦃⦄…⋯▸⁅⁆‹›«»‖ₖₘᵢ𝓝⊤⊥∂√⊓⊔⨆⨅≪≫⇑↑∠"

/-- Frames until quit; after the first frame the editor's common glyphs are rasterised
(`warmGlyphSet`). -/
def loop (b : Backend) (hooks : Hooks) (sh : Shell) : IO Unit := do
  let mut sh := sh
  let mut first := true
  repeat
    match ← step b hooks sh with
    | some sh' =>
      sh := sh'
      if first then
        launchTrace "first frame"; first := false
        b.warmGlyphs warmGlyphSet
        launchTrace "glyphs warmed"
    | none => break

/-- Run the editor on `paths` (one tab each, the first active; `root?` a folder argument) in a
window of `b` of `cols × rows` cells (0: 100 × 32), until the user quits; the exit code. -/
def run (b : Backend) (paths : Array System.FilePath) (hooks : Hooks := {})
    (startMsg : String := "")
    (cols rows cellW cellH : Nat := 0) (root? : Option System.FilePath := none) : IO UInt32 := do
  launchTrace "run"
  let st ← initialState paths startMsg 0 0 root?
  launchTrace "state"
  let cols := if cols == 0 then 100 else cols
  let rows := if rows == 0 then 32 else rows
  b.init cols rows (if cellW == 0 then 10 else cellW) (if cellH == 0 then 20 else cellH)
    (guiTitle st)
  launchTrace "window"
  FrameTrace.clockLine
  b.buildMenu Menu.encode
  launchTrace "menu"
  let (cols, rows) ← b.size
  -- The GUI starts with the file tree shown (the terminal with it hidden) unless the session or
  -- the UI config says otherwise; `isGui` picks GUI key names for the palette and hints and shows
  -- the GUI-only commands.
  let st :=
    { st with cols, rows, isGui := true, prefs :=
      { st.prefs with sidebar :=
        (st.sessionSaved.bind (·.sidebar)).getD (st.configSaved.sidebar.getD true) } }
  -- The command bar (`IDEIL_COMMAND_BAR=off` drops it) and the chrome rows.
  let st :=
    (st.withBar (← IO.getEnv "IDEIL_COMMAND_BAR")).ensureVisible
  let st := (st.withChrome (← IO.getEnv "IDEIL_CHROME")).ensureVisible
  -- Test hooks (the test build only, `Ideil.Rt.TestHooks`): a web tab's test URL, other sites in
  -- the tab instead of the browser, a local docs site.
  let testUrl := (← Ideil.Rt.TestHooks.get .webTestUrl).getD ""
  let st := { st with web := { st.web with testUrl } }
  let ext := (← Ideil.Rt.TestHooks.get .webExternal) == some "tab"
  let st := { st with web := { st.web with externalInTab := ext } }
  let st := { st with docsBase := (← Ideil.Rt.TestHooks.get .docsBase).getD "" }
  -- The theme: Dark 2026 (`dark2026`) unless `IDEIL_THEME` or `theme.conf` names another.
  let st := st.initTheme {}
  -- formulas LeAnTeX lays out, in KaTeX's fonts
  let fonts ← b.mathFonts
  if !fonts.isEmpty then
    for (face, file) in TexMath.faces do b.glyphFace face (fonts ++ "/" ++ file)
  hooks.onOpen st
  launchTrace "open"
  -- Frames during a window resize: the shell `present` is drawing, laid out at the new size.
  b.setLiveHook do
    if let some sh ← liveShown.get then
      try discard <| liveResize b sh catch _ => pure ()
  Ideil.Rt.Signal.install  -- SIGTERM / SIGHUP / SIGINT: an orderly quit (`Loop.signalQuit`)
  try
    loop b hooks { st, recentOn := true, shownTitle := guiTitle st }
  finally
    b.shutdown
    try hooks.onQuit catch _ => pure ()
  return 0

end IdeilGui
