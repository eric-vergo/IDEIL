/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeSpec
import Ideil.Core.Hex

/-!
# The GUI's palette from the theme

The colours the raylib backend draws with, taken from the theme as 20 `0xRRGGBBAA` words: the
default text and background colour of a cell (`.default`; the background is also the window's
clear colour) from `editor.text`, the text cursor from `editor.cursor`, a decoration line left at
`default` from `chrome.borderLine`, and the 16 ANSI colours (`std:N` / `bright:N`, `idx:0..15`)
from `terminal.ansi*` (VS Code's `terminal.ansi*`). A role the theme leaves at `default` (Dark+'s
`editor.text`, the hand-built `Theme.gui`) takes the built-in constant (`legacy`), the colours
Dark+ is drawn with. `Backend.setPalette` takes the words; `IdeilGui.Loop.present` sends them when
they change.
-/

namespace IdeilGui.Palette

open Ideil.Term Ideil.UI

/-- The built-in colours: Dark+'s `#D4D4D4` on `#1E1E1E`, the yellow cursor, the `#474747`
decoration line, the xterm-like 16 colours. -/
def legacy : Array UInt32 := #[0xD4D4D4FF, 0x1E1E1EFF, 0xFFC800FF, 0x474747FF,
  0x1E1E1EFF, 0xCD3131FF, 0x0DBC79FF, 0xE5E510FF, 0x2472C8FF, 0xBC3FBCFF, 0x11A8CDFF, 0xE5E5E5FF,
  0x767676FF, 0xF14C4CFF, 0x23D18BFF, 0xF5F543FF, 0x3B8EEAFF, 0xD670D6FF, 0x29B8DBFF, 0xFFFFFFFF]

/-- The theme slots of the 16 ANSI colours, in palette order. -/
def ansiSlots : Array ThemeSlot := #[.ansiBlack, .ansiRed, .ansiGreen, .ansiYellow, .ansiBlue,
  .ansiMagenta, .ansiCyan, .ansiWhite, .ansiBrightBlack, .ansiBrightRed, .ansiBrightGreen,
  .ansiBrightYellow, .ansiBrightBlue, .ansiBrightMagenta, .ansiBrightCyan, .ansiBrightWhite]

private def pack (r g b : Nat) : UInt32 :=
  (r.toUInt32 <<< 24) ||| (g.toUInt32 <<< 16) ||| (b.toUInt32 <<< 8) ||| 0xFF

/-- A palette word for a theme colour: `rgb` as is, the 16 colours through `ansi`, `idx` above 15
through the xterm cube; `default` → `dflt`. -/
def word (ansi : Array UInt32) (c : Color) (dflt : UInt32) : UInt32 :=
  match c with
  | .default => dflt
  | .std n => ansi.getD (n % 8) dflt
  | .bright n => ansi.getD (8 + n % 8) dflt
  | .idx n => if n < 16 then ansi.getD n dflt else
      let (r, g, b) := Ansi.idxRgb (n % 256); pack r g b
  | .rgb r g b => pack r.toNat g.toNat b.toNat

/-- The palette of a theme (20 words, `legacy`'s layout). -/
def ofTheme (t : Theme) : Array UInt32 :=
  let leg := legacy.extract 4 20
  -- the ANSI colours first (an `std:N` elsewhere resolves through them; one given as `std:N`
  -- itself takes the built-in constant)
  let ansi := (ansiSlots.zip leg).map fun (sl, d) => word leg (t.get sl).fg d
  let w (c : Color) (i : Nat) := word ansi c (legacy.getD i 0)
  #[w t.editor.fg 0, w t.editor.bg 1, w (t.get .cursor).fg 2, w t.borderLine 3] ++ ansi

/-- `#RRGGBB` of a word (logs, tests). -/
def hexOf (w : UInt32) : String :=
  Ideil.Core.Hex.rgbHexUpper (w >>> 24).toNat ((w >>> 16) &&& 0xFF).toNat ((w >>> 8) &&& 0xFF).toNat

end IdeilGui.Palette
