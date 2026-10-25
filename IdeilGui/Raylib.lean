import IdeilGui.Backend
import IdeilGui.Keys

/-!
# raylib backend

Bindings to `c/ideil_gui.c` (see `docs/PURITY.md`). The C side draws into an
off-screen render texture (the persistent canvas the renderer's diff assumes) and
presents it plus the cursor in `endFrame`. Colours are resolved here, in Lean:
the terminal's 16-colour palette, `reverse` swapped, as `0xRRGGBBAA`.

Linking these needs raylib: only the `ideil-gui` executable references them.
-/

namespace IdeilGui.Raylib

open Ideil.Term

@[extern "ideil_gui_init"]
opaque rlInit (cols rows cellW cellH : UInt32) (title : @& String) (font : @& String) : IO Unit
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

def defaultFg : UInt32 := 0xD4D4D4FF
def defaultBg : UInt32 := 0x1E1E1EFF

/-- xterm-like palette: normal, then bright. -/
def palette : Array UInt32 := #[
  0x1E1E1EFF, 0xCD3131FF, 0x0DBC79FF, 0xE5E510FF, 0x2472C8FF, 0xBC3FBCFF, 0x11A8CDFF, 0xE5E5E5FF,
  0x767676FF, 0xF14C4CFF, 0x23D18BFF, 0xF5F543FF, 0x3B8EEAFF, 0xD670D6FF, 0x29B8DBFF, 0xFFFFFFFF]

def rgba (c : Color) (dflt : UInt32) : UInt32 :=
  match c with
  | .default => dflt
  | .std n => palette.getD (n % 8) dflt
  | .bright n => palette.getD (8 + n % 8) dflt

/-- `(fg, bg, flags)` for the C side; flags bit 0 bold, bit 1 underline. -/
def resolve (s : Style) : UInt32 × UInt32 × UInt32 :=
  let fg := rgba s.fg defaultFg
  let bg := rgba s.bg defaultBg
  let (fg, bg) := if s.reverse then (bg, fg) else (fg, bg)
  (fg, bg, (if s.bold then 1 else 0) ||| (if s.underline then 2 else 0))

/-- The raylib backend. `font` is a `.ttf` path; empty means the built-in fallback list. -/
def backend (font : String := "") : Backend where
  init cols rows cw ch title := rlInit cols.toUInt32 rows.toUInt32 cw.toUInt32 ch.toUInt32 title font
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

end IdeilGui.Raylib
