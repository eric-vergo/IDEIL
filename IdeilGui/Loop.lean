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
import IdeilGui.WebSync  -- round 5 B8
import Ideil.UI.PxChrome  -- round 5 V1
import IdeilGui.Palette  -- round 5 V2
import Ideil.UI.PxFrame  -- round 5 V3
import Ideil.UI.VM.Hit
import Ideil.UI.PxTargets
import IdeilGui.Probe  -- WP5-T1b
import Ideil.UI.MathView  -- round 6 M2

/-!
# GUI main loop

A thin adapter over the terminal's shared loop (`Ideil.UI.App`: `applyEvents`,
`runCmds`, `afterTick`, `tickOnce`): events come from a `Backend` instead of stdin,
frames go through `IdeilGui.Render` instead of ANSI, and the `Platform` is the
backend's clipboard and title.

One iteration is one GUI frame (the backend paces it, 60 fps for raylib); the
engine hooks are polled every `pollMs` (100 ms, the terminal's tick) so the
bridge sees the same cadence as in the terminal. The close button becomes
`Event.closeRequest`, which the reducer treats like Ctrl-Q: a dirty buffer asks
first, and the loop ends only on `Cmd.quit`. The crash-recovery file is the shared
loop's (`App.syncRecovery`, 2 s after the last dirty edit); only the terminal also has the
signal handler (`Raw.setRecovery`), which the GUI never installs.

WP2-P8 adds three GUI-only pieces here: zoom (Ctrl-= / Ctrl-- / Ctrl-0 are taken before
the reducer and become `Platform.setFontSize`, then a resize), the window title
`name • — IDEiL` (set whenever the active tab or its dirty flag changes; the terminal keeps
`State.title`), and the pointer shape from the pane under the mouse.
-/

namespace IdeilGui

open Ideil.Core Ideil.Term Ideil.UI

/-- Font sizes (points): the default, and the zoom range. -/
-- round 5 V1: VS Code's Menlo 12 (line height 18), zoom in steps of 1 point
def defaultFontPx : Nat := editorFontPt
def minFontPx : Nat := 6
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

/-- The pointer shape over a screen cell: I-beam over text, resize over the pane borders, a
hand over the tab bar, (U11) over the infoview's toggle and message rows and (U2) over a
context menu. -/
def shapeAt (s : State) (col row : Nat) (pt? : Option (Nat × Nat) := none) : CursorShape :=
  -- WP3-U2: a hand over an open context menu
  if (match s.overlay with | some (.contextMenu m) => m.rect.contains col row | _ => false) then
    .pointingHand else
  match s.pickPointer? col row with  -- WP4-P1: a hand over the quick pick's rows
  | some h => if h then .pointingHand else .default
  | none =>
  -- round 4 M1: dialog buttons, [×], popups, find bar buttons
  if let some h := s.m1Pointer? col row then (if h then .pointingHand else .default) else
  -- round 4 M2: scrollbar thumbs, gutter marks, ‹ ›, panel header buttons
  if let some h := s.m2Pointer? col row then (if h then .pointingHand else .default) else
  if ThemeEditor.clickable s col row then .pointingHand else  -- WP3-U10b
  if Welcome.clickable s col row then .pointingHand else  -- WP4-W1: rows and their ×
  -- round 4 C3
  if let some btn := s.imagePointer? col row then (if btn then .pointingHand else .default) else
  -- round 4 C2
  if let some h := s.mdPointer? col row then (if h then .pointingHand else .default) else
  -- WP3-U9: the wide border hits, the panel header's resize, the command bar's targets
  match s.hitAt col row with
  | some .text | some .findBar => .ibeam
  | some .sidebarBorder | some .infoBorder => .resizeEW
  | some .panelHeader =>
      if (RunChrome.panelButtonAt s (layout s) col).isSome then .pointingHand else .resizeNS
  | some .breadcrumbs => .pointingHand  -- WP3-U8
  -- WP3-U8; V1: points
  | some .status =>
      if (RunChrome.statusHitM s { kind := .drag, col, row, pt := pt? }).isSome then
      .pointingHand else .default
  | some .commandBar => if ((layout s).barHit? col row).isSome then .pointingHand else .default
  | some .tabBar => .pointingHand
  | some .splitBorder => .resizeEW  -- round 4 C4: the split editor
  | some .text2 => .ibeam
  | some .tabBar2 | some .breadcrumbs2 => .pointingHand
  | some .infoview =>
      if RunInfoview.clickable s col row || RunChrome.infoClickable s col row then
      .pointingHand else .default
  -- round 4 B1: the button row; B6: scratch rows
  | some .panel =>
      if RunChrome.panelRowButton s col row || s.scratchClickable col row then .pointingHand else
      .default
  -- WP3-U8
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
  -- WP4-W1: the native panel; no dialogs → the reducer's path prompt
  pickPath k dir := do
    if !(← b.hasDialogs) then return .unsupported
    match ← b.pickPath (k == .folder) dir.toString with
    | some p => return if p.isEmpty then .cancelled else .picked p
    | none => return .cancelled
  -- round 5 B8: web tabs (`front` raises a detached tab's window)
  webTabGo := some fun id v => if v == "front" then b.webViewDetach id "" "" else b.webViewGo id v
  webTabEval := some fun id tag js => b.webViewEval id tag js  -- round 5 B9

/-- F-1 (QA7-101): documents sent to the running app, each with `true` for a folder. With no
folder open and none among them, the first file's project (or its folder, `Tree.rootOfDir`)
becomes the workspace first, as for a file picked in the native panel. -/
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

/-- Round 5 B8: a `kind\tid\targ` line of `Backend.webViewPoll`: `key` (an IDEiL key the focused
page left: `IdeilGui.Keys` packing) becomes that key, the rest `AppMsg.webEvent kind id arg`. -/
def webTabEventsOf (l : String) : Array Event :=
  match l.splitOn "\t" with
  | ["key", _, n] => Keys.decodeEvents #[(n.toNat?.getD 0).toUInt32]
  | k :: i :: rest => #[.app (.webEvent k (i.toNat?.getD 0) ("\t".intercalate rest))]
  | _ => #[]

/-- Round 5 V1: the UI font's width table from the backend (`UiMetrics.faceKeys`). -/
def uiMetricsOf (b : Backend) : IO UiMetrics := do
  let cs := String.ofList UiMetrics.chars.toList
  let mut faces := #[]
  for (size, wt) in UiMetrics.faceKeys do
    faces := faces.push (UiMetrics.faceOf size wt (← b.uiAdvances cs size wt))
  return { faces, icons := ← b.iconsAvailable, logo := ← b.logoPath }  -- round 6 A1b: the logo

/-- Round 5 V1: with pixel chrome, `State.pxGeom` follows the window (points), the cell and the DPI
scale (the width table is measured again when the scale changes). -/
def pxSync (b : Backend) (sh : Shell) : IO Shell := do
  if !b.pixelChrome then return sh
  let (w, h) ← b.windowPt
  let (cw, ch) := cellOf (← b.fontMetrics)
  let dpi := max 1 (← b.dpiScale)
  let g : PxGeom :=
    { winW := w, winH := h, cellW := cw * 10000 / dpi, cellH := ch * 10000 / dpi, dpi,
      statusH := statusBarPt, titleInset := ← b.titleInset, focused := ← b.windowFocused,
      fontPt := sh.fontPx }
  if sh.st.pxGeom == some g then return sh
  let um ←
    if sh.st.pxGeom.map (·.dpi) == some dpi && !sh.st.uiMetrics.faces.isEmpty then
    pure sh.st.uiMetrics else uiMetricsOf b
  return { sh with st := { sh.st with pxGeom := some g, uiMetrics := um }, needFrame := true }

/-- Round 5 V3: a mouse event in window points as the grid cell it stands for in the composed
layout (the frame's hit map `h`, `VM.Hit.Map.cellAt?`; a press in a gap between the cards lands
outside the grid). Events without a point (scripted cells, the terminal) are kept. -/
def remapMouse (h : VM.Hit.Map) (m : Ideil.Term.Mouse) : Ideil.Term.Mouse :=
  match m.pt, h.s.pxGeom with
  | some (x, y), some _ =>
    match h.cellAt? x y (m.kind == .press || m.kind == .wheelUp || m.kind == .wheelDown) with
    | some (c, r) => { m with col := c, row := r, frac := h.frac x c r }
    | none => { m with col := h.s.cols, row := h.s.rows }
  | _, _ => m

/-- Round 5 V3: a left press on a pixel action as its event (`VM.Hit.Map.actionAt?`: the tab strips'
split and `…`, the find widget's chevron, the activity bar, the side bar's title actions). -/
def pixelAction (h : VM.Hit.Map) (m : Ideil.Term.Mouse) : Option Event := do
  if m.kind != .press || m.button != .left then none
  let (x, y) ← m.pt
  match ← h.actionAt? x y with
  | .cmd c => return .app (.command c)
  | .rightCell c r => return .mouse { m with button := .right, col := c, row := r }
  | .pressCell c r => return .mouse { m with col := c, row := r }
  | .pressPt a b => return .mouse (remapMouse h { m with pt := some (a, b) })

/-- Round 5 V3: a shifted scripted right press opened the open overlay (`legacyCell`). -/
initialize legacyAnchor : IO.Ref Bool ← IO.mkRef false

/-- Round 5 V3: a scripted cell (no point, no target) names a cell of the round-4 layout, which had no
tab strip with one document: with the strip always shown (`LayoutPrefs.tabsAlways`) the editor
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

/-- Round 5 V3: scripted mouse events at a named target (`Mouse.target`, `PxTargets`) get the
target's centre as their point and the cell it stands for; the names not found are returned (their
events dropped). Motion to a target also moves `hoverPt`. The hit map of `st` is built on the first
named target. -/
def resolveTargets (st : State) (evs : Array Event) (anchoredShifted : Bool := false) :
    Array Event × Array String :=
  let h := Thunk.mk fun _ => VM.Hit.Map.of st
  evs.foldl (init := (#[], #[])) fun (out, bad) e =>
    match e with
    | .mouse m =>
      if m.target.isEmpty then (out.push (.mouse (legacyCell st m anchoredShifted)), bad) else
      match h.get.find? m.target with
      | some r =>
        let m := remapMouse h.get { m with pt := some r.centre }
        (out.push ((pixelAction h.get m).getD (.mouse m)), bad)
      -- WP5-T1b: a release whose target went with the press (a tab's close button) is dropped
      | none => if m.kind == .release then (out, bad) else (out, bad.push m.target)
    | _ => (out.push e, bad)

/-- Round 5 V6: the pointer events the GUI shell handles in points (the tab strip's scrollbar thumb,
the toasts' close buttons): taken from the events, their effect on the state. -/
def pxEvents (st : State) (ms : Array Ideil.Term.Mouse) : State × Array Ideil.Term.Mouse :=
  let (st, ms) := PxTabs.thumbEvents st ms
  let (st, ms) := PxPanelList.twistieEvents st ms  -- round 5 V7: the search tree's twisties
  PxDialog.toastEvents st ms

/-- Round 5 V6: `pxEvents` changed nothing drawn. -/
def pxSame (a b : State) : Bool :=
  a.tabThumbDrag? == b.tabThumbDrag? && a.tabScrollPx? == b.tabScrollPx? &&
  (a.other?.map (·.tabScrollPx?)) == (b.other?.map (·.tabScrollPx?)) && a.message == b.message &&
  a.toastStack.size == b.toastStack.size && a.listCollapsed == b.listCollapsed &&
  a.panel.searchScroll == b.panel.searchScroll && a.panel.refScroll == b.panel.refScroll
-- WP5-T1b begin
/-- WP5-T1b: scripted mouse events at `@text:<s>` (a cell showing `s` in the last frame: `Probe.findText?`)
or `@chrome:<s>` (a pixel chrome label: `Probe.findChrome?`) get that cell and, with pixel chrome, its
point (so the cell is not shifted as a round-4 cell); not found: the target is kept, and
`resolveTargets` reports it. -/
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
        -- `text:<s>@<target>`: only cells whose point lies in that named target (e.g. `@tile:infoview`)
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
-- WP5-T1b end

/-- One frame's events: a resize when the cell grid changed, keys, mouse, menu-bar commands, close
button.
Pointer motion reaches the reducer once per new cell (`Mouse.dedupMotion`, QA5-01). -/
def readInput (b : Backend) (sh : Shell) : IO (Shell × Array Event) := do
  let sh ← pxSync b sh  -- round 5 V1 (V3: first, the grid follows from it)
  -- round 5 V3: with pixel chrome the grid is the one the composed layout fits in the window
  let (cols, rows) ← match sh.st.pxGeom with
    | some g =>
      match ← b.scriptGrid with
      | some (c, r, w, h) =>
          pure (if g.winW == w && g.winH == h then (c, r) else PxFrame.fitGrid sh.st g)
      | none => pure (PxFrame.fitGrid sh.st g)
    | none => b.size
  let mut evs : Array Event := #[]
  if cols != sh.st.cols || rows != sh.st.rows then evs := evs.push (.resize cols rows)
  let (ms, lastMotion) := IdeilGui.Mouse.dedupMotion sh.lastMotion (← b.pollMouse)
  -- round 5 V6: the tab strip's scrollbar thumb, dragged in points (its events never reach the reducer)
  -- round 5 V6: and the toasts' close buttons
  let (st1, ms) := if sh.st.pxGeom.isSome then pxEvents sh.st ms else (sh.st, ms)
  let sh := if pxSame st1 sh.st then sh else { sh with st := st1, needFrame := true }
  -- round 5 V3: the points as cells, a press on a pixel action (the tab strips' split / more) as its
  -- command: one hit map for the frame's pointer events
  let (actEvs, ms) := if ms.isEmpty then (#[], ms) else
    let h := VM.Hit.Map.of sh.st
    (ms.map (remapMouse h)).foldl (init := (#[], #[])) fun (a, k) m =>
      match pixelAction h m with | some e => (a.push e, k) | none => (a, k.push m)
  -- F-2 (QA6-206): undo the dead key Alt-` leaves pending (`Keys.undoDeadGrave`)
  let (deadGraveAt, keys) := Keys.undoDeadGrave sh.deadGraveAt (← IO.monoMsNow) (← b.pollInput)
  -- round 5 V3: scripted `@name` steps; round-4 cells (`legacyCell`): a shifted right press that
  -- opened a menu keeps shifting the menu's cells while it is open
  if sh.st.overlay.isNone then legacyAnchor.set false
  let anch ← legacyAnchor.get
  -- round 5 V5: a scripted `@tab:<name>` off the scrolled strip is scrolled into view first
  let sh := { sh with st := keys.foldl (init := sh.st) fun st (e : Ideil.Term.Event) => match e with
    | .mouse m => if m.target.startsWith "tab" then st.revealTabTarget m.target else st
    | _ => st }
  let keys ← textTargets sh.st keys  -- WP5-T1b: `@text:` / `@chrome:`
  let (keys, named) := resolveTargets sh.st keys anch
  -- round 5 V6: a scripted press / drag / release at `@tabs.thumb` (points) drags the thumb too
  let (st2, keys) := if sh.st.pxGeom.isNone then (sh.st, keys) else
    keys.foldl (init := (sh.st, #[])) fun (st, out) e => match e with
      | .mouse m => if m.pt.isNone then (st, out.push e) else
        let (st', kept) := pxEvents st #[m]
        (st', out ++ kept.map Event.mouse)
      | e => (st, out.push e)
  let sh := if pxSame st2 sh.st then sh else { sh with st := st2, needFrame := true }
  if sh.st.overlay.isNone && keys.any (fun e => match e with
      | .mouse m => m.kind == .press && m.button == .right && m.pt.isNone && m.target.isEmpty &&
          (legacyCell sh.st m).row != m.row
      | _ => false) then legacyAnchor.set true
  -- a script naming a target the frame does not have fails (gui-drive then reports its exit code)
  if let some n := named[0]? then throw (IO.userError s!"ideil-gui script: no target '{n}'")
  -- round 5 V3: the pointer for the pixel chrome's hover states (a frame only when the chrome
  -- changes); a scripted move to a target moves it too, and it stays when the backend has none
  let movedTo := keys.foldl (init := none) fun a e => match e with
    -- WP5-T1b (T5-02): a scripted press / release at a point hovers there first, as a real pointer
    -- does (the pixel widgets read the hover point: a press without it was lost on the panel's pills)
    | .mouse m =>
        if m.pt.isSome && (!m.target.isEmpty || m.kind == .press || m.kind == .release) then
        m.pt else a
    | _ => a
  let sh ← if sh.st.pxGeom.isNone then pure sh else do
    -- round 5 R (V-4): the window moved away from under a still pointer: no hover any more
    let left ← b.pointerLeft
    let known ← b.pointerPt
    let pt := if left && movedTo.isNone then none else
      (movedTo.orElse fun _ => none) <|> known <|> sh.st.hoverPt
    if pt == sh.st.hoverPt then pure sh else
    -- round 5 V6: a move restarts the tooltips' hover delay
    let st' := { sh.st with hoverPt := pt, hoverSince := sh.st.nowMs, tooltipShown := false }
    -- round 5 V5 (VIS-025): a slider no longer shown starts fading out
    let now := sh.st.nowMs
    let shownNow := PxScroll.shownPanes st'
    let gone := (PxScroll.shownPanes sh.st).filter (!shownNow.contains ·)
    let st' :=
      { st' with sliderFades :=
          (st'.sliderFades.filter fun (q, _) => !shownNow.contains q && !gone.contains q) ++
          gone.map (·, now) }
    -- round 5 V6: the tab strip's scrollbar fades out too
    let st' := match PxTabs.barShown sh.st, PxTabs.barShown st' with
      | some k, none => { st' with tabBarFade? := some (k, now) }
      | _, some _ => { st' with tabBarFade? := none }
      | _, _ => st'
    pure { sh with st := st', needFrame := sh.needFrame || PxChrome.ops st' != PxChrome.ops sh.st }
  evs := evs ++ keys ++ ms.map Event.mouse ++ actEvs
  -- round 5 V6: a key or a press hides the tooltip until the pointer moves again (VS Code's hovers)
  let active := (keys ++ ms.map Event.mouse ++ actEvs).any fun e => match e with
    | .mouse m => m.kind == .press | .key .. => true | .app _ => true | _ => false
  let sh :=
    if active && sh.st.pxGeom.isSome then
    { sh with st :=
      { sh.st with hoverSince := sh.st.nowMs + 1_000_000_000, tooltipShown := true } } else sh
  -- WP3-U3: menu-bar choices, as `AppMsg.command` (the reducer closes modes first)
  -- F-1: a choice taken from its key equivalent comes back as that key (`Menu.eventOf`)
  evs := evs ++ (← b.pollMenu).filterMap Menu.eventOf
  -- F-1 (QA7-101): `open -a IDEiL x` while running
  let opened ← b.pollOpen
  if !opened.isEmpty then
    let ps ← openPathsOf sh.st.tree.root opened
    if !ps.isEmpty then evs := evs.push (.app (.openPaths ps))
  evs := evs ++ (← b.webViewPoll).flatMap webTabEventsOf  -- round 5 B8: web tabs
  if ← b.shouldClose then evs := evs.push .closeRequest
  let rs ← b.mathPoll  -- round 6 M2: rendered formulas (a frame lays them out)
  let sh := if rs.isEmpty then sh else { sh with st := sh.st.mathResults rs, needFrame := true }
  return ({ sh with lastMotion, deadGraveAt }, evs)

/-- F (QA6-112): a light theme: the editor (active tab) background is bright. -/
def themeIsLight (th : Theme) : Bool :=
  match th.tabActiveBg with
  | .rgb r g b => r.toNat * 299 + g.toNat * 587 + b.toNat * 114 > 128000
  | .std 7 | .bright 7 => true
  | _ => false

/-- F-3 (QA8-318): background-only frames at most every `bgFrameMs` (A3: 500 ms, 2 Hz; was 200),
once no input came for 300 ms. -/
def bgFrameMs : Nat := 500
/-- The longest idle wait once input is not recent (the engine poll's cadence then; 200 ms). -/
def bgIdleMs : Nat := 200
def bgQuietMs : Nat := 300

-- A4 begin
/-- Round 6 A4: the frame of `st` as `present` draws it: the cells, with pixel chrome the composed
window (tiles, cards, chrome at their points) and the tooltip once the pointer rested. -/
def screenOf (st : State) (l : Layout := layout st) : Screen :=
  let scr := render st st.cols st.rows
  -- round 5 V1, V3: the composed frame (tiles, cards, pixel chrome, everything at its points)
  let scr := if st.pxGeom.isSome then PxFrame.screen st scr l else scr
  -- round 5 V6: the tooltip over everything, once the pointer rested
  if st.pxGeom.isSome && st.nowMs ≥ st.hoverSince + PxTargets.tooltipDelay then
    { scr with chrome := scr.chrome ++ PxTargets.tooltipOps st l } else scr

/-- Round 6 A4: the shell whose frame `present` is drawing (a live frame lays it out again). -/
initialize liveShown : IO.Ref (Option Shell) ← IO.mkRef none
/-- Round 6 A4: set by a live frame: the web views as it left them (the loop's next frame starts
from them and repaints everything). -/
initialize liveAfter : IO.Ref (Option WebSync) ← IO.mkRef none
-- A4 end

/-- A frame is presented when something changed (`needFrame`, as in the terminal) or the backend
wants one (the stub, a running script); unchanged cells are not redrawn. Before the frame: the
title and the pointer shape, when they changed. F-2 (QA6-207): otherwise no frame at all, and
`Backend.idle` waits for input (100 ms at most, the engine poll; 16 ms for half a second after a
frame, for terminal output and engine answers); input that arrives makes the next tick a frame,
whose `endFrame` gathers it (raylib). -/
def present (b : Backend) (sh : Shell) : IO Shell := do
  let now ← IO.monoMsNow
  -- round 5 V6: a stacked toast that expired takes one frame (a check per tick, no frame otherwise)
  let expired := sh.st.pxGeom.isSome && PxDialog.toastExpired sh.st sh.st.nowMs
  -- round 5 V6: the pointer rested for the tooltip delay: one frame (the tooltip, if a control is there)
  let expired := expired || (sh.st.pxGeom.isSome && sh.st.hoverPt.isSome && !sh.st.tooltipShown &&
    sh.st.nowMs ≥ sh.st.hoverSince + PxTargets.tooltipDelay)
  if !sh.needFrame && !expired && sh.prev.isSome && !(← b.frameWanted) then
    -- F-3 (QA8-318): the short waits only while input is recent (a frame drawn for background
    -- work alone no longer keeps the loop at 60 wakeups a second)
    -- B8: WebKit's run loop
    let woke ←
      b.idle (if (now < sh.activeUntil && now < sh.inputAt + 1000) || !sh.st.webTabs.isEmpty then
      16 else bgIdleMs)
    return if woke then { sh with needFrame := true } else sh
  -- F-3 (QA8-318): a frame wanted only by background work (no input for `bgQuietMs`, no fade
  -- running) waits until `bgFrameMs` after the last one: the engine's progress shows at 5 Hz, its
  -- messages are still applied as they come
  if sh.prev.isSome && !expired && now ≥ sh.inputAt + bgQuietMs && now < sh.frameAt + bgFrameMs &&
      sh.st.sliderFades.isEmpty && sh.st.tabBarFade?.isNone && !(← b.frameWanted) then
    let _ ← b.idle (sh.frameAt + bgFrameMs - now)  -- input wakes it at once
    return sh
  let mut sh := { sh with activeUntil := now + 500, frameAt := now }
  -- round 5 V5: the pixel tab strips' scroll as shown (the active tab revealed from there)
  -- V5: VIS-046
  if sh.st.pxGeom.isSome then sh := { sh with st := sh.st.syncTabScroll.syncPanePts }
  -- round 5 V6: stacked toasts
  if sh.st.pxGeom.isSome then sh := { sh with st := PxDialog.noteMessage sh.st }
  let t := guiTitle sh.st
  if t != sh.shownTitle then
    b.setTitle t
    sh := { sh with shownTitle := t }
  -- F (QA6-112): the title bar follows the theme (Light+ gets the light title bar)
  let light := themeIsLight sh.st.theme
  if sh.shownLight != some light then
    b.setAppearance light
    sh := { sh with shownLight := some light }
  -- round 5 V2: the backend's palette (clear colour, cursor, default colours, ANSI) from the theme
  let pal := Palette.ofTheme sh.st.theme
  if sh.shownPalette != pal then
    b.setPalette pal
    sh := { sh with shownPalette := pal }
  -- the frame's hit map (its layout and named targets serve the whole frame)
  let h := VM.Hit.Map.of sh.st
  let ptr ← match sh.st.pxGeom, ← b.pointerPt with  -- round 5 V3: the cell under the point
    | some _, some (x, y) => pure ((h.cellAt? x y true).getD (sh.st.cols, sh.st.rows) |> some)
    | _, _ => b.pointer
  if let some (c, r) := ptr then
    let shape := shapeAt sh.st c r (← b.pointerPt)  -- round 5 V1
    if shape.code.toNat != sh.pointerShape then
      b.setCursorShape shape
      sh := { sh with pointerShape := shape.code.toNat }
  let scr := screenOf sh.st h.l  -- round 6 A4: shared with the live frame
  if sh.st.pxGeom.isSome && sh.st.nowMs ≥ sh.st.hoverSince + PxTargets.tooltipDelay then sh :=
    { sh with st := { sh.st with tooltipShown := true } }
  if let some g := sh.st.pxGeom then
    b.setTargets h.lines
    b.setTitleNoDrag (PxTitle.noDrag sh.st h.l)  -- round 5 V4: the unified title bar
    -- the extras of the grid this window fits (not the state's: a resize may still be on its way)
    let (fc, fr) := PxFrame.fitGrid sh.st g
    b.setGridExtra (g.winW - min g.winW (fc * g.cellW / 100)) (g.winH -
        min g.winH (fr * g.cellH / 100))
  -- round 6 A4: a resize inside `endFrame` draws this state at the new size
  liveShown.set (some sh)
  frame b sh.prev scr
  liveShown.set none  -- (not held past the frame: the state stays unshared for the next update)
  Probe.record sh.st scr  -- WP5-T1b: what a script's `expect` / `probe` steps read
  let webSync ←
    webSync b sh.st scr sh.webSync (if sh.st.pxGeom.isSome then (PxFrame.webRect sh.st · h.l) else
    fun _ => none)
    -- round 5 V4: holes for the overlays  -- round 5 B8: the native web views follow
    ((PxChrome.overlayRects sh.st h.l).flatMap fun r => #[r.x, r.y, r.w, r.h]) sh.st.overlay.isSome
  -- round 5 V5 (VIS-025): frames while a slider fades out; none once every fade has ended
  let now := sh.st.nowMs
  let fading := sh.st.sliderFades.any fun (_, t0) => now < t0 + Ideil.UI.PxIcons.sliderFadeMs
  let st := if fading || sh.st.sliderFades.isEmpty then sh.st else { sh.st with sliderFades := #[] }
  -- round 5 V6: and while the tab strip's scrollbar fades out
  let tabFading := st.tabBarFade?.any fun (_, t0) => now < t0 + Ideil.UI.PxIcons.sliderFadeMs
  let st := if tabFading || st.tabBarFade?.isNone then st else { st with tabBarFade? := none }
  let fading := fading || tabFading
  return { sh with st, prev := some scr, needFrame := fading, webSync }

-- A4 begin
/-- Round 6 A4 (QA8-308, docs/decisions/WP6-A4-resize.md): a frame drawn from inside a window resize
(AppKit's live-resize loop, the zoom animation, full screen, a display with another scale), while the
loop's own frame waits in `endFrame` (`Backend.setLiveHook`). The shown state `sh` is laid out at the
window's new size as the resize event will lay it out (`pxSync`, `fitGrid`, the reducer's pure
`closeMenu.resize`, `prepareFrame`) and drawn whole, ending in `drawOnly`; no input is read, the reducer,
the commands and the engine do not run, and nothing is kept but the web views' positions (`liveAfter`):
the loop's next frame handles the real resize. -/
def liveResize (b : Backend) (sh : Shell) : IO Shell := do
  let sh ← pxSync b sh
  let (cols, rows) ← match sh.st.pxGeom with
    | some g => pure (PxFrame.fitGrid sh.st g)
    | none => b.size
  let st :=
    if cols != sh.st.cols || rows != sh.st.rows then (sh.st.closeMenu.resize cols rows) else sh.st
  let st := st.prepareFrame
  let st := if st.pxGeom.isSome then PxDialog.noteMessage st.syncTabScroll.syncPanePts else st
  let scr := screenOf st
  frame b none scr (live := true)
  let ws ←
    webSync b st scr sh.webSync (if st.pxGeom.isSome then (PxFrame.webRect st ·) else fun _ => none)
    ((PxChrome.overlayRects st).flatMap fun r => #[r.x, r.y, r.w, r.h]) st.overlay.isSome
  liveAfter.set (some ws)
  return { sh with st, prev := some scr, webSync := ws }
-- A4 end

/-- Take the zoom keys out of `evs` (the GUI owns its font): each one reloads the font
(`Platform.setFontSize`) and becomes `.app (.fontChanged cols rows)` plus the resize. -/
def zoomEvents (pf : Platform) (sh : Shell) (evs : Array Event) : IO (Shell × Array Event) := do
  let mut sh := sh
  let mut out : Array Event := #[]
  for e in evs do
    -- WP3-U3: View > Zoom In/Out/Reset from the menu bar too
    -- F-2: Control-minus is Go Back
    let cmd? := match e with
      | .app (.command c) => some c
      | _ => KeyMap.lookup sh.st.focus e (KeyMap.macGui true)
    -- C3: image zoom
    match (if sh.st.cur.kind.isImage then none else cmd?).bind (zoomPx · sh.fontPx) with
    | none => out := out.push e
    | some px =>
      if px == sh.fontPx then continue
      if let some (c, r) ← pf.setFontSize px then
        -- round 5 V5 (VIS-046): with pixel chrome the panes keep their points (`syncPanePts`)
        sh :=
          { (if sh.st.pxGeom.isSome then sh else zoomPanes sh px) with fontPx := px, prev := none }
        out := out ++ #[.app (.fontChanged c r), .resize c r]
  return (sh, out)

/-- Round 6 M2 (docs/decisions/WP6-M2-renderer.md): hand the formulas on screen that have no bitmap yet
to the renderer (queued, never waited for), after `prepareFrame` scanned them. -/
def mathAsk (b : Backend) (sh : Shell) : IO Shell := do
  let (st, reqs) := sh.st.mathRequests
  if reqs.isEmpty then return sh
  for q in reqs do b.mathRender q.key q.tex q.display q.sizePt (← b.resolveColor q.color 255 true)
  return { sh with st }

/-- Round 6 M2: `mathAsk`, then `present`; with `IDEIL_GUI_TRACE=1` each drawn frame logs
`frame <µs> reqs <n>` on stderr (the Lean side of a frame: composition and the backend calls). -/
def presentTraced (b : Backend) (sh : Shell) : IO Shell := do
  let t0 ← IO.monoNanosNow
  let n := sh.st.mathImgs.size
  let sh' ← present b (← mathAsk b sh)
  if sh'.frameAt != sh.frameAt then
    if (← IO.getEnv "IDEIL_GUI_TRACE") == some "1" then
      IO.eprintln s!"frame {((← IO.monoNanosNow) - t0) / 1000} reqs \
        {sh'.st.mathImgs.size - min sh'.st.mathImgs.size n}"
  return sh'

/-- One frame: size, events (zoom keys taken), update, hooks, draw. `none` when the user
quits. -/
def step (b : Backend) (hooks : Hooks) (sh : Shell) (pollMs : Nat := 100) : IO (Option Shell) := do
  let pf := platformOf b
  -- round 6 A4: after live frames the canvas and the web views are theirs: repaint from there
  let sh := match ← liveAfter.modifyGet (·, none) with
    | some ws => { sh with prev := none, needFrame := true, webSync := ws }
    | none => sh
  -- F-3 (QA8-317): a restored session's window size, once
  let sh ← match sh.st.windowWant with
    | some (w, h) => do b.setWindowPt w h; pure { sh with st := { sh.st with windowWant := none } }
    | none => pure sh
  let (sh, evs) ← readInput b sh
  -- F-3 (QA8-318)
  let sh ← if evs.isEmpty then pure sh else do pure { sh with inputAt := ← IO.monoMsNow }
  let (sh, evs) ← zoomEvents pf sh evs
  tickOnce hooks pf (fun _ => pure evs) (presentTraced b) pollMs sh  -- round 6 M2

/-- Round 6 F-2: with `IDEIL_GUI_TRACE=1`, a launch phase on stderr as `gui-launch <monotonic ms>
<phase>`, so the time to the menu bar splits into its parts (`docs/decisions/WP6-F2-launch.md`). -/
def launchTrace (phase : String) : IO Unit := do
  if (← IO.getEnv "IDEIL_GUI_TRACE") == some "1" then
    IO.eprintln s!"gui-launch {← IO.monoMsNow} {phase}"

/-- Frames until quit. -/
def loop (b : Backend) (hooks : Hooks) (sh : Shell) : IO Unit := do
  let mut sh := sh
  let mut first := true
  repeat
    match ← step b hooks sh with
    | some sh' =>
      sh := sh'
      if first then launchTrace "first frame"; first := false  -- round 6 F-2
    | none => break

/-- Run the editor on `paths` (one tab each, the first active) in a window of `b`. -/
def run (b : Backend) (paths : Array System.FilePath) (hooks : Hooks := {})
    (startMsg : String := "")
    (cols rows cellW cellH : Nat := 0) (root? : Option System.FilePath := none) : IO UInt32 := do
  launchTrace "run"
  let st ← initialState paths startMsg 0 0 root?  -- WP4-W1: a folder argument
  launchTrace "state"
  let cols := if cols == 0 then 100 else cols
  let rows := if rows == 0 then 32 else rows
  b.init cols rows (if cellW == 0 then 10 else cellW) (if cellH == 0 then 20 else
      cellH) (guiTitle st)
  launchTrace "window"
  b.buildMenu Menu.encode  -- WP3-U3: the macOS menu bar
  launchTrace "menu"
  let (cols, rows) ← b.size
  -- P6: the GUI starts with the file tree shown (the terminal with it hidden)
  -- F1b: `isGui` picks GUI key names for the palette and hints, and shows GUI-only commands
  -- WP3-U9: unless the UI config says otherwise; the command bar on (`IDEIL_COMMAND_BAR=off` drops it)
  -- round 4 W2: session first
  let st :=
    { st with cols, rows, isGui := true, prefs :=
      { st.prefs with sidebar :=
        (st.sessionSaved.bind (·.sidebar)).getD (st.configSaved.sidebar.getD true) } }
  let st :=
    (st.withBar (← IO.getEnv "IDEIL_COMMAND_BAR") (← IO.getEnv "IDEIL_CHROME")).ensureVisible
  -- WP3-U8: chrome on in the GUI
  let st := (st.withChrome (← IO.getEnv "IDEIL_CHROME")).ensureVisible
  -- B3 (tests)
  let st := { st with web := { st.web with testUrl := (← IO.getEnv "IDEIL_WEB_TEST_URL").getD "" } }
  let ext := (← IO.getEnv "IDEIL_WEB_EXTERNAL") == some "tab"  -- A3 (tests): other sites in the tab
  let st := { st with web := { st.web with externalInTab := ext } }
  -- B4 (tests: a local docs site)
  let st := { st with docsBase := (← IO.getEnv "IDEIL_DOCS_BASE").getD "" }
  -- WP3-U1/U10a, round 5 V2: Dark 2026 (`dark2026`) unless IDEIL_THEME / theme.conf
  let st := st.initTheme {}
  let st := { st with mathRender := ← b.mathAvailable }  -- round 6 M2: KaTeX bitmaps
  hooks.onOpen st
  launchTrace "open"
  -- round 6 A4: frames during a window resize (the shell `present` is drawing, at the new size)
  b.setLiveHook do
    if let some sh ← liveShown.get then
      try discard <| liveResize b sh catch _ => pure ()
  try
    loop b hooks { st, recentOn := true, shownTitle := guiTitle st }
  finally
    b.shutdown
    try hooks.onQuit catch _ => pure ()
  return 0

end IdeilGui
