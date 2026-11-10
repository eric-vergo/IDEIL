import IdeilGui.Backend
import IdeilGui.Keys
import IdeilGui.Mouse
import IdeilGui.Script
import Ideil.Term.Ansi

/-!
# raylib backend

Bindings to `c/ideil_gui.c`, `c/ideil_gui_input.c`, `c/ideil_gui_font.c` and
`c/ideil_gui_win.c` (see `docs/PURITY.md`); decorations (WP3-U1) are stored and replayed by the C side. HiDPI (WP2-P8): the canvas, the cells and the
mouse are in physical pixels; the font is loaded at points × the DPI scale and the cell size
comes from its metrics. The C side draws into an
off-screen render texture (the persistent canvas the renderer's diff assumes) and
presents it plus the cursor in `endFrame`. Colours are resolved here, in Lean:
the terminal's 16-colour palette, `reverse` swapped, as `0xRRGGBBAA`.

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
-- c/ideil_gui_win.c: cell size in canvas pixels; `cols > 0` also resizes the window
@[extern "ideil_gui_set_cell"] opaque rlSetCell (cw ch cols rows : UInt32) : IO Unit
-- c/ideil_gui_win.c (WP3-U1): the decoration store, replayed by `ideil_gui_end` after the blit
@[extern "ideil_gui_deco_clear"] opaque rlDecoClear : IO Unit
-- WP3-U3: the macOS menu bar (c/ideil_gui_menu.m)
@[extern "ideil_gui_menu_build"] opaque rlMenuBuild (items : @& Array String) : IO Unit
@[extern "ideil_gui_menu_poll"] opaque rlMenuPoll : IO (Array Nat)
/-- WP4-W1 (`c/ideil_gui_open.m`): the NSOpenPanel; `""` when cancelled. -/
@[extern "ideil_gui_pick_path"] opaque rlPickPath (folder : Bool) (startDir : @& String) : IO String
/-- F-1 (QA7-101, `c/ideil_gui_open.m`): the open-documents Apple Events' paths since the last call. -/
@[extern "ideil_gui_open_poll"] opaque rlOpenPoll : IO (Array String)
/-- Round 4 B3 (`c/ideil_gui_web.m`): the web window. -/
@[extern "ideil_gui_web_open"] opaque rlWebOpen (url title : @& String) (x y w h : UInt32) : IO Unit
@[extern "ideil_gui_web_load"] opaque rlWebLoad (url : @& String) : IO Unit
@[extern "ideil_gui_web_close"] opaque rlWebClose : IO Unit
@[extern "ideil_gui_web_poll"] opaque rlWebPoll : IO (Array String)
@[extern "ideil_gui_web_frame"] opaque rlWebFrame : IO (Array UInt32)
/-- Round 5 B8 (`c/ideil_gui_webview.m`, `_webview2.m`): web tabs. -/
@[extern "ideil_gui_webview_show"] opaque rlWvShow (id : UInt32) (url : @& String) (x y w h : UInt32) : IO Unit
@[extern "ideil_gui_webview_hide"] opaque rlWvHide (id : UInt32) : IO Unit
@[extern "ideil_gui_webview_close"] opaque rlWvClose (id : UInt32) : IO Unit
@[extern "ideil_gui_webview_load"] opaque rlWvLoad (id : UInt32) (url : @& String) : IO Unit
@[extern "ideil_gui_webview_go"] opaque rlWvGo (id : UInt32) (verb : @& String) : IO Unit
@[extern "ideil_gui_webview_detach"] opaque rlWvDetach (id : UInt32) (title url : @& String) : IO Unit
@[extern "ideil_gui_webview_dock"] opaque rlWvDock (id : UInt32) : IO Unit
@[extern "ideil_gui_webview_snapshot"] opaque rlWvSnapshot (id : UInt32) (path : @& String) : IO Bool
@[extern "ideil_gui_webview_poll"] opaque rlWvPoll : IO (Array String)
@[extern "ideil_gui_webview_pump"] opaque rlWvPump (ms : UInt32) : IO Unit
/-- Round 5 B8 (`c/ideil_gui_win.c`): draw PNG `over` into PNG `base` at a pixel rect. -/
@[extern "ideil_gui_shot_overlay"] opaque rlShotOverlay (base over : @& String) (x y w h : UInt32) : IO Bool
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

/-- Round 4 B3: with `IDEIL_WEB_TRACE=1`, each web window call and event on stderr as
`web <monotonic ms> <kind>\t<arg>` (gui-smoke's check, the load time in QA). -/
def webTrace (l : String) : IO Unit := do
  if (← IO.getEnv "IDEIL_WEB_TRACE") == some "1" then IO.eprintln s!"web {← IO.monoMsNow} {l}"

private def natPair (p : UInt32 × UInt32) : Nat × Nat := (p.1.toNat, p.2.toNat)

def defaultFg : UInt32 := 0xD4D4D4FF
def defaultBg : UInt32 := 0x1E1E1EFF

/-- xterm-like palette: normal, then bright. -/
def palette : Array UInt32 := #[
  0x1E1E1EFF, 0xCD3131FF, 0x0DBC79FF, 0xE5E510FF, 0x2472C8FF, 0xBC3FBCFF, 0x11A8CDFF, 0xE5E5E5FF,
  0x767676FF, 0xF14C4CFF, 0x23D18BFF, 0xF5F543FF, 0x3B8EEAFF, 0xD670D6FF, 0x29B8DBFF, 0xFFFFFFFF]

private def packRgb (r g b : Nat) : UInt32 :=
  (r.toUInt32 <<< 24) ||| (g.toUInt32 <<< 16) ||| (b.toUInt32 <<< 8) ||| 0xFF

/-- `idx`: the 16 palette entries, then the xterm 6x6x6 cube and grey ramp; `rgb` as is. -/
def rgba (c : Color) (dflt : UInt32) : UInt32 :=
  match c with
  | .default => dflt
  | .std n => palette.getD (n % 8) dflt
  | .bright n => palette.getD (8 + n % 8) dflt
  | .idx n =>
    if n < 16 then palette.getD n dflt
    else let (r, g, b) := Ansi.idxRgb (n % 256); packRgb r g b
  | .rgb r g b => packRgb r.toNat g.toNat b.toNat

/-- `(fg, bg, flags)` for the C side; flags bit 0 bold, bit 1 underline (bit 2 is reserved for
italic, which the GUI ignores for now). -/
def resolve (s : Style) : UInt32 × UInt32 × UInt32 :=
  let fg := rgba s.fg defaultFg
  let bg := rgba s.bg defaultBg
  let (fg, bg) := if s.reverse then (bg, fg) else (fg, bg)
  (fg, bg, (if s.bold then 1 else 0) ||| (if s.underline then 2 else 0))

def edgeCode : Edge → UInt32
  | .top => 0 | .bottom => 1 | .left => 2 | .right => 3

/-- The decoration line colour when a `Deco` says `default`: Dark+ `#474747`. -/
def decoDefault : UInt32 := 0x474747FF

/-- `Deco` as the C side's `(kind a b c d e color flags)` (see `c/ideil_gui_win.c`). -/
def packDeco : Deco → UInt32 × UInt32 × UInt32 × UInt32 × UInt32 × UInt32 × UInt32 × UInt32
  | .hline r c n e col t => (0, r.toUInt32, c.toUInt32, n.toUInt32, edgeCode e, 0, rgba col decoDefault, if t then 1 else 0)
  | .vline c r n e col t => (1, c.toUInt32, r.toUInt32, n.toUInt32, edgeCode e, 0, rgba col decoDefault, if t then 1 else 0)
  | .box x y w h col rad cs => (2, x.toUInt32, y.toUInt32, w.toUInt32, h.toUInt32, rad.toUInt32,
      rgba col decoDefault, if cs == .top then 2 else 0)
  | .boxFill x y w h col rad => (3, x.toUInt32, y.toUInt32, w.toUInt32, h.toUInt32, rad.toUInt32,
      rgba col defaultBg, 0)

/-- The raylib backend. `font` is a `.ttf` path; empty means the built-in fallback list. -/
def backend (font : String := "") : Backend where
  init cols rows cw ch title := do
    rlInit cols.toUInt32 rows.toUInt32 cw.toUInt32 ch.toUInt32 (ch * 4 / 5).toUInt32 title font
    let (w, h) := cellOf (natPair (← rlFontMetrics))
    cellSize.set (w, h)
    rlSetCell w.toUInt32 h.toUInt32 cols.toUInt32 rows.toUInt32
  beginFrame := rlBegin
  drawRun c r t st :=
    let (fg, bg, fl) := resolve st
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
          discard <| rlShotOverlay p tmp (x * k / 100).toUInt32 (y * k / 100).toUInt32 (w * k / 100).toUInt32 (h * k / 100).toUInt32
          try IO.FS.removeFile tmp catch _ => pure ()
  frameWanted := rlDynPending
  idle ms := rlIdle ms.toUInt32
  setAppearance := rlSetAppearance
  pollEvents := return Keys.decode (← rlPoll)
  shouldClose := rlShouldClose
  size := do
    let (w, h) ← rlRenderSize
    let (cw, ch) ← cellSize.get
    return (w.toNat / max cw 1, h.toNat / max ch 1)
  shutdown := rlClose
  pollInput := return Keys.decodeEvents (← rlPoll)
  pollMouse := do
    let (cw, ch) ← cellSize.get
    let words ← rlMouse
    if let some p := Mouse.pointerOf cw ch words then pointerCell.set (some p)
    return Mouse.decode cw ch words
  getClipboard := do
    let t ← rlClipboardGet
    return if t.isEmpty then none else some t
  setClipboard t := rlClipboardSet t
  setTitle t := rlSetTitle t
  setCursorShape c := rlSetCursor c.code
  pointer := pointerCell.get
  fontMetrics := return natPair (← rlFontMetrics)
  setFontSize px := do
    let k := (← rlDpiScale).toNat
    let m := natPair (← rlSetFontSize (px * k / 100).toUInt32)
    let (w, h) := cellOf m
    cellSize.set (w, h)
    rlSetCell w.toUInt32 h.toUInt32 0 0
    return m
  dpiScale := return (← rlDpiScale).toNat
  decoClear := rlDecoClear
  drawDeco d :=
    let (k, a, b, c, e4, e5, col, fl) := packDeco d
    rlDeco k a b c e4 e5 col fl
  buildMenu items := rlMenuBuild items
  pollMenu := rlMenuPoll
  pickPath folder dir := do  -- WP4-W1
    let p ← rlPickPath folder dir
    return if p.isEmpty then none else some p
  hasDialogs := return (← IO.getEnv "IDEIL_GUI_NO_DIALOGS") != some "1"
  pollOpen := rlOpenPoll
  imageClear := rlImageClear
  drawImage d := rlImage d.path d.x.toUInt32 d.y.toUInt32 d.w.toUInt32 d.h.toUInt32 d.scalePct.toUInt32
  webOpen url title fr := do  -- round 4 B3
    let (x, y, w, h) := fr.getD (0, 0, 0, 0)
    webTrace s!"open\t{url}"
    rlWebOpen url title x.toUInt32 y.toUInt32 w.toUInt32 h.toUInt32
  webLoad url := do webTrace s!"load\t{url}"; rlWebLoad url
  webClose := rlWebClose
  webPoll := do
    let ls ← rlWebPoll
    for l in ls do webTrace l
    return ls
  webFrame := do
    match (← rlWebFrame).toList.map (·.toNat) with
    | [x, y, w, h] => return if w == 0 then none else some (x, y, w, h)
    | _ => return none
  -- round 5 B8: web tabs
  webViewShow i url x y w h := do
    webTrace s!"show\t{i}\t{url}\t{x} {y} {w} {h}"
    webShown.modify fun a => (a.filter (·.1 != i)).push (i, x, y, w, h)
    rlWvShow i.toUInt32 url x.toUInt32 y.toUInt32 w.toUInt32 h.toUInt32
  webViewHide i := do webTrace s!"hide\t{i}"; webShown.modify (·.filter (·.1 != i)); rlWvHide i.toUInt32
  webViewClose i := do webTrace s!"close\t{i}"; webShown.modify (·.filter (·.1 != i)); rlWvClose i.toUInt32
  webViewLoad i url := do webTrace s!"load\t{i}\t{url}"; rlWvLoad i.toUInt32 url
  webViewGo i v := do webTrace s!"go\t{i}\t{v}"; rlWvGo i.toUInt32 v
  webViewDetach i t url := do webTrace s!"detach\t{i}"; webShown.modify (·.filter (·.1 != i)); rlWvDetach i.toUInt32 t url
  webViewDock i := do webTrace s!"dock\t{i}"; rlWvDock i.toUInt32
  webViewSnapshot i p := rlWvSnapshot i.toUInt32 p
  webViewPoll := do
    let ls ← rlWvPoll
    for l in ls do webTrace l
    return ls

/-- QA-0: the window geometry for `scripts/mac-drive.sh cell`:
`cellW cellH cols rows dpi renderW renderH` (cell and render size in pixels, `dpi` in percent;
points = pixels × 100 / dpi). -/
def geometryLine : IO String := do
  let (cw, ch) ← cellSize.get
  let (w, h) ← rlRenderSize
  return s!"{cw} {ch} {w.toNat / max cw 1} {h.toNat / max ch 1} {(← rlDpiScale).toNat} {w} {h}"

/-- QA-0: resize the window to `cols × rows` cells at the current cell size. -/
def resizeCells (cols rows : Nat) : IO Unit := do
  let (cw, ch) ← cellSize.get
  rlSetCell cw.toUInt32 ch.toUInt32 cols.toUInt32 rows.toUInt32

/-- QA-0: the `IdeilGui.Script` driver of the real window: full-window PNGs (or the canvas with
`IDEIL_GUI_SHOT_CANVAS=1`; a relative path is taken in `IDEIL_GUI_SHOT_DIR` when set), `resize` in cells, and the geometry file
`$TMPDIR/ideil-gui-geometry-<pid>.txt` (`geometryLine`). -/
def driver : IO Script.Driver := do
  let canvas := (← IO.getEnv "IDEIL_GUI_SHOT_CANVAS") == some "1"
  let dir := (← IO.getEnv "TMPDIR").getD "/tmp"
  let dir := if dir.endsWith "/" then dir else dir ++ "/"
  let shotDir := (← IO.getEnv "IDEIL_GUI_SHOT_DIR").getD ""
  let place (p : String) : String :=
    if shotDir.isEmpty || p.startsWith "/" then p else (System.FilePath.mk shotDir / p).toString
  let shot (p : String) : IO Unit := do
    rlShot p canvas
    unless canvas do shotPending.set (some p)  -- round 5 B8: web pages composited after endFrame
  return { shot := fun p => shot (place p), shotBeforeEnd := !canvas, resize := resizeCells,
           geometry := some (s!"{dir}ideil-gui-geometry-{← IO.Process.getPID}.txt", geometryLine) }

end IdeilGui.Raylib
