/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import PILean.Raster.Draw

/-!
# The brand's values

The colours and gradients of IDEiL's mark, as the owner tuned them
(`docs/decisions/WP7-LG1-logo.md`), shared by the app icon (`IdeilArt.Icon`), the disk-image
background (`IdeilArt.Dmg`) and the manual's brand colours (`manual/Manual/Style.lean` states the
same values).

Angles are in degrees from vertical: at 0 a gradient's position 0 is at the top and position 1 at
the bottom; a larger angle swings position 1 toward the bottom right (90 runs left to right, 180
bottom to top). The axis passes through the centre of the box the gradient fills, and positions 0
and 1 touch that box's extreme corners; outside them the colour is clamped.
-/

namespace IdeilArt

open PILean PILean.Raster

/-- An opaque colour. -/
def rgb (r g b : UInt8) : Rgba := ⟨r, g, b, 255⟩

/-- A colour with an alpha. -/
def rgba (c : Rgba) (a : UInt8) : Rgba := { c with a }

/-- A gradient: its angle (see the module docstring) and its stops. -/
structure Gradient where
  /-- Degrees from vertical. -/
  angle : Float
  /-- Positions from 0 to 1 and colours, in order. -/
  stops : Array (Float × Rgba)

/-- The tile's gradient: light teal at the top left through blue to navy at the bottom right. -/
def background : Gradient :=
  { angle := 18, stops := #[(0, rgb 6 128 132), (0.45, rgb 20 72 110), (1, rgb 10 16 48)] }

/-- The turnstile's gold gradient, on its own axis through the turnstile's bounding box: light gold
at the bottom to deep gold at the top. -/
def gold : Gradient :=
  { angle := 198, stops := #[(0, rgb 255 217 138), (1, rgb 217 149 43)] }

/-- `round v` for `0 ≤ v`, as a byte (clamped to 255). -/
def byte (v : Float) : UInt8 := (min 255 (max 0 (v + 0.5).floor)).toUInt8

/-- Colours `a` and `b` mixed: `t = 0` gives `a`, `t = 1` gives `b` (rounded per channel). -/
def lerp (a b : Rgba) (t : Float) : Rgba :=
  let f := fun (x y : UInt8) => byte (x.toFloat + (y.toFloat - x.toFloat) * t)
  ⟨f a.r b.r, f a.g b.g, f a.b b.b, 255⟩

/-- The colour of a stop list at position `t`, clamped to 0..1. -/
def Gradient.at (g : Gradient) (t : Float) : Rgba := Id.run do
  let t := max 0 (min 1 t)
  for i in [0:g.stops.size - 1] do
    let (p0, c0) := g.stops[i]!
    let (p1, c1) := g.stops[i + 1]!
    if t ≤ p1 then return lerp c0 c1 (if p1 == p0 then 0 else (t - p0) / (p1 - p0))
  return (g.stops.back?.map (·.2)).getD (rgb 0 0 0)

/-- The paint of a gradient filling the box `(x0, y0)`–`(x1, y1)` (pixels), along its axis. -/
def Gradient.paint (g : Gradient) (x0 y0 x1 y1 : Float) : Paint :=
  let a := g.angle * 3.141592653589793 / 180
  let (ux, uy) := (Float.sin a, Float.cos a)
  let (cx, cy) := ((x0 + x1) / 2, (y0 + y1) / 2)
  let half := (x1 - x0) / 2 * ux.abs + (y1 - y0) / 2 * uy.abs
  .linear ⟨cx - half * ux, cy - half * uy⟩ ⟨cx + half * ux, cy + half * uy⟩
    (g.stops.map fun (p, c) => ⟨p, c⟩)

/-- The WCAG relative luminance at which black and white text have the same contrast. -/
def balance : Float := Float.sqrt (1.05 * 0.05) - 0.05

/-- Colour `c` mixed toward white or black until its relative luminance is `target` (40 halvings
of the mixing fraction). -/
def withLum (c : Rgba) (target : Float) : Rgba := Id.run do
  let towardWhite := relLum c < target
  let toward := if towardWhite then rgb 255 255 255 else rgb 0 0 0
  let mut lo := 0.0
  let mut hi := 1.0
  for _ in [0:40] do
    let m := (lo + hi) / 2
    if (relLum (lerp c toward m) < target) == towardWhite then lo := m else hi := m
  return lerp c toward ((lo + hi) / 2)

end IdeilArt
