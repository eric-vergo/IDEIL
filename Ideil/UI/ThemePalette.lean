/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeSpec
import Ideil.Core.Hex
import Ideil.Core.Color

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

The palette lives in the UI core so that the theme designer can resolve a frame's colours as the
backend draws them (`Screen.resolve`); `IdeilGui/Palette.lean` re-exports it for the GUI shell.
-/

namespace Ideil.UI.ThemePalette

open Ideil.Term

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

/-! ### Resolving a frame -/

/-- The palette's slot of its default for a role: 0 the text, 1 the background, 3 a decoration
line. -/
def defaultFg : Nat := 0
/-- The palette index of the default background. -/
def defaultBg : Nat := 1
/-- The palette index of the text cursor's colour. -/
def defaultCursor : Nat := 2
/-- The palette index of a decoration line's default. -/
def defaultLine : Nat := 3

/-- Colour `c` as palette `pal` draws it for a role whose default is entry `dflt`: `word` over
the palette's 16 colours (entries 4 to 19), read in place. -/
def wordIn (pal : Array UInt32) (c : Color) (dflt : Nat) : UInt32 :=
  let d := pal.getD dflt (legacy.getD dflt 0)
  match c with
  | .default => d
  | .std n => pal.getD (4 + n % 8) d
  | .bright n => pal.getD (12 + n % 8) d
  | .idx n => if n < 16 then pal.getD (4 + n) d else
      let (r, g, b) := Ansi.idxRgb (n % 256); pack r g b
  | .rgb r g b => pack r.toNat g.toNat b.toNat

/-- A word as an 8-bit colour (its alpha byte dropped). -/
def rgbOf (w : UInt32) : Ideil.Core.Color.Rgb :=
  ⟨(w >>> 24).toUInt8, ((w >>> 16) &&& 0xFF).toUInt8, ((w >>> 8) &&& 0xFF).toUInt8⟩

/-- An 8-bit colour as a theme colour. -/
def colorOf (c : Ideil.Core.Color.Rgb) : Color := .rgb c.r c.g c.b

/-! ### Controls on a themed fill -/

/-- The contrast a control's text needs on its fill: WCAG's 4.5 : 1 for text. -/
def controlMin : Float := 4.5

/-- Whichever of white and black contrasts more with colour `fill` as the GUI draws it with theme
`t` (`ofTheme`: a default fill is the window's background, an ANSI colour the theme's). -/
def readableOn (t : Theme) (fill : Color) : Color :=
  let f := rgbOf (wordIn (ofTheme t) fill defaultBg)
  let c := Ideil.Core.Color.contrast
  if c Ideil.Core.Color.Rgb.white f ≥ c Ideil.Core.Color.Rgb.black f then .rgb 255 255 255
  else .rgb 0 0 0

/-- The text colour of a control whose text slot `sl` sits on colour `fill`: the slot's own
foreground when the theme sets one, else (where the drawing code would fall back to a fixed white)
white or black, whichever reads on the fill (`readableOn`). Every control drawn on a themed fill
with a fixed fallback for its text (the primary buttons, the Mode switch's lit segment, badges, the
selected row of a list of choices) takes its text colour from here, so that a theme that leaves the
control's colours unset (an imported light theme, a mid-grey one) never gets white text on a light
fill. The choice never depends on the slot's own value, so paint provenance still names the slot
wherever the theme sets it. -/
def controlText (t : Theme) (sl : ThemeSlot) (fill : Color) : Color :=
  match (t.get sl).fg with
  | .default => readableOn t fill
  | c => c

/-- The contrast of text colour `text` on fill `fill` as the GUI draws them with theme `t`. -/
def controlRatio (t : Theme) (fill text : Color) : Float :=
  let pal := ofTheme t
  Ideil.Core.Color.contrast (rgbOf (wordIn pal text defaultFg)) (rgbOf (wordIn pal fill defaultBg))

/-- Background `c` as theme `t`'s palette draws it, never `.default`: `.default` becomes the
palette's background (`editor.bg`, else the built-in `#1E1E1E`) as `.rgb`; any other colour is
returned unchanged. A decoration left at `.default` is drawn in the decoration line's colour, so a
decoration meant to take a cell's background colour passes it through this first. -/
def solidBg (t : Theme) (c : Color) : Color :=
  match c with
  | .default => colorOf (rgbOf ((ofTheme t).getD defaultBg (legacy.getD defaultBg 0)))
  | c => c

/-- `c` made `.rgb` under `pal` for a role whose default is entry `dflt`, then mapped by `f`. -/
def resolveColor (pal : Array UInt32) (f : Ideil.Core.Color.Rgb → Ideil.Core.Color.Rgb)
    (c : Color) (dflt : Nat) : Color :=
  colorOf (f (rgbOf (wordIn pal c dflt)))

/-- An op with its colour resolved: text, icon and glyph ops take the foreground default, every
other op the background default. -/
def resolveOp (pal : Array UInt32) (f : Ideil.Core.Color.Rgb → Ideil.Core.Color.Rgb) :
    ChromeOp → ChromeOp
  | .rect x y w h c r a => .rect x y w h (resolveColor pal f c defaultBg) r a
  | .stroke x y w h c t r a => .stroke x y w h (resolveColor pal f c defaultBg) t r a
  | .line x0 y0 x1 y1 c t a => .line x0 y0 x1 y1 (resolveColor pal f c defaultBg) t a
  | .text x y s size c wt a => .text x y s size (resolveColor pal f c defaultFg) wt a
  | .icon cp x y size c a => .icon cp x y size (resolveColor pal f c defaultFg) a
  | .shadow x y w h c r b a => .shadow x y w h (resolveColor pal f c defaultBg) r b a
  | .rule x y w h c a => .rule x y w h (resolveColor pal f c defaultBg) a
  | .glyph x y ch face size c m a => .glyph x y ch face size (resolveColor pal f c defaultFg) m a
  | .shift dx dy op => .shift dx dy (resolveOp pal f op)
  | op => op

/-- A decoration with its colour resolved: lines and outlines take the decoration line's default,
a filled box the background's. -/
def resolveDeco (pal : Array UInt32) (f : Ideil.Core.Color.Rgb → Ideil.Core.Color.Rgb) :
    Deco → Deco
  | .hline r c n e col t => .hline r c n e (resolveColor pal f col defaultLine) t
  | .vline c r n e col t => .vline c r n e (resolveColor pal f col defaultLine) t
  | .box x y w h col rad cs => .box x y w h (resolveColor pal f col defaultLine) rad cs
  | .boxFill x y w h col rad => .boxFill x y w h (resolveColor pal f col defaultBg) rad

end Ideil.UI.ThemePalette

namespace Ideil.Term.Screen

open Ideil.UI.ThemePalette in
/-- Every palette-relative colour of the frame's cells, decorations and ops made `.rgb` under the
GUI palette `pal` (cell foregrounds and text, icon and glyph ops take the foreground default,
decoration lines theirs, everything else the background default; a reversed cell's colours are
swapped after resolving and its `reverse` cleared), then mapped by `f?` when it is given. Without
`f?` a cell whose colours are already `.rgb` and that is not reversed is kept as it is. GUI only:
the terminal draws palette-relative colours with its own palette and never resolves. -/
def resolve (scr : Screen) (pal : Array UInt32)
    (f? : Option (Ideil.Core.Color.Rgb → Ideil.Core.Color.Rgb) := none) : Screen :=
  let f := f?.getD id
  let cell (c : Cell) : Cell :=
    match c.style.fg, c.style.bg, c.style.reverse, f? with
    | .rgb .., .rgb .., false, none => c
    | _, _, _, _ =>
      let fg := resolveColor pal f c.style.fg defaultFg
      let bg := resolveColor pal f c.style.bg defaultBg
      let (fg, bg) := if c.style.reverse then (bg, fg) else (fg, bg)
      { c with style := { c.style with fg, bg, reverse := false } }
  { scr with cells := scr.cells.map (·.map cell), decos := scr.decos.map (resolveDeco pal f),
             chrome := scr.chrome.map (resolveOp pal f) }

end Ideil.Term.Screen
