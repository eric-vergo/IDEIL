/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import PILean
import PILeanVersoManual.Themes
import IdeilArt.Brand

/-!
# The look of the manual's figures

Every figure of the manual — the architecture diagrams, the figures of the proved properties and
the callouts over the screenshots — takes its colours, type and sizes from this module, so that
the three kinds read as one set and the look can be changed in one place.

* **Colours** (`Palette`, `light`, `dark`): the manual's own tokens (`manual/Manual/Style.lean`:
  the teal accent, the navy, the gold of the mark, the surfaces and borders) on Verso's page
  colours, one palette for each theme. The accent and gold are the brand's (`IdeilArt.Brand`:
  the tile's teal and the turnstile's gold); the dark palette lifts them for a dark page.
* **Type** (`fontFamily`, `monoFamily`, `Sizes`): the manual's text face for labels, its code
  face for names of declarations, three sizes.
* **Shapes** (`Sizes`): one corner radius, one stroke width, the gaps.

A figure is drawn on a transparent background and sits on the page; its dark file is the same
drawing in `dark`.
-/

namespace IdeilManual.Figures

open PILean

/-- An opaque colour from its hex digits `0xRRGGBB`. -/
def hex (v : Nat) : Rgba :=
  ⟨(v / 65536 % 256).toUInt8, (v / 256 % 256).toUInt8, (v % 256).toUInt8, 255⟩

/-- `c` at opacity `a` (0 to 255). -/
def alpha (c : Rgba) (a : UInt8) : Rgba := { c with a }

/-- The colours of a figure in one theme. -/
structure Palette where
  /-- The page under the figure (for halos and knock-outs). -/
  page : Rgba
  /-- Text and strong lines. -/
  ink : Rgba
  /-- Secondary text. -/
  muted : Rgba
  /-- Hairlines, boxes' outlines. -/
  rule : Rgba
  /-- Box fills. -/
  surface : Rgba
  /-- The accent: emphasis, the main flow (the brand's teal). -/
  accent : Rgba
  /-- A tint of the accent for filled areas. -/
  accentSoft : Rgba
  /-- The second accent (the navy). -/
  accent2 : Rgba
  /-- The brand's gold: callouts, what a figure points at. -/
  gold : Rgba
  /-- Text on gold. -/
  onGold : Rgba
  /-- A good outcome (allowed, passed). -/
  good : Rgba
  /-- A bad outcome (refused, an error). -/
  bad : Rgba
  /-- A warning, a guarded path. -/
  warn : Rgba
  /-- The veil over what a screenshot figure does not point at. -/
  veil : Rgba
deriving Inhabited

/-- A stop of a brand gradient (`IdeilArt.Brand`), by position in its list. -/
def brandStop (g : IdeilArt.Gradient) (i : Nat) : Rgba := (g.stops[i]?.map (·.2)).getD (hex 0)

/-- The light theme: the manual's light tokens on a white page; the gold is the turnstile's deep
gold and the navy the tile's middle stop. -/
def light : Palette where
  page := hex 0xffffff
  ink := hex 0x1d232b
  muted := hex 0x56606b
  rule := hex 0xc9d1d9
  surface := hex 0xf5f7f9
  accent := hex 0x0b6c74
  accentSoft := alpha (hex 0x0b6c74) 28
  accent2 := brandStop IdeilArt.background 1
  gold := brandStop IdeilArt.gold 1
  onGold := hex 0x1d1a12
  good := hex 0x1f8a5c
  bad := hex 0xc0392b
  warn := hex 0xb7791f
  veil := alpha (hex 0x0a0f18) 110

/-- The dark theme: the manual's dark tokens on Verso's dark page; the gold is the turnstile's
light gold. -/
def dark : Palette where
  page := hex 0x16181d
  ink := hex 0xdfe2e7
  muted := hex 0x9aa5b1
  rule := hex 0x4a5360
  surface := hex 0x1f242c
  accent := hex 0x5cc4cb
  accentSoft := alpha (hex 0x5cc4cb) 34
  accent2 := hex 0x9fd8ff
  gold := brandStop IdeilArt.gold 0
  onGold := hex 0x1d1a12
  good := hex 0x54c08e
  bad := hex 0xf07a6a
  warn := hex 0xe3a64a
  veil := alpha (hex 0x000000) 125

/-- The text face: the manual's (Verso's text font). -/
def fontFamily : String := "\"Helvetica Neue\", \"Segoe UI\", Roboto, Arial, sans-serif"

/-- The face of names of declarations and files: the manual's code face. -/
def monoFamily : String := "ui-monospace, \"SF Mono\", Menlo, Consolas, monospace"

/-- The sizes of every figure, in SVG units (CSS pixels at full size). -/
structure Sizes where
  /-- Labels. -/
  text : Float := 13
  /-- Notes and names under a label. -/
  small : Float := 11
  /-- A box's heading. -/
  heading : Float := 14
  /-- A callout's number. -/
  callout : Float := 13
  /-- A callout's disc radius. -/
  calloutRadius : Float := 11
  /-- Corners of boxes. -/
  radius : Float := 7
  /-- Lines and outlines. -/
  stroke : Float := 1.25
  /-- Outlines a figure points with. -/
  outline : Float := 2.5
  /-- The space around a drawing. -/
  margin : Float := 12
  /-- Between boxes. -/
  gap : Float := 18
  /-- Inside a box. -/
  pad : Float := 9
deriving Inhabited

/-- The sizes in use. -/
def sizes : Sizes := {}

/-- The width a label of `n` characters takes at `size` in the text face, measured with PILean's
lettering (whose advances are close to the text face's) and widened by a tenth, so a box sized
with it holds the label in the browser's face too. -/
def textWidth (s : String) (size : Float) : Float :=
  TextEngine.lettering.measure s size * 1.1

/-- The width of a name in the code face at `size` (0.62 em a character). -/
def monoWidth (s : String) (size : Float) : Float := s.length.toFloat * size * 0.62

/-- The style of PILean's graph layout for the manual's diagrams: node sizes from the labels at
the text size, in the text face. -/
def graphStyle : Style := { Style.light with fontFamily, nodeLabelSize := sizes.text }

end IdeilManual.Figures
