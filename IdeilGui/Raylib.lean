import IdeilGui.Backend
import IdeilGui.Keys
import IdeilGui.Mouse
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
@[extern "ideil_gui_poll"] opaque rlPoll : IO (Array UInt32)
@[extern "ideil_gui_should_close"] opaque rlShouldClose : IO Bool
@[extern "ideil_gui_size"] opaque rlSize : IO (UInt32 × UInt32)
@[extern "ideil_gui_close"] opaque rlClose : IO Unit
/-- Save the canvas (without the cursor) as a PNG. -/
@[extern "ideil_gui_shot"] opaque rlShot (path : @& String) : IO Unit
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
@[extern "ideil_gui_deco"]
opaque rlDeco (kind a b c d e color flags : UInt32) : IO Unit

/-- Cell size in canvas pixels (from the font metrics), for turning mouse pixels into cells. -/
initialize cellSize : IO.Ref (Nat × Nat) ← IO.mkRef (10, 20)
/-- The cell under the pointer, from the last mouse batch. -/
initialize pointerCell : IO.Ref (Option (Nat × Nat)) ← IO.mkRef none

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
    rlRun c.toUInt32 r.toUInt32 t fg bg fl
  drawCursor c r := rlCursor c.toUInt32 r.toUInt32
  endFrame := rlEnd
  pollEvents := return Keys.decode (← rlPoll)
  shouldClose := rlShouldClose
  size := do
    let (c, r) ← rlSize
    return (c.toNat, r.toNat)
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

end IdeilGui.Raylib
