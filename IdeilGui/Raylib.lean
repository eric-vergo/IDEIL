/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Backend
import IdeilGui.Keys
import IdeilGui.Mouse
import IdeilGui.Script
import Ideil.Term.Ansi
import IdeilGui.Palette
import IdeilGui.Probe
import Ideil.Core.Path
import Ideil.Rt.TestHooks
import Ideil.UI.App.ImageStore

/-!
# The raylib backend

The macOS window behind `ideil-gui`. The module has these parts:

* the `@[extern]` bindings to the C and Objective-C files under `c/` (each listed with its exports
  in `docs/PURITY.md`);
* the state that the backend keeps between calls;
* `backend`, the `IdeilGui.Backend` that the frame loop draws on.

Only `ideil-gui` links the native objects. The tests run the same loop on `IdeilGui.Stub`, which
makes each `Backend` field record a log line. Thus nothing here runs under test.

## Main definitions

* `rlInit` … `rlWindowFocused`: the native calls, one for each C export.
* `backend`: the raylib `Backend` (cells, decorations, images, pixel chrome, web views, the fonts
  of the formulas).
* `driver`: the `IdeilGui.Script.Driver` of a scripted run in the real window (shots, resizes, the
  geometry file, page queries).

## Implementation notes

**Threads.** Cocoa, and thus raylib, must have the main thread of the process. But the runtime of
Lean runs the Lean `main` on a second thread (`c/ideil_gui_main.c`). Each binding is called from
that Lean thread. A C function that touches raylib or AppKit runs that part as a job on the main
thread, and waits for it. Thus the calls stay in program order.

A few calls touch only C state, and run on the calling thread. These are `rlCursor`,
`rlDynPending`, `rlTiles`, `rlMenuPoll`, `rlWvPoll`, `rlShotOverlay`, and `rlOpenPoll` after its
first call. The first call installs the open-documents handler on the main thread. During a live
window resize, the main thread asks the waiting Lean thread for a frame (`rlLiveSet`). Thus Lean
objects never leave the Lean thread.

**Units.** The canvas, the cells and the raw positions of the mouse are in device pixels (render
pixels: points × the DPI scale, `rlDpiScale`). The window, the pixel chrome, the web views and the
title bar are in points. The font is loaded at points × the scale, and the cell size comes from its
metrics.

**Drawing.** The C side draws the cells into a persistent offscreen canvas (the texture that the
diff of the renderer assumes). In `rlEnd`, it composes the canvas onto the window with the stored
layers: the decorations, the images, the pixel chrome and the cursor. Colors are resolved here, in
Lean, as `0xRRGGBBAA`. The palette of the theme (`IdeilGui.Palette`, `Backend.setPalette`) gives the
default text and background and the clear color. It also gives the cursor, the decoration line and
the 16 ANSI colors.

## References

* `docs/PURITY.md`: each C and Objective-C file and its exports.
* `docs/design/live-resize.md`: the live resize and its threads.
* `docs/design/math-renderer.md`: the formulas that LeAnTeX lays out, in the fonts of KaTeX.
* `docs/design/pixel-chrome.md`: the 2x offscreen frame (`IDEIL_GUI_SCALE=2`).
-/

namespace IdeilGui.Raylib

open Ideil.Term

/-! ### The frame (`c/ideil_gui.c`, `c/ideil_gui_live.m`, `c/ideil_gui_idle.m`) -/

/-- Opens the window: `cols × rows` cells of `cellW × cellH` points, the editor font `font` (a
`.ttf` / `.ttc` path) at `fs` points × the DPI scale, titled `title`. Main thread. The caller then
reads the font's metrics and sets the real cell size (`rlSetCell`). -/
@[extern "ideil_gui_init"]
opaque rlInit (cols rows cellW cellH fs : UInt32) (title : @& String) (font : @& String) : IO Unit
/-- Starts a frame on the canvas. The result is `true` when the canvas was made again. This occurs
when the render size changed, when fallback glyph fonts were loaded, or when a live frame drew in
between. The caller then paints each cell again. Main thread. -/
@[extern "ideil_gui_begin"] opaque rlBegin : IO Bool
/-- Draws a run of cells at cell (`col`, `row`) of the canvas, with the background `bg` and the text
`fg` (both `0xRRGGBBAA`). In `flags`, bit 0 is bold, bit 1 is underline, and bit 3 is one
double-width character over two cells. Main thread. -/
@[extern "ideil_gui_run"]
opaque rlRun (col row : UInt32) (text : @& String) (fg bg flags : UInt32) : IO Unit
/-- The text cursor of this frame at cell (`col`, `row`), drawn when the frame is composed. Sets C
state only. -/
@[extern "ideil_gui_cursor"] opaque rlCursor (col row : UInt32) : IO Unit
/-- Ends the frame. It composes the canvas and the stored layers onto the window, and swaps. Then it
waits until one refresh interval of the display of the window passed after the previous frame
(`c/ideil_gui_pace.c`). This is the `EndDrawing` of raylib without its event poll. Main thread. -/
@[extern "ideil_gui_end"] opaque rlEnd : IO Unit
/-- The event poll of the window (the `PollInputEvents` of raylib, `c/ideil_gui_pace.c`). The GLFW
callbacks fill the key, button and scroll queues. AppKit dispatches the queued events (also to the
web views). A live resize runs inside it. Main thread. -/
@[extern "ideil_gui_poll_events"] opaque rlPollEvents : IO Unit
/-- Ends a live frame. It composes and swaps like `rlEnd`, but does not wait for the pace
(`c/ideil_gui_live.m`). The next frame paints the full canvas again. Main thread. -/
@[extern "ideil_gui_present_only"] opaque rlPresentOnly : IO Unit
/-- Installs `f` as the live frame (`c/ideil_gui_live.m`). A window resize can run inside the event
poll of `rlPollEvents`. Then the main thread asks the Lean thread, which waits for that poll, to
run `f`. The raylib calls of `f` then run on the main thread as usual. It is called from the Lean
thread that runs the loop, and the closure is kept. -/
@[extern "ideil_gui_live_set"] opaque rlLiveSet (f : IO Unit) : IO Unit
/-- Waits up to `ms` milliseconds for a Cocoa event, and does not take it from the queue
(`c/ideil_gui_idle.m`). Thus the poll of the next step (`rlPollEvents`) still sees it. The result
is `true` when an event waits. The wait runs on the main thread (`ideil_gui_on_main`). These end it
early: a main-thread call of a different thread, an event of a web view, and a live-resize request
(`ideil_gui_wake`). -/
@[extern "ideil_gui_idle"] opaque rlIdle (ms : UInt32) : IO Bool
/-- Ends a running `rlIdle` immediately (`c/ideil_gui_pace.c`, `ideil_gui_wake`). Thus the next step
of the loop polls and draws what changed: an engine answer that came when the loop was idle. Any
thread. -/
@[extern "ideil_gui_wake_loop"] opaque rlWake : IO Unit
/-- The application's appearance, light (Aqua) or dark (Dark Aqua), so the title bar follows the
theme (`c/ideil_gui_idle.m`). Main thread. -/
@[extern "ideil_gui_set_appearance"] opaque rlSetAppearance (light : Bool) : IO Unit
/-- True if the appearance of the system is light (`c/ideil_gui_appear.c`: the `AppleInterfaceStyle`
of the global preferences, read only). Any thread. -/
@[extern "ideil_gui_system_light"] opaque rlSystemLight : IO Bool
/-- True if the last frame met code points that no loaded font has (`c/ideil_gui_glyphs.c`). The
next frame loads fallback fonts for them, so the loop draws one more frame. Reads C state only. -/
@[extern "ideil_gui_dyn_pending"] opaque rlDynPending : IO Bool
/-- Rasterizes the code points of `cps` at the size of the editor into the glyph atlas, before their
first draw (`c/ideil_gui_monotext.c`). -/
@[extern "ideil_gui_mono_warm"] opaque rlMonoWarm (cps : @& String) : IO Unit
/-- The key and character events after the last call, in arrival order, packed as `IdeilGui.Keys`
decodes them (with the modifiers held now). Main thread. -/
@[extern "ideil_gui_poll"] opaque rlPoll : IO (Array UInt32)
/-- True if the close button of the window was pressed (the `WindowShouldClose` of raylib). Main
thread. -/
@[extern "ideil_gui_should_close"] opaque rlShouldClose : IO Bool
/-- The render size in device pixels (`c/ideil_gui_win.c`). The caller divides it by the cell size
to get the grid. Main thread. -/
@[extern "ideil_gui_size"] opaque rlRenderSize : IO (UInt32 × UInt32)
/-- Unloads every texture and font and closes the window. Main thread. -/
@[extern "ideil_gui_close"] opaque rlClose : IO Unit
/-- A PNG at `path` (`c/ideil_gui_win.c`). With `canvas = false`, it is the window framebuffer of
this frame (cells, decorations, cursor, at render resolution), saved when `rlEnd` composes it. With
`true`, it is the canvas texture now (the cells only, `IDEIL_GUI_SHOT_CANVAS=1`). Main thread. -/
@[extern "ideil_gui_shot"] opaque rlShot (path : @& String) (canvas : Bool) : IO Unit

/-! ### Input, clipboard, title (`c/ideil_gui_input.c`) -/

/-- The mouse events after the last call, three words each, as `IdeilGui.Mouse` decodes them, with
the position in device pixels. Main thread. -/
@[extern "ideil_gui_mouse"] opaque rlMouse : IO (Array UInt32)
/-- The clipboard as UTF-8 text. The result is `""` when it is empty or holds no text. Main thread.
-/
@[extern "ideil_gui_clipboard_get"] opaque rlClipboardGet : IO String
/-- Puts `text` on the clipboard. Main thread. -/
@[extern "ideil_gui_clipboard_set"] opaque rlClipboardSet (text : @& String) : IO Unit
/-- The window's title. Main thread. -/
@[extern "ideil_gui_set_title"] opaque rlSetTitle (title : @& String) : IO Unit
/-- The window's DPI scale in percent (100 = 1x, 200 = Retina or `IDEIL_GUI_SCALE=2`). Main
thread. -/
@[extern "ideil_gui_dpi_scale"] opaque rlDpiScale : IO UInt32
/-- The pointer shape, `CursorShape.code` (an unknown code is the default arrow). Main thread. -/
@[extern "ideil_gui_set_cursor"] opaque rlSetCursor (kind : UInt32) : IO Unit

/-! ### Fonts and cells (`c/ideil_gui_font.c`, `c/ideil_gui_win.c`) -/

/-- The editor font's metrics: (cell width, line height) × 100, in device pixels (the advance of
`M` and 1.25 × the glyph height). Measured on the main thread. -/
@[extern "ideil_gui_font_metrics"] opaque rlFontMetrics : IO (UInt32 × UInt32)
/-- Reloads the fonts at `px` device pixels and returns the new metrics, as `rlFontMetrics`. Main
thread. -/
@[extern "ideil_gui_set_font_size"] opaque rlSetFontSize (px : UInt32) : IO (UInt32 × UInt32)
/-- Sets the cell size (`cw × ch` device pixels). With `cols > 0`, it also resizes the window to
`cols × rows` cells plus `band` points under them (the pixel status bar). The canvas is cleared,
and the caller paints everything again. Main thread. -/
@[extern "ideil_gui_set_cell"] opaque rlSetCell (cw ch cols rows band : UInt32) : IO Unit

/-! ### Pixel chrome (`c/ideil_gui_px.c`, `c/ideil_gui_ui.c`, `c/ideil_gui_icons.c`)

The chrome is a store of drawing ops in window points, replayed over each frame until the next
`rlPxClear`. Colors are `0xRRGGBBAA`. -/

/-- Empties the chrome store. Main thread. -/
@[extern "ideil_gui_px_clear"] opaque rlPxClear : IO Unit
/-- The entries of the op store, its pool bytes, and the ops that it dropped after the last clear.
It
grows as a frame uses it, up to `Ideil.UI.PxFrame.opMax` ops. -/
@[extern "ideil_gui_px_stats"] opaque rlPxStats : IO (Array UInt32)
/-- Adds one chrome op. If the store cannot grow, the op is dropped and counted. These kinds are in
points:

* 0: a filled rectangle (`a b c d` = x y w h, `e` the corner radius);
* 1: its outline (`f` the thickness);
* 2: a line from (`a`, `b`) to (`c`, `d`), `e` thick;
* 4: Codicon `s` at (`a`, `b`), `c` points square;
* 5: clip to `a b c d`;
* 6: the clip removed;
* 7: the place of the cell tiles among the ops;
* 8: a soft shadow (`e` radius, `f` blur).

These kinds are in hundredths of a point, and each word is a signed 32-bit number (`subWord`):

* 10: a rule (`a b c d`);
* 11: the glyph of code point `s`, with its baseline origin at (`a`, `b`), em `c`, face `d`,
  mirrored when `e` is 1;
* 12: the canvas cells (`a`, `b`, `c`, `d`) at (`e`, `f`);
* 13: the next op moved by (`a`, `b`).

Main thread. -/
@[extern "ideil_gui_px_op"] opaque rlPxOp (kind a b c d e f color s : UInt32) : IO Unit
/-- Makes glyph face `face` (3 to 31) the font file at `path`, `""`: none (`c/ideil_gui_tiles.c`).
Main thread. -/
@[extern "ideil_gui_glyph_face"] opaque rlGlyphFace (face : UInt32) (path : @& String) : IO Unit
/-- The advance of code point `cp` as op kind 11 draws it in glyph face `face`, in
hundred-thousandths of an em. The font is that of the face. For a character that the font does not
have, it is the font that the cascade of CoreText picks. The result is `0xFFFFFFFF` when no font has
it (`c/ideil_gui_pxplay.c`). Main thread. -/
@[extern "ideil_gui_glyph_advance"] opaque rlGlyphAdvance (face cp : UInt32) : IO UInt32
/-- Each canvas tile of `rlTiles` is drawn moved by (`dx`, `dy`) hundredths of a point. These are
signed words, as `subWord` packs them (the test hook `guiTileShift`, `c/ideil_gui_tiles.c`). Sets C
state only. -/
@[extern "ideil_gui_tile_shift"] opaque rlTileShift (dx dy : UInt32) : IO Unit
/-- Appends a text op: `text` in the UI font at (`x`, `y`) points (the line box's top-left), em
`size` points, `weight` (≥ 600 bold). Main thread. -/
@[extern "ideil_gui_px_text"]
opaque rlPxText (x y : UInt32) (text : @& String) (size weight color : UInt32) : IO Unit
/-- Adds an op that names a string:

* `kind` 9: the PNG at `path`, stretched into the rectangle `x y w h` (points);
* `kind` 14: the stored mask with key `path`, tinted `color`. Its top-left is at (`x`, `y`)
  hundredths of a point (signed words, `subWord`).

Main thread. -/
@[extern "ideil_gui_px_image"]
opaque rlPxImage (path : @& String) (x y w h kind color : UInt32) : IO Unit
/-- Stores the RGBA pixels `px` (`w × h`) under `key`, at `pct / 100` device pixels a point
(`c/ideil_gui_imgmem.c`). -/
@[extern "ideil_gui_image_mem_put"]
opaque rlImageMemPut (key : @& String) (px : @& ByteArray) (w h pct : UInt32) : IO Unit
/-- True if the image store holds `key`. -/
@[extern "ideil_gui_image_mem_has"] opaque rlImageMemHas (key : @& String) : IO Bool
/-- The masks that the image store holds, their bytes, and the masks evicted and refused after the
start (four numbers). -/
@[extern "ideil_gui_image_mem_stats"] opaque rlImageMemStats : IO (Array UInt32)
/-- The editor row's text baseline below the cell's top, in hundredths of a device pixel
(`c/ideil_gui_monotext.c`). Main thread. -/
@[extern "ideil_gui_mono_base_x100"] opaque rlMonoBase : IO UInt32
/-- The width of `text` in the UI font at `size` points and `weight`, in hundredths of a point.
Main thread. -/
@[extern "ideil_gui_ui_measure"] opaque rlUiMeasure (text : @& String) (size weight : UInt32) :
    IO UInt32
/-- For `Ideil.UI.UiMetrics`: the line box height, then the advance of each character of `text`,
in hundredths of a point. Main thread. -/
@[extern "ideil_gui_ui_advances"] opaque rlUiAdvances (text : @& String) (size weight : UInt32) :
    IO (Array UInt32)
/-- Loads the Codicons font from `path`. The result is `false` for an empty path or a missing file.
Then the shell draws text instead of icons. Main thread. -/
@[extern "ideil_gui_icons_load"] opaque rlIconsLoad (path : @& String) : IO Bool

/-! ### The composed window (`c/ideil_gui_tiles.c`, `c/ideil_gui_win.c`, `c/ideil_gui_image.c`) -/

/-- The canvas tile by tile: 6 words for each tile, the source cells (col, row, cols, rows) and the
destination point (x, y). Empty means the full canvas at the origin. Kept until the next call. It
is called from the Lean thread only. The store is read inside the main-thread job of `rlEnd`, for
which that thread waits. -/
@[extern "ideil_gui_tiles"] opaque rlTiles (ts : @& Array UInt32) : IO Unit
/-- The text cursor of the next frame at window point (`x`, `y`), 2 points wide. Main thread. -/
@[extern "ideil_gui_cursor_pt"] opaque rlCursorPt (x y : UInt32) : IO Unit
/-- Resizes the window to `w × h` points. The canvas is cleared, and the caller paints everything
again. Main thread. -/
@[extern "ideil_gui_set_window"] opaque rlSetWindow (w h : UInt32) : IO Unit
/-- Empties the decoration store (cell lines and boxes, replayed after the canvas). Main
thread. -/
@[extern "ideil_gui_deco_clear"] opaque rlDecoClear : IO Unit

/-! ### Menus and panels (`c/ideil_gui_menu.m`, `c/ideil_gui_open.m`) -/

/-- Builds the full macOS menu bar from the lines of `IdeilGui.Menu.encode`, and replaces the
previous one. Main thread. -/
@[extern "ideil_gui_menu_build"] opaque rlMenuBuild (items : @& Array String) : IO Unit
/-- The ids of the menu items fired after the last call, in order (bit 16: fired from its key
equivalent, `IdeilGui.Menu.keyFlag`). Reads a locked queue. Any thread. -/
@[extern "ideil_gui_menu_poll"] opaque rlMenuPoll : IO (Array Nat)
/-- The native Open Folder (`folder`) or Open File panel, which starts in `startDir`. It runs as a
modal panel on the main thread, and the Lean thread waits. The result is the chosen path, or `""`
when canceled. -/
@[extern "ideil_gui_pick_path"] opaque rlPickPath (folder : Bool) (startDir : @& String) : IO String
/-- The paths of the documents sent to the running app after the last call. They come from
`open -a IDEiL x`, or a drop on the Dock or the Finder (the open-documents Apple Event). The first
call installs the event handler. Any thread. -/
@[extern "ideil_gui_open_poll"] opaque rlOpenPoll : IO (Array String)

/-! ### Web tabs (`c/ideil_gui_webview*.m`, `c/ideil_gui_webeval.m`, `c/ideil_gui_webtest.m`)

One `WKWebView` for each tab id. Rectangles are in window points from the top-left. -/

/-- Shows tab `id` docked in the main window at `x y w h` points. The first call makes the view and
loads `url`. Main thread. -/
@[extern "ideil_gui_webview_show"]
opaque rlWvShow (id : UInt32) (url : @& String) (x y w h : UInt32) : IO Unit
/-- Hides docked tab `id`. The editor gets the keys back. Main thread. -/
@[extern "ideil_gui_webview_hide"] opaque rlWvHide (id : UInt32) : IO Unit
/-- Holes in the view of tab `id` where the pixel overlays of IDEiL are (`rects`: x y w h for each
hole, points). With `modal` 1, the editor also takes the keys back. Empty means no holes. Main
thread. -/
@[extern "ideil_gui_webview_holes"]
opaque rlWvHoles (id : UInt32) (rects : @& Array Nat) (modal : UInt32) : IO Unit
/-- Destroys tab `id`'s view and, when detached, its window. Main thread. -/
@[extern "ideil_gui_webview_close"] opaque rlWvClose (id : UInt32) : IO Unit
/-- Loads `url` in tab `id`. Main thread. -/
@[extern "ideil_gui_webview_load"] opaque rlWvLoad (id : UInt32) (url : @& String) : IO Unit
/-- The navigation and focus of tab `id`:

* `back`, `forward`, `reload`, `focus`, `blur`;
* `main`: raise the editor window and give it the keys;
* `refocus`: the page takes the keys back after an overlay.

Main thread. -/
@[extern "ideil_gui_webview_go"] opaque rlWvGo (id : UInt32) (verb : @& String) : IO Unit
/-- Runs the script `js` in tab `id`'s page (a tab without a view: nothing). Main thread. -/
@[extern "ideil_gui_webview_eval"] opaque rlWvEval (id : UInt32) (js : @& String) : IO Unit
/-- A test hook. It runs the page query `js` (a JavaScript expression or a native `@verb`,
`IdeilGui.WebTest`) in tab `id`. The answer comes later as the event
`evalr\t<id>\t<tag>\t<answer>`. Main thread. -/
@[extern "ideil_gui_webview_query"] opaque rlWvQuery (id : UInt32) (tag js : @& String) : IO Unit
/-- A test hook (the `c/ideil_gui_testhooks.c` of the test build). The stand-in of the product does
nothing. In one call, it queues these items for tab `id`:

* `n` lines that the script of a page can cause in bulk;
* then a press in its page and a jump to `link`.

Thus no frame drains the web queue between them. -/
@[extern "ideil_gui_webview_flood"] opaque rlWvFlood (id n : UInt32) (link : @& String) : IO Unit
/-- Moves tab `id` into its own window titled `title`. When the window is new, it is made and loads
`url`. When the tab is already detached, the window is raised. Main thread. -/
@[extern "ideil_gui_webview_detach"] opaque rlWvDetach (id : UInt32) (title url : @& String) :
    IO Unit
/-- Takes tab `id` out of its window. The next `rlWvShow` docks it in the main window. Main thread.
-/
@[extern "ideil_gui_webview_dock"] opaque rlWvDock (id : UInt32) : IO Unit
/-- Writes the page of tab `id` as a PNG at `path` (point size). The result is `false` when the tab
has no visible view or the snapshot failed. Waits at most 3 s. Main thread. -/
@[extern "ideil_gui_webview_snapshot"] opaque rlWvSnapshot (id : UInt32) (path : @& String) :
    IO Bool
/-- The queued events of the web views after the last call, as `kind\tid\targ` lines in order. Reads
a synchronized queue. Any thread. -/
@[extern "ideil_gui_webview_poll"] opaque rlWvPoll : IO (Array String)
/-- The event loop of the viewer mode (`ideil-gui --viewer`, no raylib window). It runs the Cocoa
event loop for `ms` milliseconds, and starts the application on the first call. Main thread. -/
@[extern "ideil_gui_webview_pump"] opaque rlWvPump (ms : UInt32) : IO Unit
/-- Draws the PNG `over` into the PNG `base` at the rectangle `x y w h` (device pixels, scaled), and
saves it in place. This puts the snapshot of a web page over a window shot. With `same`, it uses
only the rectangle `x y w h` of `over` itself. This puts the window shot back where a page has a
hole. CPU images only. Any thread. The result is `true` when done. -/
@[extern "ideil_gui_shot_overlay"]
opaque rlShotOverlay (base over : @& String) (same : Bool) (x y w h : UInt32) : IO Bool
/-- Appends one cell decoration (at most 4096), as `packDeco` packs a `Deco`. Main thread. -/
@[extern "ideil_gui_deco"]
opaque rlDeco (kind a b c d e color flags : UInt32) : IO Unit
/-- Empties the frame's image list (image tabs, replayed after the decorations). Main thread. -/
@[extern "ideil_gui_image_clear"] opaque rlImageClear : IO Unit
/-- Adds one image of the frame (at most 64). It is the picture stored as `key` (`rlImagePut`) in
the rectangle `x y w h`, at `scale` percent (bits 0–14). The rectangle is in cells, or in points
with `scale` bit 15. The result is `true` when that key is stored. Else nothing is drawn for it
until it is. Main thread. -/
@[extern "ideil_gui_image"] opaque rlImage (key : @& String) (x y w h scale : UInt32) : IO Bool
/-- Decodes `bytes` (the bytes of an image file as the shell read them and calculated their hash) as
the format of extension `ext`. It stores the picture as `key`, unless that key is already stored.
Bytes that do not decode store no picture. Main thread. -/
@[extern "ideil_gui_image_put"]
opaque rlImagePut (key ext : @& String) (bytes : @& ByteArray) : IO Unit

/-! ### The backend's state -/

/-- A full-window shot requested in this frame, by path. The shown web pages are drawn into it after
`endFrame`. -/
initialize shotPending : IO.Ref (Option String) ← IO.mkRef none

/-- The cell size in device pixels (from the font metrics), to change mouse pixels into cells. -/
initialize cellSize : IO.Ref (Nat × Nat) ← IO.mkRef (10, 20)
/-- The cell under the pointer, from the last mouse batch. -/
initialize pointerCell : IO.Ref (Option (Nat × Nat)) ← IO.mkRef none
/-- The pointer in window points, from the last mouse batch. -/
initialize pointerPoint : IO.Ref (Option (Nat × Nat)) ← IO.mkRef none
/-- Set when the window moved or changed size under a still pointer that is now outside it.
`Backend.pointerLeft` reads and clears it. -/
initialize pointerLeftRef : IO.Ref Bool ← IO.mkRef false
/-- The status band's height in points (0: the status bar is the last cell row). -/
initialize bandPt : IO.Ref Nat ← IO.mkRef 0
/-- The points that the composed layout adds to the cell grid (`Backend.setGrid`). It is `none`
until the first composed frame. -/
initialize gridExtra : IO.Ref (Option (Nat × Nat)) ← IO.mkRef none
/-- The grid that a script asked for with `resize <cols> <rows>`, and a count. The count is the
number of times that the window was sized for that grid after the layout last had it. It is `none`
without one. It is also `none` after the script sizes the window in points. -/
initialize scriptGrid : IO.Ref (Option (Nat × Nat × Nat)) ← IO.mkRef none
/-- The targets file's last lines (the file is written only when they change). -/
initialize targetsRef : IO.Ref (Array String) ← IO.mkRef #[]

/-- This instance takes in-process presses from outside (the `guiInject` hook of the test build). It
is `none` until IDEiL first asks. -/
initialize drivenRef : IO.Ref (Option Bool) ← IO.mkRef none
/-- A scripted `resize <cols> <rows>` that came before the first composed frame, when the extras of
the layout are not known yet. It is applied after they are known. -/
initialize pendingResize : IO.Ref (Option (Nat × Nat)) ← IO.mkRef none

/-- The named-targets file `$TMPDIR/ideil-gui-targets-<pid>.txt`, which
`scripts/mac-drive.sh target` reads. -/
def targetsPath : IO String := do
  let dir := (← IO.getEnv "TMPDIR").getD "/tmp"
  let dir := Ideil.Core.Path.withSlash dir
  return s!"{dir}ideil-gui-targets-{← IO.Process.getPID}.txt"
/-- The geometry file `$TMPDIR/ideil-gui-geometry-<pid>.txt` of scripted runs (`driver`). -/
def geometryPath : IO String := do
  let dir := Ideil.Core.Path.withSlash ((← IO.getEnv "TMPDIR").getD "/tmp")
  return s!"{dir}ideil-gui-geometry-{← IO.Process.getPID}.txt"

/-- This process's files in `$TMPDIR` (the targets and the geometry file) removed: at the
backend's shutdown, before a failed `expect` exits, and before `main` exits. -/
def removeProcessFiles : IO Unit := do
  for p in [← targetsPath, ← geometryPath] do
    try IO.FS.removeFile p catch _ => pure ()

/-- The palette of the theme (`IdeilGui.Palette.ofTheme`, or `Palette.legacy` until the loop sets
it). -/
initialize paletteRef : IO.Ref (Array UInt32) ← IO.mkRef Palette.legacy
/-- The clear color (the editor background of the theme) and the color of the text cursor, both
`0xRRGGBBAA` (`c/ideil_gui_win.c`). Main thread. -/
@[extern "ideil_gui_set_colors"] opaque rlSetColors (clear cursor : UInt32) : IO Unit
/-- The left inset of the unified title bar for the traffic lights, in points. It is 0 with the
native title bar or in full screen (`c/ideil_gui_titlebar.m`). Main thread. -/
@[extern "ideil_gui_title_inset"] opaque rlTitleInset : IO UInt32
/-- The controls of IDEiL in the title row (x y w h points for each rectangle). A press there goes
to IDEiL. A press in a different place on the row drags the window. Main thread. -/
@[extern "ideil_gui_title_nodrag"] opaque rlTitleNoDrag (rects : @& Array Nat) : IO Unit
/-- True if the window is the key window. Main thread. -/
@[extern "ideil_gui_window_focused"] opaque rlWindowFocused : IO Bool

/-- True if the window is drawn focused. This is `rlWindowFocused`, except in the test build. There,
a scripted run (the `guiScript` hook) counts as focused, for repeatable shots. The `guiUnfocused`
hook asks for the inactive look (`Ideil.Rt.TestHooks`). -/
def windowFocused : IO Bool := do
  if ← Ideil.Rt.TestHooks.flag .guiUnfocused then return false
  if ((← Ideil.Rt.TestHooks.get .guiScript).filter (!·.isEmpty)).isSome then return true
  rlWindowFocused
/-- The title-row rectangles last sent to `rlTitleNoDrag` (sent again only when they change). -/
initialize noDragRef : IO.Ref (Array Nat) ← IO.mkRef #[]

/-- The bundled Codicons font. It is the first of these:

* `IDEIL_CODICONS` (`off`: none);
* next to the app (`IDEiL.app/Contents/Resources/codicon.ttf`);
* in the source tree (`vendor/codicons/codicon.ttf` from `.lake/build/bin`).

The result is `""` when none is found. -/
def codiconPath : IO String := do
  if let some p ← IO.getEnv "IDEIL_CODICONS" then return if p == "off" then "" else p
  let exe ← IO.appPath
  let dir := exe.parent.getD "."
  for c in
    [dir / ".." / "Resources" / "codicon.ttf",
    dir / ".." / ".." / ".." / "vendor" / "codicons" / "codicon.ttf"] do
    if ← c.pathExists then return c.toString
  return ""

/-- The logo mark of the Welcome page, found as for `codiconPath`. It is the first of these:

* `IDEIL_LOGO` (`off`: none);
* next to the app (`IDEiL.app/Contents/Resources/logo.png`);
* in the build folder (`.lake/build/art/logo.png`, drawn by the Lake target `ideil-art-logo`,
  from `.lake/build/bin`). -/
def logoPath : IO String := do
  if let some p ← IO.getEnv "IDEIL_LOGO" then return if p == "off" then "" else p
  let dir := (← IO.appPath).parent.getD "."
  for c in [dir / ".." / "Resources" / "logo.png", dir / ".." / "art" / "logo.png"] do
    if ← c.pathExists then return c.toString
  return ""

/-- The store of the drawn file icons (`IdeilGui.FileIconStore`), found as for `logoPath`. It is the
first of these:

* `IDEIL_FILE_ICONS` (`off`: none);
* next to the app (`IDEiL.app/Contents/Resources/file-icons.bin`);
* in the build folder (`.lake/build/art/file-icons.bin`, the Lake target `ideil-art-icons`). -/
def fileIconsPath : IO String := do
  if let some p ← IO.getEnv "IDEIL_FILE_ICONS" then return if p == "off" then "" else p
  let dir := (← IO.appPath).parent.getD "."
  for c in [dir / ".." / "Resources" / "file-icons.bin", dir / ".." / "art" / "file-icons.bin"] do
    if ← c.pathExists then return c.toString
  return ""

/-- The directory of the KaTeX fonts, in which IDEiL draws the formulas of LeAnTeX. It is found as
for `codiconPath`:

* `katex/fonts` next to the app (`IDEiL.app/Contents/Resources/katex/fonts`);
* in the source tree (`vendor/katex/fonts` from `.lake/build/bin`).

The result is `""` when there is none. -/
def mathFontsDir : IO String := do
  let dir := (← IO.appPath).parent.getD "."
  for c in [dir / ".." / "Resources" / "katex", dir / ".." / ".." / ".." / "vendor" / "katex"] do
    if ← (c / "fonts" / "KaTeX_Main-Regular.woff2").pathExists then return (c / "fonts").toString
  return ""

/-- With `IDEIL_WEB_TRACE=1`, each web view call and event on stderr as
`web <monotonic ms> <kind>\t<arg>` (the GUI smoke test's check, the load times). -/
def webTrace (l : String) : IO Unit := do
  if (← IO.getEnv "IDEIL_WEB_TRACE") == some "1" then IO.eprintln s!"web {← IO.monoMsNow} {l}"

private def natPair (p : UInt32 × UInt32) : Nat × Nat := (p.1.toNat, p.2.toNat)

/-! ### Colors and decorations -/

/-- The default text color of palette `p` (`IdeilGui.Palette` layout). -/
def defaultFg (p : Array UInt32) : UInt32 := p.getD 0 (Palette.legacy.getD 0 0)
/-- The default background of palette `p`, also the clear color of the window. -/
def defaultBg (p : Array UInt32) : UInt32 := p.getD 1 (Palette.legacy.getD 1 0)

/-- `c` as `0xRRGGBBAA`:

* `default` is `dflt`;
* the 16 colors and `idx` 0–15 are the ANSI colors of the theme;
* a higher `idx` is the xterm 6×6×6 cube and gray ramp;
* `rgb` is as it is. -/
def rgba (p : Array UInt32) (c : Color) (dflt : UInt32) : UInt32 :=
  Palette.word (p.extract 4 20) c dflt

/-- `(fg, bg, flags)` of a cell style for `rlRun`, with `reverse` swapped. In the flags, bit 0 is
bold and bit 1 is underline (italic is not drawn). -/
def resolve (p : Array UInt32) (s : Style) : UInt32 × UInt32 × UInt32 :=
  let fg := rgba p s.fg (defaultFg p)
  let bg := rgba p s.bg (defaultBg p)
  let (fg, bg) := if s.reverse then (bg, fg) else (fg, bg)
  (fg, bg, (if s.bold then 1 else 0) ||| (if s.underline then 2 else 0))

/-- The C side's number of a decoration edge. -/
def edgeCode : Edge → UInt32
  | .top => 0 | .bottom => 1 | .left => 2 | .right => 3

/-- The color of the decoration line when a `Deco` says `default`: the `chrome.borderLine` of the
theme. -/
def decoDefault (p : Array UInt32) : UInt32 := p.getD 3 (Palette.legacy.getD 3 0)

/-- `Deco` as `(kind a b c d e color flags)` of `rlDeco`, in cells:

* kind 0: a horizontal line (row, col, length, edge);
* kind 1: a vertical line (col, row, length, edge);
* kind 2: a box;
* kind 3: a filled box (x, y, w, h, corner radius in points).

In the flags, bit 0 is thick, and bit 1 is the top corners only. -/
def packDeco (p : Array UInt32) :
    Deco → UInt32 × UInt32 × UInt32 × UInt32 × UInt32 × UInt32 × UInt32 × UInt32
  | .hline r c n e col t =>
      (0, r.toUInt32, c.toUInt32, n.toUInt32, edgeCode e, 0, rgba p col (decoDefault p),
      if t then 1 else 0)
  | .vline c r n e col t =>
      (1, c.toUInt32, r.toUInt32, n.toUInt32, edgeCode e, 0, rgba p col (decoDefault p),
      if t then 1 else 0)
  | .box x y w h col rad cs => (2, x.toUInt32, y.toUInt32, w.toUInt32, h.toUInt32, rad.toUInt32,
      rgba p col (decoDefault p), if cs == .top then 2 else 0)
  | .boxFill x y w h col rad => (3, x.toUInt32, y.toUInt32, w.toUInt32, h.toUInt32, rad.toUInt32,
      rgba p col (defaultBg p), 0)

/-! ### Cells and the window size -/

/-- The cell in device pixels for the editor font at `pt` points. It is the advance from the metrics
`m` of the font, and the line height `lineHeightPt pt` × the DPI scale. -/
def cellFor (pt : Nat) (m : UInt32 × UInt32) : IO (Nat × Nat) := do
  let k := (← rlDpiScale).toNat
  let (w, _) := cellOf (natPair m)
  return (w, max 1 (lineHeightPt pt * k / 100))

/-- The window's cell rows for the reducer's `rows`: one fewer when the status bar is the pixel
band under the grid. -/
def gridRowsOf (rows : Nat) : IO Nat := do
  return if (← bandPt.get) > 0 then rows - min rows 1 else rows

/-- Resizes the window to `cols × rows` cells at the current cell size. With the composed layout,
the window is the one that the layout uses for that grid. The grid follows the window, so the
window gets the points of that many cells and what the layout has next to them. Before the first
composed frame of a pixel-chrome window, the request waits for the layout (`pendingResize`). -/
def resizeCells (cols rows : Nat) : IO Unit := do
  let (cw, ch) ← cellSize.get
  match ← gridExtra.get with
  | some (ew, eh) =>
    let k := max 1 (← rlDpiScale).toNat
    let (w, h) := (cols * cw * 100 / k + ew, rows * ch * 100 / k + eh)
    rlSetWindow w.toUInt32 h.toUInt32
  | none =>
    if (← bandPt.get) > 0 then pendingResize.set (some (cols, rows))
    else
      rlSetCell cw.toUInt32 ch.toUInt32 cols.toUInt32
          (← gridRowsOf rows).toUInt32 (← bandPt.get).toUInt32

/-! ### The backend -/

/-- The raylib backend. `font` is the path of the `.ttf` or `.ttc` of the editor font (empty:
Menlo), with the built-in fallback fonts after it. `chrome` turns on the pixel chrome.
`IDEIL_PX_CHROME=off` at start turns it off, and then the status bar is a cell row. -/
def backend (font : String := "") (chrome : Bool := true) : Backend where
  init cols rows cw ch title := do
    let font := if font.isEmpty then "/System/Library/Fonts/Menlo.ttc" else font
    rlInit cols.toUInt32 rows.toUInt32 cw.toUInt32 ch.toUInt32 editorFontPt.toUInt32 title font
    let (w, h) ← cellFor editorFontPt (← rlFontMetrics)
    cellSize.set (w, h)
    if chrome then bandPt.set statusBarPt
    discard <| rlIconsLoad (← codiconPath)
    -- the test hook `guiTileShift`: `dx,dy` in hundredths of a point
    if let some v ← Ideil.Rt.TestHooks.get .guiTileShift then
      if let [a, b] := (v.splitOn ",").map (·.trimAscii.toString.toInt?) then
        if let (some dx, some dy) := (a, b) then rlTileShift (subWord dx) (subWord dy)
    rlSetCell w.toUInt32 h.toUInt32 cols.toUInt32
        (← gridRowsOf rows).toUInt32 (← bandPt.get).toUInt32
  beginFrame := rlBegin
  drawRun c r t st := do
    let (fg, bg, fl) := resolve (← paletteRef.get) st
    -- Flags bit 3: a lone double-width character (CJK; `Render.splitRun` sends each as its own
    -- run), drawn across two cells.
    let wide := match t.toList with | [ch] => Ideil.Term.charWidth ch == 2 | _ => false
    rlRun c.toUInt32 r.toUInt32 t fg bg (fl ||| if wide then 8 else 0)
  drawCursor c r := rlCursor c.toUInt32 r.toUInt32
  endFrame := do
    rlEnd
    -- A window shot gets each shown web page's snapshot at its rectangle: the GL framebuffer does
    -- not contain the native views.
    if let some p ← shotPending.modifyGet (·, none) then
      let k := (← rlDpiScale).toNat
      let px (v : Nat) : UInt32 := (v * k / 100).toUInt32
      -- the window shot as drawn, for the pages' holes (an overlay's box: the window shows there)
      let gl := s!"{p}.gl.png"
      let holes ← Probe.webHoles.get
      let shown ← Probe.webShown.get
      let anyHole := holes.any fun (i, hs) => !hs.isEmpty && shown.any (·.1 == i)
      if anyHole then try IO.FS.writeBinFile gl (← IO.FS.readBinFile p) catch _ => pure ()
      for (i, x, y, w, h) in shown do
        let tmp := s!"{p}.web{i}.png"
        if ← rlWvSnapshot i.toUInt32 tmp then
          discard <| rlShotOverlay p tmp false (px x) (px y) (px w) (px h)
          try IO.FS.removeFile tmp catch _ => pure ()
          let hs := ((holes.find? (·.1 == i)).map (·.2)).getD #[]
          for j in [0:hs.size / 4] do
            -- the hole's part inside the page
            let (hx, hy) := (max x hs[4 * j]!, max y hs[4 * j + 1]!)
            let (ex, ey) := (min (x + w) (hs[4 * j]! + hs[4 * j + 2]!),
              min (y + h) (hs[4 * j + 1]! + hs[4 * j + 3]!))
            if hx < ex && hy < ey then
              discard <| rlShotOverlay p gl true (px hx) (px hy) (px (ex - hx)) (px (ey - hy))
      if anyHole then try IO.FS.removeFile gl catch _ => pure ()
  drawOnly := rlPresentOnly
  setLiveHook := rlLiveSet
  frameWanted := rlDynPending
  warmGlyphs := rlMonoWarm
  idle ms := rlIdle ms.toUInt32
  gatherInput := rlPollEvents
  setAppearance := rlSetAppearance
  systemLight := return some (← rlSystemLight)
  pollEvents := return Keys.decode (← rlPoll)
  shouldClose := rlShouldClose
  size := do
    let (w, h) ← rlRenderSize
    let (cw, ch) ← cellSize.get
    -- The status band, in device pixels, counts as the last row.
    let band := (← bandPt.get) * (← rlDpiScale).toNat / 100
    return (w.toNat / max cw 1,
        if band > 0 then (h.toNat - min h.toNat band) / max ch 1 + 1 else h.toNat / max ch 1)
  shutdown := do
    rlClose
    removeProcessFiles
  pollInput := return Keys.decodeEvents (← rlPoll)
  pollMouse := do
    let (cw, ch) ← cellSize.get
    -- The C side's marker: the window moved under a still pointer, which is now outside it.
    let (words, left) := Mouse.takeLeft (← rlMouse)
    if left then
      pointerPoint.set none
      pointerLeftRef.set true
    -- Points for the pixel chrome; a pointer in the status band is on the status row.
    let k := (← rlDpiScale).toNat
    let (_, rh) ← rlRenderSize
    let band := (← bandPt.get) * k / 100
    let rows :=
      if band > 0 then (rh.toNat - min rh.toNat band) / max ch 1 + 1 else rh.toNat / max ch 1
    let ms :=
      Mouse.decodePt cw ch k
        (if band > 0 then some (rh.toNat - min rh.toNat band, rows - 1) else none) words
    if let some m := ms.back? then
      pointerCell.set (some (m.col, m.row))
      pointerPoint.set m.pt
    else if let some p := Mouse.pointerOf cw ch words then pointerCell.set (some p)
    return ms
  getClipboard := do
    let t ← rlClipboardGet
    return if t.isEmpty then none else some t
  setClipboard t := rlClipboardSet t
  setTitle t := rlSetTitle t
  setCursorShape c := rlSetCursor c.code
  pointer := pointerCell.get
  -- The cell in use (the line height follows the em, not the font's own metrics).
  fontMetrics := do let (w, h) ← cellSize.get; return (w * 100, h * 100)
  setFontSize px := do
    let k := (← rlDpiScale).toNat
    -- `px` is the em in points; the font is loaded at device pixels.
    let (w, h) ← cellFor px (← rlSetFontSize (px * k / 100).toUInt32)
    cellSize.set (w, h)
    rlSetCell w.toUInt32 h.toUInt32 0 0 0
    return (w * 100, h * 100)
  dpiScale := return (← rlDpiScale).toNat
  decoClear := rlDecoClear
  drawDeco d := do
    let (k, a, b, c, e4, e5, col, fl) := packDeco (← paletteRef.get) d
    rlDeco k a b c e4 e5 col fl
  buildMenu items := rlMenuBuild items
  pollMenu := rlMenuPoll
  pickPath folder dir := do
    let p ← rlPickPath folder dir
    return if p.isEmpty then none else some p
  hasDialogs := return !(← Ideil.Rt.TestHooks.flag .guiNoDialogs)
  pollOpen := rlOpenPoll
  imageClear := rlImageClear
  drawImage d := do
    let stored ← rlImage d.key d.x.toUInt32 d.y.toUInt32 d.w.toUInt32 d.h.toUInt32
      (d.scalePct.toUInt32 ||| if d.pt then 0x8000 else 0)  -- bit 15: points
    -- the picture is decoded from the bytes the probe hashed (`ImageStore`), never read again
    unless stored do
      if let some b ← Ideil.UI.ImageStore.find? d.key then
        let ext := "." ++ ((d.key.splitOn ".").getLast?.getD "png")
        rlImagePut d.key ext b
  mathFonts := mathFontsDir
  webViewShow i url x y w h := do
    webTrace s!"show\t{i}\t{url}\t{x} {y} {w} {h}"
    Probe.webShown.modify fun a => (a.filter (·.1 != i)).push (i, x, y, w, h)
    rlWvShow i.toUInt32 url x.toUInt32 y.toUInt32 w.toUInt32 h.toUInt32
  webViewHide i :=
    do webTrace s!"hide\t{i}"; Probe.webShown.modify (·.filter (·.1 != i)); rlWvHide i.toUInt32
  webViewHoles i hs m := do
    Probe.webHoles.modify fun a => (a.filter (·.1 != i)).push (i, hs)
    rlWvHoles i.toUInt32 hs (if m then 1 else 0)
  webViewClose i := do
    webTrace s!"close\t{i}"; Probe.webShown.modify (·.filter (·.1 != i))
    Probe.webHoles.modify (·.filter (·.1 != i)); rlWvClose i.toUInt32
  webViewLoad i url := do webTrace s!"load\t{i}\t{url}"; rlWvLoad i.toUInt32 url
  webViewGo i v := do webTrace s!"go\t{i}\t{v}"; rlWvGo i.toUInt32 v
  webViewDetach i t url :=
    do
      webTrace s!"detach\t{i}"; Probe.webShown.modify (·.filter (·.1 != i))
      rlWvDetach i.toUInt32 t url
  webViewDock i := do webTrace s!"dock\t{i}"; rlWvDock i.toUInt32
  webViewEval i tag js := do webTrace s!"eval\t{i}\t{tag}"; rlWvEval i.toUInt32 js
  webViewSnapshot i p := rlWvSnapshot i.toUInt32 p
  webViewPoll := do
    let ls ← rlWvPoll
    for l in ls do webTrace l; Probe.noteWebLine l
    -- The answers to a script's page queries stay in the shell (`IdeilGui.Probe`).
    return ls.filter (!·.startsWith "evalr\t")
  pixelChrome := chrome
  chromeClear := rlPxClear
  chromeStats := do
    let a ← rlPxStats
    return ((a.getD 0 0).toNat, (a.getD 1 0).toNat, (a.getD 2 0).toNat)
  drawUiText x y t size col wt := rlPxText x.toUInt32 y.toUInt32 t size.toUInt32 wt.toUInt32 col
  measureUiText t size wt := return (← rlUiMeasure t size.toUInt32 wt.toUInt32).toNat
  uiAdvances cs size wt := return (← rlUiAdvances cs size.toUInt32 wt.toUInt32).map (·.toNat)
  drawRectPx x y w h col := rlPxOp 0 x.toUInt32 y.toUInt32 w.toUInt32 h.toUInt32 0 0 col 0
  drawRoundRectPx x y w h r col :=
    rlPxOp 0 x.toUInt32 y.toUInt32 w.toUInt32 h.toUInt32 r.toUInt32 0 col 0
  strokeRectPx x y w h r t col :=
    rlPxOp 1 x.toUInt32 y.toUInt32 w.toUInt32 h.toUInt32 r.toUInt32 t.toUInt32 col 0
  drawLinePx x0 y0 x1 y1 t col :=
    rlPxOp 2 x0.toUInt32 y0.toUInt32 x1.toUInt32 y1.toUInt32 t.toUInt32 0 col 0
  drawIcon cp x y size col := rlPxOp 4 x.toUInt32 y.toUInt32 size.toUInt32 0 0 0 col cp.toUInt32
  clipPx x y w h := rlPxOp 5 x.toUInt32 y.toUInt32 w.toUInt32 h.toUInt32 0 0 0 0
  unclipPx := rlPxOp 6 0 0 0 0 0 0 0 0
  iconsAvailable := return !(← codiconPath).isEmpty
  drawImagePx p x y w h := rlPxImage p x.toUInt32 y.toUInt32 w.toUInt32 h.toUInt32 9 0
  drawBitmapSub k x y col := rlPxImage k (subWord x) (subWord y) 0 0 14 col
  memPut k px w h dpi := rlImageMemPut k px w.toUInt32 h.toUInt32 dpi.toUInt32
  memHas k := rlImageMemHas k
  memStats := do
    let v ← rlImageMemStats
    let n (i : Nat) : Nat := (v[i]?.getD 0).toNat
    return (n 0, n 1, n 2, n 3)
  monoBase := return (← rlMonoBase).toNat
  drawRuleSub x y w h col := rlPxOp 10 (subWord x) (subWord y) w.toUInt32 h.toUInt32 0 0 col 0
  drawGlyphSub x y ch face size m col :=
    rlPxOp 11 (subWord x) (subWord y) size.toUInt32 face.toUInt32 (if m then 1 else 0) 0 col
      ch.toNat.toUInt32
  drawTileSub c r cs rs x y :=
    rlPxOp 12 c.toUInt32 r.toUInt32 cs.toUInt32 rs.toUInt32 (subWord x) (subWord y) 0 0
  shiftPx dx dy := rlPxOp 13 (subWord dx) (subWord dy) 0 0 0 0 0 0
  glyphFace f p := rlGlyphFace f.toUInt32 p
  glyphAdvance f ch := do
    let a ← rlGlyphAdvance f.toUInt32 ch.toNat.toUInt32
    return if a == 0xFFFFFFFF then none else some a.toNat
  logoPath := logoPath
  fileIconsPath := fileIconsPath
  windowPt := do
    let (w, h) ← rlRenderSize
    let k := max 1 (← rlDpiScale).toNat
    return (w.toNat * 100 / k, h.toNat * 100 / k)
  setStatusBand pt := bandPt.set pt
  pointerPt := pointerPoint.get
  setPointerPt p := pointerPoint.set p
  pointerLeft := pointerLeftRef.modifyGet fun l => (l, false)
  resolveColor c a fg := do  -- `default` and the 16 colours from the theme's palette
    let p ← paletteRef.get
    return (rgba p c (if fg then defaultFg p else defaultBg p) &&& 0xFFFFFF00) |||
      (min a 255).toUInt32
  chromeTilesMark := rlPxOp 7 0 0 0 0 0 0 0 0
  titleInset := return (← rlTitleInset).toNat
  windowFocused := windowFocused
  setWindowPt w h := rlSetWindow w.toUInt32 h.toUInt32
  shadowPx x y w h r bl col :=
    rlPxOp 8 x.toUInt32 y.toUInt32 w.toUInt32 h.toUInt32 r.toUInt32 bl.toUInt32 col 0
  setTitleNoDrag rs := do
    if rs == (← noDragRef.get) then return
    noDragRef.set rs
    rlTitleNoDrag rs
  setGrid cols rows w h := do
    gridExtra.set (some (w, h))
    if let some (c, r) ← pendingResize.modifyGet (·, none) then resizeCells c r
    else if let some (c, r, tries) ← scriptGrid.get then
      -- a script's grid: when a pane opened and the layout derives another one, the window is
      -- sized for the script's again (a few times at most: the window has a smallest size)
      if (c, r) == (cols, rows) then
        if tries != 0 then scriptGrid.set (some (c, r, 0))
      else if tries < 4 then
        scriptGrid.set (some (c, r, tries + 1))
        resizeCells c r
  -- an instance driven in-process from outside (the test build's `guiInject` hook: the guarded
  -- driver's `itap`, `targets`, `target`) has a reader of the named targets as a scripted run
  -- has; the hook is read once
  wantsTargets := do
    if let some d ← drivenRef.get then return d
    let d := ((← Ideil.Rt.TestHooks.get .guiInject).filter (!·.isEmpty)).isSome
    drivenRef.set (some d)
    return d
  setTargets ls := do
    if ls == (← targetsRef.get) then return
    targetsRef.set ls
    -- Written whole, then renamed over the old file: a reader never sees half of it.
    let p ← targetsPath
    let tmp := p ++ ".tmp"
    try IO.FS.writeFile tmp ("\n".intercalate ls.toList ++ "\n"); IO.FS.rename tmp p catch _ =>
      pure ()
  setTiles ts := rlTiles (ts.map (·.toUInt32))
  drawCursorPt x y := rlCursorPt x.toUInt32 y.toUInt32
  setPalette p := do
    paletteRef.set p
    rlSetColors (defaultBg p) (p.getD 2 (Palette.legacy.getD 2 0))

/-! ### Scripted runs -/

/-- The window geometry for `scripts/mac-drive.sh cell`:
`cellW cellH cols rows dpi renderW renderH band`. The values are these:

* the cell and render size in device pixels;
* `dpi` in percent, so points = pixels × 100 / dpi;
* `band`, the height of the status band in points, whose row is the last (0: none). -/
def geometryLine : IO String := do
  let (cw, ch) ← cellSize.get
  let (w, h) ← rlRenderSize
  let band := (← bandPt.get)
  let bandPx := band * (← rlDpiScale).toNat / 100
  let rows := if band > 0 then (h.toNat - min h.toNat bandPx) / max ch 1 + 1 else h.toNat / max ch 1
  return s!"{cw} {ch} {w.toNat / max cw 1} {rows} {(← rlDpiScale).toNat} {w} {h} {band}"

/-- The named targets of the frame that a shot `png` shows, written next to it as
`<png without .png>.targets.txt`. The first line is `#window <w> <h>` (the size of the picture in
points). Then come the lines of the targets file (`name x y w h` in points). The annotated
screenshots of the manual place their callouts from it. Nothing is written when the frame recorded
no targets. -/
def writeShotTargets (png : String) : IO Unit := do
  let ls ← targetsRef.get
  if ls.isEmpty then return
  let (w, h) ← rlRenderSize
  let dpi := max 1 (← rlDpiScale).toNat
  let stem := if png.endsWith ".png" then (png.dropEnd 4).toString else png
  let head := s!"#window {w.toNat * 100 / dpi} {h.toNat * 100 / dpi}"
  try IO.FS.writeFile (stem ++ ".targets.txt") ("\n".intercalate (head :: ls.toList) ++ "\n")
  catch _ => pure ()

/-- The `IdeilGui.Script` driver of the real window. It has these parts:

* full-window PNGs with the shown web pages drawn in, each with its named targets next to it
  (`writeShotTargets`). With the `guiShotCanvas` hook of the test build, it is the canvas. A
  relative path is taken in the folder of the `guiShotDir` hook, when that is set.
* `resize`, in cells or points;
* the geometry file `$TMPDIR/ideil-gui-geometry-<pid>.txt` (`geometryLine`);
* the page queries of `expect` and `web` steps.

A failed `expect` exits the process. -/
def driver : IO Script.Driver := do
  let canvas ← Ideil.Rt.TestHooks.flag .guiShotCanvas
  let shotDir := (← Ideil.Rt.TestHooks.get .guiShotDir).getD ""
  let place (p : String) : String :=
    if shotDir.isEmpty || p.startsWith "/" then p else (System.FilePath.mk shotDir / p).toString
  let shot (p : String) : IO Unit := do
    rlShot p canvas
    writeShotTargets p
    unless canvas do shotPending.set (some p)  -- the web pages are drawn in after `endFrame`
  return { shot := fun p => shot (place p), shotBeforeEnd := !canvas,
           resize := fun c r => do scriptGrid.set (some (c, r, 0)); resizeCells c r,
           resizePt := fun w h => do scriptGrid.set none; rlSetWindow w.toUInt32 h.toUInt32,
           geometry := some (← geometryPath, geometryLine), atExit := removeProcessFiles,
           probe := Probe.probe fun i tag js => rlWvQuery i.toUInt32 tag js,
           web := fun i tag js => rlWvQuery i.toUInt32 tag js, exitOnFail := true,
           flood := fun i n link => rlWvFlood i.toUInt32 n.toUInt32 link,
           stepBegins := Probe.bump }

end IdeilGui.Raylib
