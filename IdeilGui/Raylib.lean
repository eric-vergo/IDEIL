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
import IdeilGui.Probe  -- WP5-T1b
import Ideil.Core.Path

/-!
# raylib backend

Bindings to `c/ideil_gui.c`, `c/ideil_gui_input.c`, `c/ideil_gui_font.c` and
`c/ideil_gui_win.c` (see `docs/PURITY.md`); decorations (WP3-U1) are stored and replayed by the C side. HiDPI (WP2-P8): the canvas, the cells and the
mouse are in physical pixels; the font is loaded at points × the DPI scale and the cell size
comes from its metrics. The C side draws into an
off-screen render texture (the persistent canvas the renderer's diff assumes) and
presents it plus the cursor in `endFrame`. Colours are resolved here, in Lean:
the terminal's 16-colour palette, `reverse` swapped, as `0xRRGGBBAA`. Round 5 V2: every colour that
used to be a constant here or in C (default text / background, the clear colour, the cursor, the
decoration line, the 16 ANSI colours) comes from the theme (`IdeilGui.Palette`, `setPalette`).

Linking these needs raylib: only the `ideil-gui` executable references them.
-/

namespace IdeilGui.Raylib

open Ideil.Term

/-- Window of `cols × rows` cells of `cellW × cellH` points, the font at `fs` points. -/
@[extern "ideil_gui_init"]
opaque rlInit (cols rows cellW cellH fs : UInt32) (title : @& String) (font : @& String) : IO Unit
@[extern "ideil_gui_begin"] opaque rlBegin : IO Bool
@[extern "ideil_gui_run"]
opaque rlRun (col row : UInt32) (text : @& String) (fg bg flags : UInt32) : IO Unit
@[extern "ideil_gui_cursor"] opaque rlCursor (col row : UInt32) : IO Unit
@[extern "ideil_gui_end"] opaque rlEnd : IO Unit
/-- Round 6 A4: a live frame's end (`c/ideil_gui_live.m`): composed and swapped, no event poll. -/
@[extern "ideil_gui_present_only"] opaque rlPresentOnly : IO Unit
/-- Round 6 A4: the live frame, run on this thread from inside a window resize (`c/ideil_gui_live.m`). -/
@[extern "ideil_gui_live_set"] opaque rlLiveSet (f : IO Unit) : IO Unit
/-- F-2: wait up to `ms` for a Cocoa event, without taking it (`c/ideil_gui_idle.m`). -/
@[extern "ideil_gui_idle"] opaque rlIdle (ms : UInt32) : IO Bool
/-- F (QA6-112): the window appearance, light (Aqua) or dark, so the title bar follows the theme
(`c/ideil_gui_idle.m`). -/
@[extern "ideil_gui_set_appearance"] opaque rlSetAppearance (light : Bool) : IO Unit
/-- F-2: fallback glyphs wait for the next frame (`c/ideil_gui_glyphs.c`). -/
@[extern "ideil_gui_dyn_pending"] opaque rlDynPending : IO Bool
@[extern "ideil_gui_poll"] opaque rlPoll : IO (Array UInt32)
@[extern "ideil_gui_should_close"] opaque rlShouldClose : IO Bool
/-- The render size in pixels (QA-0: the cell grid is computed here, `size`). -/
@[extern "ideil_gui_size"] opaque rlRenderSize : IO (UInt32 × UInt32)
@[extern "ideil_gui_close"] opaque rlClose : IO Unit
/-- QA-0: `canvas = false`: save this frame's window framebuffer (cells, decorations, cursor, at
render resolution) as a PNG when `endFrame` presents it; `true`: save the canvas texture now
(the cells only, the pre-QA-0 shot, `IDEIL_GUI_SHOT_CANVAS=1`). -/
@[extern "ideil_gui_shot"] opaque rlShot (path : @& String) (canvas : Bool) : IO Unit
-- c/ideil_gui_input.c
@[extern "ideil_gui_mouse"] opaque rlMouse : IO (Array UInt32)
@[extern "ideil_gui_clipboard_get"] opaque rlClipboardGet : IO String
@[extern "ideil_gui_clipboard_set"] opaque rlClipboardSet (text : @& String) : IO Unit
@[extern "ideil_gui_set_title"] opaque rlSetTitle (title : @& String) : IO Unit
/-- DPI scale in percent (100 = 1x). -/
@[extern "ideil_gui_dpi_scale"] opaque rlDpiScale : IO UInt32
/-- Pointer shape: `CursorShape.code`. -/
@[extern "ideil_gui_set_cursor"] opaque rlSetCursor (kind : UInt32) : IO Unit
-- c/ideil_gui_font.c: (cell width, line height) × 100 in canvas pixels
@[extern "ideil_gui_font_metrics"] opaque rlFontMetrics : IO (UInt32 × UInt32)
@[extern "ideil_gui_set_font_size"] opaque rlSetFontSize (px : UInt32) : IO (UInt32 × UInt32)
-- c/ideil_gui_win.c: cell size in canvas pixels; `cols > 0` also resizes the window (round 5 V1: to
-- `cols × rows` cells plus `band` points: the status band under them)
@[extern "ideil_gui_set_cell"] opaque rlSetCell (cw ch cols rows band : UInt32) : IO Unit
-- round 5 V1 (c/ideil_gui_px.c, _ui.c, _icons.c): the pixel chrome store, the UI font, Codicons
@[extern "ideil_gui_px_clear"] opaque rlPxClear : IO Unit
@[extern "ideil_gui_px_op"] opaque rlPxOp (kind a b c d e f color s : UInt32) : IO Unit
@[extern "ideil_gui_px_text"]
opaque rlPxText (x y : UInt32) (text : @& String) (size weight color : UInt32) : IO Unit
/-- Round 6 A1b: a PNG stretched into a rect of points (`c/ideil_gui_px.c` kind 9). -/
@[extern "ideil_gui_px_image"] opaque rlPxImage (path : @& String) (x y w h : UInt32) : IO Unit
@[extern "ideil_gui_ui_measure"] opaque rlUiMeasure (text : @& String) (size weight : UInt32) :
    IO UInt32
@[extern "ideil_gui_ui_advances"] opaque rlUiAdvances (text : @& String) (size weight : UInt32) :
    IO (Array UInt32)
@[extern "ideil_gui_icons_load"] opaque rlIconsLoad (path : @& String) : IO Bool
-- round 5 V3 (c/ideil_gui_tiles.c): the canvas tile by tile, the cursor at a point, the window in points
@[extern "ideil_gui_tiles"] opaque rlTiles (ts : @& Array UInt32) : IO Unit
@[extern "ideil_gui_cursor_pt"] opaque rlCursorPt (x y : UInt32) : IO Unit
@[extern "ideil_gui_set_window"] opaque rlSetWindow (w h : UInt32) : IO Unit
-- c/ideil_gui_win.c (WP3-U1): the decoration store, replayed by `ideil_gui_end` after the blit
@[extern "ideil_gui_deco_clear"] opaque rlDecoClear : IO Unit
-- WP3-U3: the macOS menu bar (c/ideil_gui_menu.m)
@[extern "ideil_gui_menu_build"] opaque rlMenuBuild (items : @& Array String) : IO Unit
@[extern "ideil_gui_menu_poll"] opaque rlMenuPoll : IO (Array Nat)
/-- WP4-W1 (`c/ideil_gui_open.m`): the NSOpenPanel; `""` when cancelled. -/
@[extern "ideil_gui_pick_path"] opaque rlPickPath (folder : Bool) (startDir : @& String) : IO String
/-- F-1 (QA7-101, `c/ideil_gui_open.m`): the open-documents Apple Events' paths since the last call. -/
@[extern "ideil_gui_open_poll"] opaque rlOpenPoll : IO (Array String)
/-- Round 5 B8 (`c/ideil_gui_webview.m`, `_webview2.m`): web tabs. -/
@[extern "ideil_gui_webview_show"]
opaque rlWvShow (id : UInt32) (url : @& String) (x y w h : UInt32) : IO Unit
@[extern "ideil_gui_webview_hide"] opaque rlWvHide (id : UInt32) : IO Unit
-- round 5 V4
@[extern "ideil_gui_webview_holes"]
opaque rlWvHoles (id : UInt32) (rects : @& Array Nat) (modal : UInt32) : IO Unit
@[extern "ideil_gui_webview_close"] opaque rlWvClose (id : UInt32) : IO Unit
@[extern "ideil_gui_webview_load"] opaque rlWvLoad (id : UInt32) (url : @& String) : IO Unit
@[extern "ideil_gui_webview_go"] opaque rlWvGo (id : UInt32) (verb : @& String) : IO Unit
-- round 5 B9
@[extern "ideil_gui_webview_eval"] opaque rlWvEval (id : UInt32) (js : @& String) : IO Unit
/-- WP5-T1b (`c/ideil_gui_webtest.m`): a scripted page query; the answer comes back as an `evalr` event. -/
@[extern "ideil_gui_webview_query"] opaque rlWvQuery (id : UInt32) (tag js : @& String) : IO Unit
@[extern "ideil_gui_webview_detach"] opaque rlWvDetach (id : UInt32) (title url : @& String) :
    IO Unit
@[extern "ideil_gui_webview_dock"] opaque rlWvDock (id : UInt32) : IO Unit
@[extern "ideil_gui_webview_snapshot"] opaque rlWvSnapshot (id : UInt32) (path : @& String) :
    IO Bool
@[extern "ideil_gui_webview_poll"] opaque rlWvPoll : IO (Array String)
@[extern "ideil_gui_webview_pump"] opaque rlWvPump (ms : UInt32) : IO Unit
/-- Round 5 B8 (`c/ideil_gui_win.c`): draw PNG `over` into PNG `base` at a pixel rect. -/
@[extern "ideil_gui_shot_overlay"] opaque rlShotOverlay (base over : @& String) (x y w h : UInt32) :
    IO Bool
@[extern "ideil_gui_deco"]
opaque rlDeco (kind a b c d e color flags : UInt32) : IO Unit
-- c/ideil_gui_image.c (round 4 C3): the image list, replayed by `ideil_gui_end` after the decorations
@[extern "ideil_gui_image_clear"] opaque rlImageClear : IO Unit
@[extern "ideil_gui_image"] opaque rlImage (path : @& String) (x y w h scale : UInt32) : IO Unit

/-- Round 5 B8: the web tab views shown in the main window (id, rect in window points), for the
scripted shots' composite. -/
initialize webShown : IO.Ref (Array (Nat × Nat × Nat × Nat × Nat)) ← IO.mkRef #[]
/-- Round 5 B8: a full-window shot requested this frame (composited after `endFrame`). -/
initialize shotPending : IO.Ref (Option String) ← IO.mkRef none

/-- Cell size in canvas pixels (from the font metrics), for turning mouse pixels into cells. -/
initialize cellSize : IO.Ref (Nat × Nat) ← IO.mkRef (10, 20)
/-- The cell under the pointer, from the last mouse batch. -/
initialize pointerCell : IO.Ref (Option (Nat × Nat)) ← IO.mkRef none
/-- Round 5 V1: the pointer in window points, from the last mouse batch. -/
initialize pointerPoint : IO.Ref (Option (Nat × Nat)) ← IO.mkRef none
/-- Round 5 R (V-4): the window moved or resized under a still pointer now outside it (cleared
by `Backend.pointerLeft`). -/
initialize pointerLeftRef : IO.Ref Bool ← IO.mkRef false
/-- Round 5 V1: the status band's height in points (0: the status bar is the last cell row). -/
initialize bandPt : IO.Ref Nat ← IO.mkRef 0
/-- Round 5 V3: the points the composed layout adds to the grid (`Backend.setGridExtra`; `none`:
no pixel chrome yet, V1's band rule). -/
initialize gridExtra : IO.Ref (Option (Nat × Nat)) ← IO.mkRef none
/-- Round 5 V3: the targets file's last lines (written when they change). -/
initialize targetsRef : IO.Ref (Array String) ← IO.mkRef #[]
/-- Round 5 V3: a scripted `resize <cols> <rows>` before the first composed frame (the extras are
not known yet): applied when they are. -/
initialize pendingResize : IO.Ref (Option (Nat × Nat)) ← IO.mkRef none
/-- Round 5 V3: the last scripted grid and its window (`Backend.scriptGrid`). -/
initialize scriptGridRef : IO.Ref (Option (Nat × Nat × Nat × Nat)) ← IO.mkRef none

/-- Round 5 V3: `$TMPDIR/ideil-gui-targets-<pid>.txt` (`scripts/mac-drive.sh target`). -/
def targetsPath : IO String := do
  let dir := (← IO.getEnv "TMPDIR").getD "/tmp"
  let dir := Ideil.Core.Path.withSlash dir
  return s!"{dir}ideil-gui-targets-{← IO.Process.getPID}.txt"
/-- Round 5 V1: the editor font's em in points (zoom changes it; the line height follows). -/
initialize fontPt : IO.Ref Nat ← IO.mkRef editorFontPt
/-- Round 5 V2: the theme's palette (`IdeilGui.Palette.ofTheme`; `legacy` until the loop sets it). -/
initialize paletteRef : IO.Ref (Array UInt32) ← IO.mkRef Palette.legacy
/-- Round 5 V2: the clear colour (the editor background) and the cursor's (`c/ideil_gui_win.c`). -/
@[extern "ideil_gui_set_colors"] opaque rlSetColors (clear cursor : UInt32) : IO Unit
/-- Round 5 V4 (c/ideil_gui_titlebar.m): the unified title bar's inset and its controls. -/
@[extern "ideil_gui_title_inset"] opaque rlTitleInset : IO UInt32
@[extern "ideil_gui_title_nodrag"] opaque rlTitleNoDrag (rects : @& Array Nat) : IO Unit
@[extern "ideil_gui_window_focused"] opaque rlWindowFocused : IO Bool
initialize noDragRef : IO.Ref (Array Nat) ← IO.mkRef #[]

/-- Round 5 V1: the bundled Codicons font: `IDEIL_CODICONS` (`off`: none), else next to the app
(`IDEiL.app/Contents/Resources/codicon.ttf`) or in the source tree (`vendor/codicons/codicon.ttf`
from `.lake/build/bin`). -/
def codiconPath : IO String := do
  if let some p ← IO.getEnv "IDEIL_CODICONS" then return if p == "off" then "" else p
  let exe ← IO.appPath
  let dir := exe.parent.getD "."
  for c in
    [dir / ".." / "Resources" / "codicon.ttf",
    dir / ".." / ".." / ".." / "vendor" / "codicons" / "codicon.ttf"] do
    if ← c.pathExists then return c.toString
  return ""

/-- Round 6 A1b: the Welcome page's logo mark: `IDEIL_LOGO` (`off`: none), else next to the app
(`IDEiL.app/Contents/Resources/logo.png`) or in the source tree (`mac/logo.png` from
`.lake/build/bin`), as `codiconPath`. -/
def logoPath : IO String := do
  if let some p ← IO.getEnv "IDEIL_LOGO" then return if p == "off" then "" else p
  let dir := (← IO.appPath).parent.getD "."
  for c in [dir / ".." / "Resources" / "logo.png", dir / ".." / ".." / ".." / "mac" / "logo.png"] do
    if ← c.pathExists then return c.toString
  return ""

-- round 6 M2 (docs/decisions/WP6-M2-renderer.md): c/ideil_gui_math.m, c/ideil_gui_imgmem.c
@[extern "ideil_gui_math_init"] opaque rlMathInit (dir : @& String) : IO Bool
@[extern "ideil_gui_math_render"]
opaque rlMathRender (key tex : @& String) (display : Bool) (size rgba : UInt32) : IO Unit
@[extern "ideil_gui_math_poll"] opaque rlMathPoll : IO (Array String)
@[extern "ideil_gui_image_mem_clear"] opaque rlImageMemClear : IO Unit
@[extern "ideil_gui_image_mem"]
opaque rlImageMem (key : @& String) (x y w h flags cx cy cw ch : UInt32) : IO Unit

/-- Round 6 M2: the bundled KaTeX (the directory holding `page.html`): `IDEIL_KATEX` (`off`: none, the
placeholder only), else next to the app (`IDEiL.app/Contents/Resources/katex`) or in the source tree
(`vendor/katex` from `.lake/build/bin`), as `codiconPath`. -/
def katexDir : IO String := do
  if let some p ← IO.getEnv "IDEIL_KATEX" then return if p == "off" then "" else p
  let dir := (← IO.appPath).parent.getD "."
  for c in [dir / ".." / "Resources" / "katex", dir / ".." / ".." / ".." / "vendor" / "katex"] do
    if ← (c / "page.html").pathExists then return c.toString
  return ""

/-- Round 6 M2: the renderer's page is loaded on the first formula (no web process before). -/
initialize mathStarted : IO.Ref Bool ← IO.mkRef false
/-- Round 6 M2: `IDEIL_MATH_TRACE=1`: when each key was asked (ms), for the latency lines. -/
initialize mathAsked : IO.Ref (Std.HashMap String Nat) ← IO.mkRef {}

/-- Round 6 M2: with `IDEIL_MATH_TRACE=1`, `math <monotonic ms> <what>` on stderr (QA's latencies). -/
def mathTrace (l : String) : IO Unit := do
  if (← IO.getEnv "IDEIL_MATH_TRACE") == some "1" then IO.eprintln s!"math {← IO.monoMsNow} {l}"

def mathRender (key tex : String) (display : Bool) (size : Nat) (rgba : UInt32) : IO Unit := do
  if !(← mathStarted.get) then
    mathStarted.set true
    let ok ← rlMathInit (← katexDir)
    mathTrace s!"init {ok}"
  mathAsked.modify (·.insert key (← IO.monoMsNow))
  mathTrace s!"render {key} {display} {size}"
  rlMathRender key tex display size.toUInt32 rgba

def mathPoll : IO (Array Ideil.UI.MathResult) := do
  let rs := (← rlMathPoll).filterMap Ideil.UI.MathImg.parseLine
  if !rs.isEmpty && (← IO.getEnv "IDEIL_MATH_TRACE") == some "1" then
    let now ← IO.monoMsNow
    let asked ← mathAsked.get
    for r in rs do
      mathTrace s!"{if r.ok then "ready" else if r.lost then "lost" else "failed"} {r.key} \
        {r.w}x{r.h} after {now - asked.getD r.key now} ms {r.err}"
  return rs

/-- Round 4 B3 / round 5 B8: with `IDEIL_WEB_TRACE=1`, each web view call and event on stderr as
`web <monotonic ms> <kind>\t<arg>` (gui-smoke's check, the load time in QA). -/
def webTrace (l : String) : IO Unit := do
  if (← IO.getEnv "IDEIL_WEB_TRACE") == some "1" then IO.eprintln s!"web {← IO.monoMsNow} {l}"

private def natPair (p : UInt32 × UInt32) : Nat × Nat := (p.1.toNat, p.2.toNat)

/-- Round 5 V2: the palette's roles (`IdeilGui.Palette` layout). -/
def defaultFg (p : Array UInt32) : UInt32 := p.getD 0 (Palette.legacy.getD 0 0)
def defaultBg (p : Array UInt32) : UInt32 := p.getD 1 (Palette.legacy.getD 1 0)

/-- `idx`: the theme's 16 ANSI colours, then the xterm 6x6x6 cube and grey ramp; `rgb` as is. -/
def rgba (p : Array UInt32) (c : Color) (dflt : UInt32) : UInt32 :=
  Palette.word (p.extract 4 20) c dflt

/-- `(fg, bg, flags)` for the C side; flags bit 0 bold, bit 1 underline (bit 2 is reserved for
italic, which the GUI ignores for now). -/
def resolve (p : Array UInt32) (s : Style) : UInt32 × UInt32 × UInt32 :=
  let fg := rgba p s.fg (defaultFg p)
  let bg := rgba p s.bg (defaultBg p)
  let (fg, bg) := if s.reverse then (bg, fg) else (fg, bg)
  (fg, bg, (if s.bold then 1 else 0) ||| (if s.underline then 2 else 0))

def edgeCode : Edge → UInt32
  | .top => 0 | .bottom => 1 | .left => 2 | .right => 3

/-- The decoration line colour when a `Deco` says `default`: the theme's `chrome.borderLine`
(round 5 V2; Dark+ `#474747`). -/
def decoDefault (p : Array UInt32) : UInt32 := p.getD 3 (Palette.legacy.getD 3 0)

/-- `Deco` as the C side's `(kind a b c d e color flags)` (see `c/ideil_gui_win.c`). -/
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

/-- Round 5 V1: the cell for the editor font at `pt` points: the advance from the font's metrics, the
line height `lineHeightPt pt` (× the DPI scale). -/
def cellFor (pt : Nat) (m : UInt32 × UInt32) : IO (Nat × Nat) := do
  let k := (← rlDpiScale).toNat
  let (w, _) := cellOf (natPair m)
  return (w, max 1 (lineHeightPt pt * k / 100))

/-- Round 5 V1: `rows` (the reducer's, with the status row) as the window's cell rows. -/
def gridRowsOf (rows : Nat) : IO Nat := do
  return if (← bandPt.get) > 0 then rows - min rows 1 else rows

/-- QA-0: resize the window to `cols × rows` cells at the current cell size. -/
def resizeCells (cols rows : Nat) : IO Unit := do
  let (cw, ch) ← cellSize.get
  match ← gridExtra.get with
  | some (ew, eh) =>  -- round 5 V3: the composed layout's window for that grid
    let k := max 1 (← rlDpiScale).toNat
    let (w, h) := (cols * cw * 100 / k + ew, rows * ch * 100 / k + eh)
    scriptGridRef.set (some (cols, rows, w, h))
    rlSetWindow w.toUInt32 h.toUInt32
  | none =>
    -- pixel chrome: wait for the extras
    if (← bandPt.get) > 0 then pendingResize.set (some (cols, rows))
    else
      rlSetCell cw.toUInt32 ch.toUInt32 cols.toUInt32
          (← gridRowsOf rows).toUInt32 (← bandPt.get).toUInt32

/-- The raylib backend. `font` is a `.ttf`/`.ttc` path; empty means Menlo (round 5 V1), then the
built-in fallback list. `chrome`: pixel chrome (round 5 V1; `IDEIL_PX_CHROME=off` turns it off). -/
def backend (font : String := "") (chrome : Bool := true) : Backend where
  init cols rows cw ch title := do
    let font := if font.isEmpty then "/System/Library/Fonts/Menlo.ttc" else font  -- round 5 V1
    rlInit cols.toUInt32 rows.toUInt32 cw.toUInt32 ch.toUInt32 editorFontPt.toUInt32 title font
    let (w, h) ← cellFor editorFontPt (← rlFontMetrics)
    cellSize.set (w, h)
    if chrome then bandPt.set statusBarPt  -- round 5 V1
    discard <| rlIconsLoad (← codiconPath)
    rlSetCell w.toUInt32 h.toUInt32 cols.toUInt32
        (← gridRowsOf rows).toUInt32 (← bandPt.get).toUInt32
  beginFrame := rlBegin
  drawRun c r t st := do
    let (fg, bg, fl) := resolve (← paletteRef.get) st
    -- F-A (QA6-A01): flags bit 3: a lone double-width character (CJK; `Render.splitRun` sends
    -- each as its own run), drawn across two cells
    let wide := match t.toList with | [ch] => Ideil.Term.charWidth ch == 2 | _ => false
    rlRun c.toUInt32 r.toUInt32 t fg bg (fl ||| if wide then 8 else 0)
  drawCursor c r := rlCursor c.toUInt32 r.toUInt32
  endFrame := do
    rlEnd
    -- round 5 B8: a window shot gets each shown web page's snapshot at its rect (the GL
    -- framebuffer has no native views)
    if let some p ← shotPending.modifyGet (·, none) then
      let k := (← rlDpiScale).toNat
      for (i, x, y, w, h) in ← webShown.get do
        let tmp := s!"{p}.web{i}.png"
        if ← rlWvSnapshot i.toUInt32 tmp then
          discard <|
            rlShotOverlay p tmp (x * k / 100).toUInt32 (y * k / 100).toUInt32 (w * k /
            100).toUInt32 (h * k / 100).toUInt32
          try IO.FS.removeFile tmp catch _ => pure ()
  drawOnly := rlPresentOnly  -- round 6 A4
  setLiveHook := rlLiveSet
  frameWanted := rlDynPending
  idle ms := rlIdle ms.toUInt32
  setAppearance := rlSetAppearance
  pollEvents := return Keys.decode (← rlPoll)
  shouldClose := rlShouldClose
  size := do
    let (w, h) ← rlRenderSize
    let (cw, ch) ← cellSize.get
    let band := (← bandPt.get) * (← rlDpiScale).toNat / 100  -- round 5 V1: the status band
    return (w.toNat / max cw 1,
        if band > 0 then (h.toNat - min h.toNat band) / max ch 1 + 1 else h.toNat / max ch 1)
  shutdown := do
    rlClose
    try IO.FS.removeFile (← targetsPath) catch _ => pure ()  -- round 5 V3
  pollInput := return Keys.decodeEvents (← rlPoll)
  pollMouse := do
    let (cw, ch) ← cellSize.get
    -- round 5 R (V-4): the C side's "the window moved, the pointer is outside it" marker
    let (words, left) := Mouse.takeLeft (← rlMouse)
    if left then
      pointerPoint.set none
      pointerLeftRef.set true
    -- round 5 V1: points for the pixel chrome; the band is the status row
    let k := (← rlDpiScale).toNat
    let (_, rh) ← rlRenderSize
    let band := (← bandPt.get) * k / 100
    let rows :=
      if band > 0 then (rh.toNat - min rh.toNat band) / max ch 1 + 1 else rh.toNat / max ch 1
    let ms :=
      Mouse.decodePt cw ch k (if band > 0 then some (rh.toNat - min rh.toNat band, rows - 1) else
      none) words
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
  -- round 5 V1: the cell in use
  fontMetrics := do let (w, h) ← cellSize.get; return (w * 100, h * 100)
  setFontSize px := do
    let k := (← rlDpiScale).toNat
    -- round 5 V1: px is the em in points
    let (w, h) ← cellFor px (← rlSetFontSize (px * k / 100).toUInt32)
    fontPt.set px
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
  pickPath folder dir := do  -- WP4-W1
    let p ← rlPickPath folder dir
    return if p.isEmpty then none else some p
  hasDialogs := return (← IO.getEnv "IDEIL_GUI_NO_DIALOGS") != some "1"
  pollOpen := rlOpenPoll
  imageClear := do rlImageClear; rlImageMemClear  -- round 6 M2: the keyed bitmaps too
  drawImage d := match d.src with
    | .file p => rlImage p d.x.toUInt32 d.y.toUInt32 d.w.toUInt32 d.h.toUInt32
        (d.scalePct.toUInt32 ||| if d.pt then 0x8000 else 0)  -- round 5 V3: bit 15, points
    | .mem k =>  -- round 6 M2: a formula's bitmap (c/ideil_gui_imgmem.c)
      let (cx, cy, cw, ch) := d.clip.getD (0, 0, 0, 0)
      rlImageMem k d.x.toUInt32 d.y.toUInt32 d.w.toUInt32 d.h.toUInt32 (d.place.toUInt32 |||
          if d.pt then 0x8000 else 0)
        cx.toUInt32 cy.toUInt32 cw.toUInt32 ch.toUInt32
  -- round 6 M2: the math renderer
  mathAvailable := return !(← katexDir).isEmpty
  mathRender := mathRender
  mathPoll := mathPoll
  -- round 5 B8: web tabs
  webViewShow i url x y w h := do
    webTrace s!"show\t{i}\t{url}\t{x} {y} {w} {h}"
    webShown.modify fun a => (a.filter (·.1 != i)).push (i, x, y, w, h)
    rlWvShow i.toUInt32 url x.toUInt32 y.toUInt32 w.toUInt32 h.toUInt32
  webViewHide i :=
    do webTrace s!"hide\t{i}"; webShown.modify (·.filter (·.1 != i)); rlWvHide i.toUInt32
  webViewHoles i hs m := rlWvHoles i.toUInt32 hs (if m then 1 else 0)  -- round 5 V4
  webViewClose i :=
    do webTrace s!"close\t{i}"; webShown.modify (·.filter (·.1 != i)); rlWvClose i.toUInt32
  webViewLoad i url := do webTrace s!"load\t{i}\t{url}"; rlWvLoad i.toUInt32 url
  webViewGo i v := do webTrace s!"go\t{i}\t{v}"; rlWvGo i.toUInt32 v
  webViewDetach i t url :=
    do webTrace s!"detach\t{i}"; webShown.modify (·.filter (·.1 != i)); rlWvDetach i.toUInt32 t url
  webViewDock i := do webTrace s!"dock\t{i}"; rlWvDock i.toUInt32
  webViewEval i tag js := do webTrace s!"eval\t{i}\t{tag}"; rlWvEval i.toUInt32 js  -- round 5 B9
  webViewSnapshot i p := rlWvSnapshot i.toUInt32 p
  webViewPoll := do
    let ls ← rlWvPoll
    for l in ls do webTrace l; Probe.noteWebLine l  -- WP5-T1b
    return ls.filter (!·.startsWith "evalr\t")  -- WP5-T1b: the scripts' answers stay in the shell
  -- round 5 V1: pixel chrome
  pixelChrome := chrome
  chromeClear := rlPxClear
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
  drawImagePx p x y w h := rlPxImage p x.toUInt32 y.toUInt32 w.toUInt32 h.toUInt32  -- round 6 A1b
  logoPath := logoPath
  windowPt := do
    let (w, h) ← rlRenderSize
    let k := max 1 (← rlDpiScale).toNat
    return (w.toNat * 100 / k, h.toNat * 100 / k)
  setStatusBand pt := bandPt.set pt
  pointerPt := pointerPoint.get
  pointerLeft := pointerLeftRef.modifyGet fun l => (l, false)  -- round 5 R (V-4)
  resolveColor c a fg := do  -- round 5 V2: `default` and the 16 colours from the theme's palette
    let p ← paletteRef.get
    return (rgba p c (if fg then defaultFg p else defaultBg p) &&& 0xFFFFFF00) |||
      (min a 255).toUInt32
  chromeTilesMark := rlPxOp 7 0 0 0 0 0 0 0 0  -- round 5 V3
  titleInset := return (← rlTitleInset).toNat  -- round 5 V4
  windowFocused := rlWindowFocused
  setWindowPt w h := rlSetWindow w.toUInt32 h.toUInt32  -- F-3 (QA8-317)
  shadowPx x y w h r bl col :=
    rlPxOp 8 x.toUInt32 y.toUInt32 w.toUInt32 h.toUInt32 r.toUInt32 bl.toUInt32 col 0
  setTitleNoDrag rs := do
    if rs == (← noDragRef.get) then return
    noDragRef.set rs
    rlTitleNoDrag rs
  scriptGrid := scriptGridRef.get
  setGridExtra w h := do
    gridExtra.set (some (w, h))
    if let some (c, r) ← pendingResize.modifyGet (·, none) then resizeCells c r
  setTargets ls := do
    if ls == (← targetsRef.get) then return
    targetsRef.set ls
    -- F-3 (QA8-314): written whole, then renamed over the old file (a reader never sees half of it)
    let p ← targetsPath
    let tmp := p ++ ".tmp"
    try IO.FS.writeFile tmp ("\n".intercalate ls.toList ++ "\n"); IO.FS.rename tmp p catch _ =>
      pure ()
  setTiles ts := rlTiles (ts.map (·.toUInt32))
  drawCursorPt x y := rlCursorPt x.toUInt32 y.toUInt32
  setPalette p := do  -- round 5 V2
    paletteRef.set p
    rlSetColors (defaultBg p) (p.getD 2 (Palette.legacy.getD 2 0))

/-- QA-0: the window geometry for `scripts/mac-drive.sh cell`:
`cellW cellH cols rows dpi renderW renderH` (cell and render size in pixels, `dpi` in percent;
points = pixels × 100 / dpi). -/
def geometryLine : IO String := do
  let (cw, ch) ← cellSize.get
  let (w, h) ← rlRenderSize
  -- round 5 V1: an 8th field, the status band's height in points (its row is the last; 0: none)
  let band := (← bandPt.get)
  let bandPx := band * (← rlDpiScale).toNat / 100
  let rows := if band > 0 then (h.toNat - min h.toNat bandPx) / max ch 1 + 1 else h.toNat / max ch 1
  return s!"{cw} {ch} {w.toNat / max cw 1} {rows} {(← rlDpiScale).toNat} {w} {h} {band}"

/-- QA-0: the `IdeilGui.Script` driver of the real window: full-window PNGs (or the canvas with
`IDEIL_GUI_SHOT_CANVAS=1`; a relative path is taken in `IDEIL_GUI_SHOT_DIR` when set), `resize` in cells, and the geometry file
`$TMPDIR/ideil-gui-geometry-<pid>.txt` (`geometryLine`). -/
def driver : IO Script.Driver := do
  let canvas := (← IO.getEnv "IDEIL_GUI_SHOT_CANVAS") == some "1"
  let dir := (← IO.getEnv "TMPDIR").getD "/tmp"
  let dir := Ideil.Core.Path.withSlash dir
  let shotDir := (← IO.getEnv "IDEIL_GUI_SHOT_DIR").getD ""
  let place (p : String) : String :=
    if shotDir.isEmpty || p.startsWith "/" then p else (System.FilePath.mk shotDir / p).toString
  let shot (p : String) : IO Unit := do
    rlShot p canvas
    unless canvas do shotPending.set (some p)  -- round 5 B8: web pages composited after endFrame
  return { shot := fun p => shot (place p), shotBeforeEnd := !canvas, resize := resizeCells,
           resizePt := fun w h => rlSetWindow w.toUInt32 h.toUInt32,  -- round 5 V3
           geometry := some (s!"{dir}ideil-gui-geometry-{← IO.Process.getPID}.txt", geometryLine),
           -- WP5-T1b: `expect` / `probe` / `web` steps
           probe := Probe.probe fun i tag js => rlWvQuery i.toUInt32 tag js,
           web := fun i tag js => rlWvQuery i.toUInt32 tag js, exitOnFail := true, stepBegins :=
             Probe.bump }

end IdeilGui.Raylib
