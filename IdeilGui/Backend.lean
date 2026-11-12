/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.Screen
import Ideil.Term.Input
import Ideil.UI.Event
import Ideil.UI.UiText  -- round 5 V1
import Ideil.UI.MathImg  -- round 6 M2

/-!
# GUI backend interface (WP-14)

A backend draws a grid of fixed-size character cells into a window and reports
keys and mouse events, and gives access to the clipboard and the window title. `IdeilGui.Render` turns a `Screen` (or the diff between two) into calls on
it; `IdeilGui.Stub` records the calls for tests; `IdeilGui.Raylib` is the real
window (macOS, `ideil-gui` only).

The canvas is persistent: cells not redrawn in a frame keep their content, so the
renderer only sends the cells that changed. When the backend loses the canvas
(window resized) `beginFrame` returns `true` and the renderer repaints everything.
-/

namespace IdeilGui

open Ideil.Term

/-- Mouse pointer shapes (WP2-P8); the number is the C side's `kind`. -/
inductive CursorShape
  | default | ibeam | resizeEW | pointingHand
  /-- WP3-U9: over the panel header (its drag resizes the panel). -/
  | resizeNS
deriving Repr, BEq, Inhabited

def CursorShape.code : CursorShape → UInt32
  | .default => 0 | .ibeam => 1 | .resizeEW => 2 | .pointingHand => 3 | .resizeNS => 4

def CursorShape.name : CursorShape → String
  | .default => "default" | .ibeam => "ibeam" | .resizeEW => "resize-ew" | .pointingHand =>
      "pointing-hand"
  | .resizeNS => "resize-ns"

structure Backend where
  /-- Open the window: `cols × rows` cells of about `cellW × cellH` points (the real cell size
  comes from the font metrics, `fontMetrics`). -/
  init : (cols rows cellW cellH : Nat) → (title : String) → IO Unit
  /-- Start a frame. `true`: the canvas was reset, repaint every cell. -/
  beginFrame : IO Bool
  /-- Draw `text` (one codepoint per cell) at (col, row), background included. -/
  drawRun : (col row : Nat) → (text : String) → (style : Style) → IO Unit
  /-- Show the cursor at (col, row) this frame; not calling it hides the cursor. -/
  drawCursor : (col row : Nat) → IO Unit
  /-- Finish the frame and present it. Input is gathered here. -/
  endFrame : IO Unit
  /-- Keys since the last call, in the terminal UI's `Key` vocabulary. -/
  pollEvents : IO (Array Key)
  /-- The user clicked the window's close button (edge-triggered: once per click). -/
  shouldClose : IO Bool
  /-- Current size in cells, `(cols, rows)`. -/
  size : IO (Nat × Nat)
  shutdown : IO Unit
  /-- Keys since the last call, with modifiers. What the loop reads. -/
  pollInput : IO (Array Event) := do return (← pollEvents).map (Event.key · {})
  /-- Mouse events since the last call, in cells. -/
  pollMouse : IO (Array Mouse) := pure #[]
  /-- The system clipboard; `none` when empty or unavailable. -/
  getClipboard : IO (Option String) := pure none
  setClipboard : String → IO Unit := fun _ => pure ()
  /-- Window title. -/
  setTitle : String → IO Unit := fun _ => pure ()
  /-- WP2-P8: the pointer shape (the loop calls it only when the shape changes). -/
  setCursorShape : CursorShape → IO Unit := fun _ => pure ()
  /-- WP2-P8: the cell under the mouse pointer, last known (`none`: never seen). -/
  pointer : IO (Option (Nat × Nat)) := pure none
  /-- WP2-P8: the current cell size in canvas pixels × 100 (from the font's metrics). -/
  fontMetrics : IO (Nat × Nat) := pure (1000, 2000)
  /-- WP2-P8: reload the font at `px` points (× the DPI scale); the new cell size like
  `fontMetrics`. The canvas is reset: the caller repaints everything. -/
  setFontSize : (px : Nat) → IO (Nat × Nat) := fun _ => pure (1000, 2000)
  /-- WP2-P8: window DPI scale in percent (100 = 1x, 200 = Retina). -/
  dpiScale : IO Nat := pure 100
  /-- WP3-U1: forget the stored decorations. -/
  decoClear : IO Unit := pure ()
  /-- WP3-U1: store one decoration; the backend draws all stored ones over every frame. -/
  drawDeco : Deco → IO Unit := fun _ => pure ()
  /-- WP3-U3: build the macOS menu bar from `IdeilGui.Menu.encode` (once, after `init`). -/
  buildMenu : Array String → IO Unit := fun _ => pure ()
  /-- WP3-U3: the ids (`IdeilGui.Menu.flat` indices) of the menu items chosen since the last call. -/
  pollMenu : IO (Array Nat) := pure #[]
  /-- F-2 (QA6-207): `false` lets the loop skip a frame in which nothing changed (raylib); the
  stub and a running script say `true` (every tick is a frame, as before). -/
  frameWanted : IO Bool := pure true
  /-- F-2: wait at most `ms` for input without consuming it; `true` when some arrived (the loop
  then runs a full frame, which gathers it). -/
  idle : (ms : Nat) → IO Bool := fun _ => pure false
  /-- F (QA6-112): the window's light / dark appearance (the macOS title bar follows the theme). -/
  setAppearance : (light : Bool) → IO Unit := fun _ => pure ()
  /-- WP4-W1: the native Open Folder (`folder`) / Open File panel starting in `startDir`
  (modal); the chosen path, `none` when cancelled. -/
  pickPath : (folder : Bool) → (startDir : String) → IO (Option String) := fun _ _ => pure none
  /-- WP4-W1: native dialogs exist (`false`: the path prompt instead; raylib with
  `IDEIL_GUI_NO_DIALOGS=1`, scripted runs). -/
  hasDialogs : IO Bool := pure false
  /-- F-1 (QA7-101): the paths of the documents sent to the running app since the last call
  (`open -a`, a Dock / Finder drop: the open-documents Apple Event). -/
  pollOpen : IO (Array String) := pure #[]
  /-- Round 4 C3: forget the stored images. -/
  imageClear : IO Unit := pure ()
  /-- Round 4 C3: store one image; the backend draws all stored ones over every frame. -/
  drawImage : ImageDraw → IO Unit := fun _ => pure ()
  -- round 5 B8: web tabs (`c/ideil_gui_webview.m`, `_webview2.m`); rects in window points
  /-- Show tab `id`'s web view over the rect `x y w h` (window points, top-left origin); the first
  call creates it and loads `url`, later calls only move it (navigation: `webViewLoad`). -/
  webViewShow : (id : Nat) → (url : String) → (x y w h : Nat) → IO Unit := fun _ _ _ _ _ _ =>
    pure ()
  /-- Hide tab `id`'s web view (its tab is not shown, or an overlay covers it). -/
  webViewHide : (id : Nat) → IO Unit := fun _ => pure ()
  /-- Round 5 V4: the holes in tab `id`'s web view (rects in window points, flattened): the pixel
  overlays there show through (`PxChrome.overlayRects`); `modal` (a menu, the quick pick, a dialog): the
  page also gives up the keyboard. -/
  webViewHoles : (id : Nat) → (rects : Array Nat) → (modal : Bool) → IO Unit := fun _ _ _ => pure ()
  /-- Destroy tab `id`'s web view (and its window when detached). -/
  webViewClose : (id : Nat) → IO Unit := fun _ => pure ()
  /-- Load `url` in tab `id`'s web view. -/
  webViewLoad : (id : Nat) → (url : String) → IO Unit := fun _ _ => pure ()
  /-- `back`, `forward`, `reload`, `focus` (the page takes the keys), `blur`. -/
  webViewGo : (id : Nat) → (verb : String) → IO Unit := fun _ _ => pure ()
  /-- Move tab `id`'s web view into its own window titled `title` (created with `url` if new). -/
  webViewDetach : (id : Nat) → (title url : String) → IO Unit := fun _ _ _ => pure ()
  /-- Take tab `id`'s web view out of its window (the next `webViewShow` puts it in the main one). -/
  webViewDock : (id : Nat) → IO Unit := fun _ => pure ()
  /-- Write the page of tab `id` as a PNG at `path` (`false`: none, hidden or failed). -/
  webViewSnapshot : (id : Nat) → (path : String) → IO Bool := fun _ _ => pure false
  /-- The web tabs' events since the last call, `kind\tid\targ` lines (`nav`, `done`, `title`,
  `fail`, `jump`, `dock`, `closed`). -/
  webViewPoll : IO (Array String) := pure #[]
  /-- Round 5 B9: run script `js` in tab `id`'s page (`tag` names it in the stub log; the
  blueprint freshness banner and the reload that keeps the scroll, `RunBlueprintFresh`). -/
  webViewEval : (id : Nat) → (tag js : String) → IO Unit := fun _ _ _ => pure ()
  -- round 5 V1 begin: pixel chrome (docs/decisions/WP5-V1-pixel-chrome.md; `c/ideil_gui_ui.c`,
  -- `_px.c`, `_icons.c`). Coordinates and sizes in window points (HiDPI scaling is the backend's),
  -- colours `0xRRGGBBAA` (alpha blends). The draw calls are stored like the decorations and replayed
  -- over every frame after the cells, decorations and images, until the next `chromeClear`.
  /-- This backend draws pixel chrome (the GUI shell then lays the status bar out in points). -/
  pixelChrome : Bool := false
  /-- Forget the stored chrome ops. -/
  chromeClear : IO Unit := pure ()
  /-- `text` in the UI font (SF Pro), em `size` points, line box top-left at (x, y); `weight` ≥ 600 bold. -/
  drawUiText :
    (x y : Nat) → (text : String) → (size : Nat) → (color : UInt32) → (weight : Nat) → IO Unit :=
    fun _ _ _ _ _ _ => pure ()
  /-- Width of `text` in the UI font, in hundredths of a point (what `drawUiText` advances). -/
  measureUiText : (text : String) → (size weight : Nat) → IO Nat :=
    fun t size _ => return t.foldl (fun a c => a + Ideil.UI.UiMetrics.defaultAdvance size c) 0
  /-- `Ideil.UI.UiMetrics` for one face: the line box height, then the advance of each character of
  `chars` (hundredths of a point). Default: the fixed rule of `UiMetrics.defaultAdvance`. -/
  uiAdvances : (chars : String) → (size weight : Nat) → IO (Array Nat) :=
    fun cs size _ =>
      return #[size * 120] ++ cs.toList.toArray.map (Ideil.UI.UiMetrics.defaultAdvance size)
  drawRectPx : (x y w h : Nat) → (color : UInt32) → IO Unit := fun _ _ _ _ _ => pure ()
  drawRoundRectPx : (x y w h radius : Nat) → (color : UInt32) → IO Unit := fun _ _ _ _ _ _ =>
    pure ()
  /-- A (rounded, `radius` 0: square) rectangle's outline, `thick` points inside the rect. -/
  strokeRectPx : (x y w h radius thick : Nat) → (color : UInt32) → IO Unit := fun _ _ _ _ _ _ _ =>
    pure ()
  drawLinePx : (x0 y0 x1 y1 thick : Nat) → (color : UInt32) → IO Unit := fun _ _ _ _ _ _ => pure ()
  /-- Codicon `codepoint` (`Ideil.UI.Codicon`), `size` points square, top-left at (x, y). -/
  drawIcon : (codepoint x y size : Nat) → (color : UInt32) → IO Unit := fun _ _ _ _ _ => pure ()
  /-- Clip the following chrome ops to the rect (intersected with the clip in force) until `unclipPx`. -/
  clipPx : (x y w h : Nat) → IO Unit := fun _ _ _ _ => pure ()
  unclipPx : IO Unit := pure ()
  /-- The Codicons font was found. -/
  iconsAvailable : IO Bool := pure false
  /-- The window size in points. -/
  windowPt : IO (Nat × Nat) := pure (0, 0)
  /-- The status band's height in points under the cell grid (0: none, the status bar is the last
  cell row); `size` then counts the band as the last row. -/
  setStatusBand : (pt : Nat) → IO Unit := fun _ => pure ()
  /-- The pointer in window points, last known. -/
  pointerPt : IO (Option (Nat × Nat)) := pure none
  /-- Round 5 R (V-4): the window moved or changed size under a still pointer that is now outside
  its content (no motion event comes then); reading clears it. The hover point is dropped. -/
  pointerLeft : IO Bool := pure false
  /-- A `Color` with `alpha` as `0xRRGGBBAA` (`fg`: a text colour, else a fill, for `.default`). -/
  resolveColor : (c : Color) → (alpha : Nat) → (fg : Bool) → IO UInt32 := fun c a _ =>
    pure <| match c with  -- round 5 V2: in `IO` (raylib reads the theme's palette)
    | .rgb r g b =>
        (r.toUInt32 <<< 24) ||| (g.toUInt32 <<< 16) ||| (b.toUInt32 <<< 8) ||| (min a 255).toUInt32
    | _ => (min a 255).toUInt32
  -- round 5 V1 end
  -- round 5 V3 begin (docs/decisions/WP5-V3-chrome.md)
  /-- Where the cell tiles go among the chrome ops (`ChromeOp.tiles`): the ops before it are drawn
  under the tiles. -/
  chromeTilesMark : IO Unit := pure ()
  /-- The canvas tile by tile (`Screen.tiles`: 6 numbers per tile; empty: the whole canvas at the
  origin), kept until the next call. -/
  setTiles : Array Nat → IO Unit := fun _ => pure ()
  /-- The text cursor at a window point this frame (instead of `drawCursor`'s cell). -/
  drawCursorPt : (x y : Nat) → IO Unit := fun _ _ => pure ()
  /-- The points the composed layout adds to the grid (window minus `cols × rows` cells), for the
  scripted `resize` in cells. -/
  setGridExtra : (w h : Nat) → IO Unit := fun _ _ => pure ()
  /-- The named targets' lines (`Ideil.UI.PxTargets.lines`), for `scripts/mac-drive.sh target`. -/
  setTargets : Array String → IO Unit := fun _ => pure ()
  /-- A scripted `resize <cols> <rows>`: that grid and the window (points) it was sized to; the shell
  keeps that grid while the window keeps that size (a panel opened later then squeezes the editor
  instead of taking rows away from the script's cells). -/
  scriptGrid : IO (Option (Nat × Nat × Nat × Nat)) := pure none
  -- round 5 V3 end
  -- round 5 V4 begin (docs/decisions/WP5-V4-titlebar.md)
  /-- The unified title bar's left inset for the traffic lights (points; 0: the native title bar, or
  full screen). -/
  titleInset : IO Nat := pure 0
  /-- The title row's controls (x y w h points each, flattened): presses there are IDEiL's, elsewhere
  on the row they drag the window. -/
  setTitleNoDrag : Array Nat → IO Unit := fun _ => pure ()
  /-- The window is the key window (VS Code's shell turns `titleBar.inactiveBackground` when not). -/
  windowFocused : IO Bool := pure true
  /-- Round 5 F-3 (QA8-317): size the window to `w × h` points (a restored session's window). -/
  setWindowPt : Nat → Nat → IO Unit := fun _ _ => pure ()
  /-- A soft shadow (`ChromeOp.shadow`): rect, corner radius, blur (points), colour `0xRRGGBBAA`. -/
  shadowPx : (x y w h radius blur : Nat) → (color : UInt32) → IO Unit := fun _ _ _ _ _ _ _ =>
    pure ()
  -- round 5 V4 end
  -- round 6 A1b begin
  /-- The PNG `path` stretched into the rect (points), mipmapped (`ChromeOp.image`). -/
  drawImagePx : (path : String) → (x y w h : Nat) → IO Unit := fun _ _ _ _ _ => pure ()
  /-- The logo mark's PNG for the Welcome page (`UiMetrics.logo`); empty: none. -/
  logoPath : IO String := pure ""
  -- round 6 A1b end
  -- round 6 M2 begin (docs/decisions/WP6-M2-renderer.md)
  /-- The math renderer is there (KaTeX found, not `IDEIL_KATEX=off`); the loop asks once. -/
  mathAvailable : IO Bool := pure false
  /-- Queue formula `tex` (inline or `display`, `sizePt`, ink `rgba` 0xRRGGBBAA) to be rendered as
  the bitmap `key`; never blocks (a key the backend still holds answers at the next poll). -/
  mathRender : (key tex : String) → (display : Bool) → (sizePt : Nat) → (rgba : UInt32) → IO Unit :=
    fun _ _ _ _ _ => pure ()
  /-- The answers since the last call. -/
  mathPoll : IO (Array Ideil.UI.MathResult) := pure #[]
  -- round 6 M2 end
  /-- Round 5 V2: the theme's palette (`IdeilGui.Palette`, `0xRRGGBBAA` words: default text, default
  background = the clear colour, cursor, decoration line, then the 16 ANSI colours), set before a
  frame when it changed. -/
  setPalette : Array UInt32 → IO Unit := fun _ => pure ()
  -- round 6 A4 begin (docs/decisions/WP6-A4-resize.md)
  /-- End a live frame (`Loop.liveResize`, drawn from inside a window resize): present what was drawn at
  the window's current size, without gathering input (no event poll) and without the frame wait. -/
  drawOnly : IO Unit := pure ()
  /-- Install the live frame: the backend runs it from inside a window resize (AppKit's live-resize
  loop, the zoom animation, full screen, a display with another scale) while the loop's own frame
  waits in `endFrame`. -/
  setLiveHook : IO Unit → IO Unit := fun _ => pure ()
  -- round 6 A4 end

/-- Round 5 V1: the editor font's default em size in points (VS Code on macOS: Menlo 12). -/
def editorFontPt : Nat := 12
/-- Round 5 V1: the editor's line height in points for an em of `pt` points: `round(pt × 1.5)`
(VS Code's 18 for 12). -/
def lineHeightPt (pt : Nat) : Nat := (pt * 3 + 1) / 2
/-- Round 5 V1: VS Code's status bar height in points (`StatusbarPart.HEIGHT`). -/
def statusBarPt : Nat := 22

/-- Whole pixels from metrics × 100 (`fontMetrics`), rounded up so glyphs never overlap. -/
def cellOf (m : Nat × Nat) : Nat × Nat := (max 1 ((m.1 + 99) / 100), max 1 ((m.2 + 99) / 100))

end IdeilGui
