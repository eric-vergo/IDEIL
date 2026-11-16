/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.Screen
import Ideil.Term.Input
import Ideil.UI.Event
import Ideil.UI.UiText

/-!
# The GUI backend interface

What a window has to do for the GUI shell: draw a grid of fixed-size character cells, the stored
layers over it (decorations, images, pixel chrome, web views, rendered formulas), and report keys,
mouse events, menu choices and documents. `IdeilGui.Render` turns a `Screen` (or the change from
the last one) into calls on a `Backend`; `IdeilGui.Loop` drives one frame after another;
`IdeilGui.Raylib` is the macOS window and `IdeilGui.Stub` records every call as a log line for the
tests. A field's default is what a backend without that feature does (no clipboard, no menu bar,
no pixel chrome, no web views, no math).

## Implementation notes

The canvas is persistent: cells not redrawn in a frame keep their content, so the renderer sends
only the cells that changed. When the backend loses the canvas (a resize, a zoom, new fallback
fonts) `beginFrame` returns `true` and the renderer repaints everything. The layers are stored
too: each is replaced as a whole (`decoClear`, `imageClear`, `chromeClear` followed by the
frame's items) and replayed over every frame.

Units: cells for the grid, the cursor and the decorations; window points (HiDPI scaling is the
backend's) for the pixel chrome, the web views and the title bar; colours `0xRRGGBBAA`, the alpha
blending.
-/

namespace IdeilGui

open Ideil.Term

/-- The mouse pointer's shapes; the number (`code`) is the native side's. -/
inductive CursorShape
  /-- The arrow. -/
  | default
  /-- The text I-beam. -/
  | ibeam
  /-- The horizontal resize arrows (pane borders). -/
  | resizeEW
  /-- The pointing hand (buttons, links, tabs). -/
  | pointingHand
  /-- The vertical resize arrows: over the panel header, whose drag resizes the panel. -/
  | resizeNS
deriving Repr, BEq, Inhabited

/-- The native side's number of a pointer shape. -/
def CursorShape.code : CursorShape → UInt32
  | .default => 0 | .ibeam => 1 | .resizeEW => 2 | .pointingHand => 3 | .resizeNS => 4

/-- The shape's name in the stub's log (`cursor-shape <name>`). -/
def CursorShape.name : CursorShape → String
  | .default => "default" | .ibeam => "ibeam" | .resizeEW => "resize-ew" | .pointingHand =>
      "pointing-hand"
  | .resizeNS => "resize-ns"

/-- A drawing backend: a window of character cells with stored layers, and its input. -/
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
  /-- Finish the frame and present it (raylib: swap, then wait until one refresh interval of the
  window's display has passed since the previous frame). -/
  endFrame : IO Unit
  /-- Keys since the last call, in the terminal UI's `Key` vocabulary. -/
  pollEvents : IO (Array Key)
  /-- The user clicked the window's close button (edge-triggered: once per click). -/
  shouldClose : IO Bool
  /-- Current size in cells, `(cols, rows)`. -/
  size : IO (Nat × Nat)
  /-- Close the window and free what the backend holds; the last call. -/
  shutdown : IO Unit
  /-- Keys since the last call, with modifiers. What the loop reads. -/
  pollInput : IO (Array Event) := do return (← pollEvents).map (Event.key · {})
  /-- Mouse events since the last call, in cells (and, with pixel chrome, window points). -/
  pollMouse : IO (Array Mouse) := pure #[]
  /-- The system clipboard; `none` when empty or unavailable. -/
  getClipboard : IO (Option String) := pure none
  /-- Put text on the system clipboard. -/
  setClipboard : String → IO Unit := fun _ => pure ()
  /-- Window title. -/
  setTitle : String → IO Unit := fun _ => pure ()
  /-- The pointer shape (the loop calls it only when the shape changes). -/
  setCursorShape : CursorShape → IO Unit := fun _ => pure ()
  /-- The cell under the mouse pointer, last known (`none`: never seen). -/
  pointer : IO (Option (Nat × Nat)) := pure none
  /-- The current cell size in canvas pixels × 100 (from the font's metrics). -/
  fontMetrics : IO (Nat × Nat) := pure (1000, 2000)
  /-- Reload the font at `px` points (× the DPI scale); the new cell size like `fontMetrics`. The
  canvas is reset: the caller repaints everything. -/
  setFontSize : (px : Nat) → IO (Nat × Nat) := fun _ => pure (1000, 2000)
  /-- The window's DPI scale in percent (100 = 1x, 200 = Retina). -/
  dpiScale : IO Nat := pure 100
  /-- Forget the stored decorations. -/
  decoClear : IO Unit := pure ()
  /-- Store one decoration; the backend draws all stored ones over every frame. -/
  drawDeco : Deco → IO Unit := fun _ => pure ()
  /-- Build the macOS menu bar from `IdeilGui.Menu.encode` (once, after `init`). -/
  buildMenu : Array String → IO Unit := fun _ => pure ()
  /-- The ids (`IdeilGui.Menu.flat` indices) of the menu items chosen since the last call. -/
  pollMenu : IO (Array Nat) := pure #[]
  /-- `false` lets the loop skip a frame in which nothing changed (raylib, when no fallback glyphs
  are pending); the stub and a running script say `true`, so every tick is a frame. -/
  frameWanted : IO Bool := pure true
  /-- Rasterise the editor's glyphs for these code points ahead of their first draw (raylib); the
  stub has no glyphs. -/
  warmGlyphs : String → IO Unit := fun _ => pure ()
  /-- Wait at most `ms` for input without consuming it; `true` when some arrived (the next
  step's `gatherInput` takes it). -/
  idle : (ms : Nat) → IO Bool := fun _ => pure false
  /-- The window system's event poll, the first call of every loop step: the input since the
  last poll reaches the queues `pollInput` and `pollMouse` drain, events for native views (a web
  page's scroll) are dispatched, and a window resize inside it draws live frames
  (`setLiveHook`). -/
  gatherInput : IO Unit := pure ()
  /-- The window's light / dark appearance (the macOS title bar follows the theme). -/
  setAppearance : (light : Bool) → IO Unit := fun _ => pure ()
  /-- The system's appearance, `some true` when light (a theme can follow it); `none` where it
  cannot be read. -/
  systemLight : IO (Option Bool) := pure none
  /-- The native Open Folder (`folder`) / Open File panel starting in `startDir` (modal); the
  chosen path, `none` when cancelled. -/
  pickPath : (folder : Bool) → (startDir : String) → IO (Option String) := fun _ _ => pure none
  /-- Native dialogs exist (`false`: the reducer's path prompt instead; raylib with
  `IDEIL_GUI_NO_DIALOGS=1`, scripted runs). -/
  hasDialogs : IO Bool := pure false
  /-- The paths of the documents sent to the running app since the last call (`open -a`, a Dock /
  Finder drop: the open-documents Apple Event). -/
  pollOpen : IO (Array String) := pure #[]
  /-- Forget the stored images. -/
  imageClear : IO Unit := pure ()
  /-- Store one image file's draw; the backend draws all stored ones over every frame. -/
  drawImage : ImageDraw → IO Unit := fun _ => pure ()
  /-- Show tab `id`'s web view over the rect `x y w h` (window points, top-left origin); the first
  call creates it and loads `url`, later calls only move it (navigation: `webViewLoad`). -/
  webViewShow : (id : Nat) → (url : String) → (x y w h : Nat) → IO Unit := fun _ _ _ _ _ _ =>
    pure ()
  /-- Hide tab `id`'s web view (its tab is not shown, or an overlay covers it). -/
  webViewHide : (id : Nat) → IO Unit := fun _ => pure ()
  /-- The holes in tab `id`'s web view (rects in window points, flattened): the pixel overlays
  there show through (`PxChrome.overlayRects`); `modal` (a menu, the quick pick, a dialog): the
  page also gives up the keyboard. -/
  webViewHoles : (id : Nat) → (rects : Array Nat) → (modal : Bool) → IO Unit := fun _ _ _ => pure ()
  /-- Destroy tab `id`'s web view (and its window when detached). -/
  webViewClose : (id : Nat) → IO Unit := fun _ => pure ()
  /-- Load `url` in tab `id`'s web view. -/
  webViewLoad : (id : Nat) → (url : String) → IO Unit := fun _ _ => pure ()
  /-- `back`, `forward`, `reload`, `focus` (the page takes the keys), `blur`; also `main` (the
  editor window takes the keys) and `refocus` (the page takes them back after an overlay). -/
  webViewGo : (id : Nat) → (verb : String) → IO Unit := fun _ _ => pure ()
  /-- Move tab `id`'s web view into its own window titled `title` (created with `url` if new). -/
  webViewDetach : (id : Nat) → (title url : String) → IO Unit := fun _ _ _ => pure ()
  /-- Take tab `id`'s web view out of its window (the next `webViewShow` puts it in the main
  one). -/
  webViewDock : (id : Nat) → IO Unit := fun _ => pure ()
  /-- Write the page of tab `id` as a PNG at `path` (`false`: none, hidden or failed). -/
  webViewSnapshot : (id : Nat) → (path : String) → IO Bool := fun _ _ => pure false
  /-- The web tabs' events since the last call, `kind\tid\targ` lines (`nav`, `done`, `title`,
  `fail`, `jump`, `dock`, `closed`). -/
  webViewPoll : IO (Array String) := pure #[]
  /-- Run script `js` in tab `id`'s page (`tag` names it in the stub log; the blueprint freshness
  banner and the reload that keeps the scroll, `RunBlueprintFresh`). -/
  webViewEval : (id : Nat) → (tag js : String) → IO Unit := fun _ _ _ => pure ()
  -- Pixel chrome. Coordinates and sizes in window points (HiDPI scaling is the backend's),
  -- colours `0xRRGGBBAA` (alpha blends). The draw calls are stored like the decorations and
  -- replayed over every frame after the cells, decorations and images, until the next
  -- `chromeClear`.
  /-- This backend draws pixel chrome (the GUI shell then lays the status bar out in points). -/
  pixelChrome : Bool := false
  /-- Forget the stored chrome ops. -/
  chromeClear : IO Unit := pure ()
  /-- The op store as the chrome sent since the last `chromeClear` left it: its entries, its pool
  bytes and the ops it dropped for want of room (`c/ideil_gui_px.c`); none by default. -/
  chromeStats : IO (Nat × Nat × Nat) := pure (0, 0, 0)
  /-- `text` in the UI font (SF Pro), em `size` points, line box top-left at (x, y); `weight` ≥ 600
  bold. -/
  drawUiText :
    (x y : Nat) → (text : String) → (size : Nat) → (color : UInt32) → (weight : Nat) → IO Unit :=
    fun _ _ _ _ _ _ => pure ()
  /-- Width of `text` in the UI font, in hundredths of a point (what `drawUiText` advances). -/
  measureUiText : (text : String) → (size weight : Nat) → IO Nat :=
    fun t size _ => return t.foldl (fun a c => a + Ideil.UI.UiMetrics.defaultAdvance size c) 0
  /-- `Ideil.UI.UiMetrics` for one face: the line box height, then the advance of each character
  of `chars` (hundredths of a point). Default: the fixed rule of `UiMetrics.defaultAdvance`. -/
  uiAdvances : (chars : String) → (size weight : Nat) → IO (Array Nat) :=
    fun cs size _ =>
      return #[size * 120] ++ cs.toList.toArray.map (Ideil.UI.UiMetrics.defaultAdvance size)
  /-- A filled rectangle. -/
  drawRectPx : (x y w h : Nat) → (color : UInt32) → IO Unit := fun _ _ _ _ _ => pure ()
  /-- A filled rectangle with corners of `radius` points, anti-aliased. -/
  drawRoundRectPx : (x y w h radius : Nat) → (color : UInt32) → IO Unit := fun _ _ _ _ _ _ =>
    pure ()
  /-- A (rounded, `radius` 0: square) rectangle's outline, `thick` points inside the rect. -/
  strokeRectPx : (x y w h radius thick : Nat) → (color : UInt32) → IO Unit := fun _ _ _ _ _ _ _ =>
    pure ()
  /-- A line from (`x0`, `y0`) to (`x1`, `y1`), `thick` points wide. -/
  drawLinePx : (x0 y0 x1 y1 thick : Nat) → (color : UInt32) → IO Unit := fun _ _ _ _ _ _ => pure ()
  /-- Codicon `codepoint` (`Ideil.UI.Codicon`), `size` points square, top-left at (x, y). -/
  drawIcon : (codepoint x y size : Nat) → (color : UInt32) → IO Unit := fun _ _ _ _ _ => pure ()
  /-- Clip the following chrome ops to the rect (intersected with the clip in force) until
  `unclipPx`. -/
  clipPx : (x y w h : Nat) → IO Unit := fun _ _ _ _ => pure ()
  /-- End the innermost `clipPx`. -/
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
  /-- A scripted move put the pointer at this point: `pointerPt` answers it until a real pointer
  event comes, so the hover stays where the script moved it. -/
  setPointerPt : Option (Nat × Nat) → IO Unit := fun _ => pure ()
  /-- The window moved or changed size under a still pointer that is now outside its content (no
  motion event comes then); reading clears it. The hover point is dropped. -/
  pointerLeft : IO Bool := pure false
  /-- A `Color` with `alpha` as `0xRRGGBBAA` (`fg`: a text colour, else a fill, for `.default`). In
  `IO` because raylib resolves `default` and the 16 colours through the theme's palette. -/
  resolveColor : (c : Color) → (alpha : Nat) → (fg : Bool) → IO UInt32 := fun c a _ =>
    pure <| match c with
    | .rgb r g b =>
        (r.toUInt32 <<< 24) ||| (g.toUInt32 <<< 16) ||| (b.toUInt32 <<< 8) ||| (min a 255).toUInt32
    | _ => (min a 255).toUInt32
  -- The composed window.
  /-- Where the cell tiles go among the chrome ops (`ChromeOp.tiles`): the ops before it are drawn
  under the tiles. -/
  chromeTilesMark : IO Unit := pure ()
  /-- The canvas tile by tile (`Screen.tiles`: 6 numbers per tile; empty: the whole canvas at the
  origin), kept until the next call. -/
  setTiles : Array Nat → IO Unit := fun _ => pure ()
  /-- The text cursor at a window point this frame (instead of `drawCursor`'s cell). -/
  drawCursorPt : (x y : Nat) → IO Unit := fun _ _ => pure ()
  /-- The grid the point layout derives for the window, and the points the window has beyond
  those `cols × rows` cells. A scripted `resize` in cells sizes the window from the extras, and
  sizes it again when the layout derives another grid (a pane opened), so the script's grid
  stays. -/
  setGrid : (cols rows extraW extraH : Nat) → IO Unit := fun _ _ _ _ => pure ()
  /-- The named targets' lines (`Ideil.UI.PxTargets.lines`), for `scripts/mac-drive.sh target`.
  The loop calls it only while `wantsTargets` says a driver reads them. -/
  setTargets : Array String → IO Unit := fun _ => pure ()
  /-- Whether a driver reads the named targets: a scripted run of the test build
  (`IdeilGui.Script.wrap` with steps), or an instance of the test build that takes in-process
  presses from outside (the `guiInject` hook, `scripts/mac-drive.sh`). When false the loop
  neither forces the hit map's lines nor calls `setTargets`, so the product writes no targets
  file and spends nothing on it. -/
  wantsTargets : IO Bool := pure false
  -- The title bar and the window.
  /-- The unified title bar's left inset for the traffic lights (points; 0: the native title bar,
  or full screen). -/
  titleInset : IO Nat := pure 0
  /-- The title row's controls (x y w h points each, flattened): presses there are IDEiL's,
  elsewhere on the row they drag the window. -/
  setTitleNoDrag : Array Nat → IO Unit := fun _ => pure ()
  /-- The window is the key window (VS Code's shell turns `titleBar.inactiveBackground` when
  not). -/
  windowFocused : IO Bool := pure true
  /-- Size the window to `w × h` points (a restored session's window). -/
  setWindowPt : Nat → Nat → IO Unit := fun _ _ => pure ()
  /-- A soft shadow (`ChromeOp.shadow`): rect, corner radius, blur (points), colour `0xRRGGBBAA`. -/
  shadowPx : (x y w h radius blur : Nat) → (color : UInt32) → IO Unit := fun _ _ _ _ _ _ _ =>
    pure ()
  /-- The PNG `path` stretched into the rect (points), mipmapped (`ChromeOp.image`). -/
  drawImagePx : (path : String) → (x y w h : Nat) → IO Unit := fun _ _ _ _ _ => pure ()
  /-- The logo mark's PNG for the Welcome page (`UiMetrics.logo`); empty: none. -/
  logoPath : IO String := pure ""
  /-- The drawn file icons' store file (`IdeilGui.FileIconStore`); empty: none, the glyphs stay. -/
  fileIconsPath : IO String := pure ""
  -- Sub-point ops (`ChromeOp.rule`, `glyph`, `tile`, `shift`): coordinates in hundredths of a
  -- point, signed. Stored and replayed like the other chrome ops.
  /-- A filled rectangle `w × h` at (x, y), each edge on the nearest device pixel and at least one
  device pixel thick when not empty (`ChromeOp.rule`). -/
  drawRuleSub : (x y : Int) → (w h : Nat) → (color : UInt32) → IO Unit := fun _ _ _ _ _ => pure ()
  /-- Character `ch` of glyph face `face` at an em of `size`, its baseline origin at (x, y) on the
  nearest device pixel, `mirror`ed in the vertical through the origin (`ChromeOp.glyph`). -/
  drawGlyphSub : (x y : Int) → (ch : Char) → (face size : Nat) → (mirror : Bool) →
      (color : UInt32) → IO Unit := fun _ _ _ _ _ _ _ => pure ()
  /-- The canvas cells `cols × rows` from (`col`, `row`), their top-left at (x, y) on the nearest
  device pixel, drawn in op order under the clip in force (`ChromeOp.tile`). -/
  drawTileSub : (col row cols rows : Nat) → (x y : Int) → IO Unit := fun _ _ _ _ _ _ => pure ()
  /-- The next chrome op, a whole-point drawing op (`ChromeOp.wholePt`), is drawn moved by
  (`dx`, `dy`) (`ChromeOp.shift`). -/
  shiftPx : (dx dy : Int) → IO Unit := fun _ _ => pure ()
  /-- Glyph face `face` (`ChromeOp.faceFile` up to `faceLimit - 1`) is the font file at `path`
  (its first face for a collection); an empty path takes it back, and a face without a file draws
  in the UI font. -/
  glyphFace : (face : Nat) → (path : String) → IO Unit := fun _ _ => pure ()
  /-- The advance of `ch` as `drawGlyphSub` draws it in glyph face `face` (its font, or the font
  the system's cascade picks for a character the font lacks), in hundred-thousandths of an em;
  `none` when no font has it. Default: none (formulas keep KaTeX's stand-in). -/
  glyphAdvance : (face : Nat) → (ch : Char) → IO (Option Nat) := fun _ _ => pure none
  /-- The mask stored under `key`, tinted `color` and drawn at its own pixel size with its top-left
  at (x, y) on the nearest device pixel, in op order (`ChromeOp.bitmap`). -/
  drawBitmapSub : (key : String) → (x y : Int) → (color : UInt32) → IO Unit := fun _ _ _ _ =>
    pure ()
  /-- Store the RGBA pixels `px` (`w × h`, row by row) under `key`, drawn at `dpi` percent device
  pixels a point (a rendered formula's path mask, `Screen.formulas`). -/
  memPut : (key : String) → (px : ByteArray) → (w h dpi : Nat) → IO Unit := fun _ _ _ _ _ =>
    pure ()
  /-- Whether the backend holds the image `key` (it evicts the least recently used past its
  budget). -/
  memHas : (key : String) → IO Bool := fun _ => pure false
  /-- The mask store's masks held, their bytes, and the masks evicted and refused since the start
  (`IdeilGui.MaskStore.Store.stats`); the probe's `masks`. -/
  memStats : IO (Nat × Nat × Nat × Nat) := pure (0, 0, 0, 0)
  /-- The editor row's text baseline below the cell's top, in hundredths of a device pixel
  (where an inline formula's baseline goes); 0 when unknown. -/
  monoBase : IO Nat := pure 0
  -- Rendered math and the palette.
  /-- The directory of KaTeX's fonts (`KaTeX_Main-Regular.woff2`, …) that formulas LeAnTeX lays
  out are drawn in (`""`: none, the glyphs fall back to the UI font). -/
  mathFonts : IO String := pure ""
  /-- The theme's palette (`IdeilGui.Palette`, `0xRRGGBBAA` words: default text, default
  background = the clear colour, cursor, decoration line, then the 16 ANSI colours), set before a
  frame when it changed. -/
  setPalette : Array UInt32 → IO Unit := fun _ => pure ()
  -- Live resize.
  /-- End a live frame (`Loop.liveResize`, drawn from inside a window resize): present what was
  drawn at the window's current size, without gathering input (no event poll) and without the
  frame wait. -/
  drawOnly : IO Unit := pure ()
  /-- Install the live frame: the backend runs it from inside a window resize (AppKit's live-resize
  loop, the zoom animation, full screen, a display with another scale) while the loop's own frame
  waits in `gatherInput`. -/
  setLiveHook : IO Unit → IO Unit := fun _ => pure ()

/-- The editor font's default em size in points (VS Code on macOS: Menlo 12). -/
def editorFontPt : Nat := 12
/-- The editor's line height in points for an em of `pt` points: `round(pt × 1.5)` (VS Code's 18
for 12). -/
def lineHeightPt (pt : Nat) : Nat := (pt * 3 + 1) / 2
/-- VS Code's status bar height in points (`StatusbarPart.HEIGHT`). -/
def statusBarPt : Nat := 22

/-- A signed number as a 32-bit word in two's complement: how the raylib backend passes the
sub-point ops' coordinates to C, which reads them back as `int32_t`. A number outside the word's
range is held at its nearest end (never wrapped back into the window; `ChromeOp.fitSub` keeps the
coordinates well within it before they get here). -/
def subWord (v : Int) : UInt32 :=
  let v := max (-2147483648) (min 2147483647 v)
  UInt32.ofNat (v % 4294967296).toNat

/-- Whole pixels from metrics × 100 (`fontMetrics`), rounded up so glyphs never overlap. -/
def cellOf (m : Nat × Nat) : Nat × Nat := (max 1 ((m.1 + 99) / 100), max 1 ((m.2 + 99) / 100))

end IdeilGui
