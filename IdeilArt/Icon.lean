/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilArt.Brand
import PILean.Raster.Blur

/-!
# The app icon and the Welcome mark

IDEiL's mark: on a 1024-pixel canvas, the standard 824-pixel macOS rounded square (radius 185) with
a soft drop shadow, filled with the brand's tile gradient (`IdeilArt.background`), and a turnstile
(⊢) of two bars in the gold gradient (`IdeilArt.gold`). Every size is drawn from this description
directly (`render`), so 16 and 32 pixels are as sharp as the geometry allows: at 64 pixels and
below the bars' leading edges are snapped to whole pixels, a bar thinner than a pixel is widened to
one, and at 32 and below the bars end on whole pixels.

The macOS icon is the ten sizes of `iconset` packed by `iconutil`; the Welcome page's mark is the
icon at `logoSize` pixels (64 points at 4×), the manual's logo the same file.
-/

namespace IdeilArt.Icon

open PILean PILean.Raster

/-- The canvas the geometry is given on, in pixels. -/
def canvas : Float := 1024

/-- The rounded square's side. -/
def tile : Float := 824

/-- Its corner radius. -/
def radius : Float := 185

/-- Its inset from the canvas's edges. -/
def pad : Float := (canvas - tile) / 2

/-- The shadow: the tile's shape moved this far down, black at alpha 90, blurred by a Gaussian of
this standard deviation (all on the 1024 canvas). -/
def shadowDrop : Float := 14

/-- The shadow's standard deviation on the 1024 canvas. -/
def shadowSigma : Float := 18

/-- The turnstile: the width and height of its box, the bars' thickness, the corner rounding as a
fraction of the thickness, the optical shift right (a fraction of the gap between the box's centre
and the bars' centroid) and the optical lift up (pixels), all on the 1024 canvas. -/
structure Turnstile where
  /-- The box's side. -/
  extent : Float := 512
  /-- The bars' thickness. -/
  stroke : Float := 77
  /-- The corner radius over the thickness. -/
  soft : Float := 0.18
  /-- The optical shift. -/
  shift : Float := 0.28
  /-- The optical lift. -/
  lift : Float := 6

/-- The shipped turnstile. -/
def turnstile : Turnstile := {}

/-- The two bars `(x0, y0, x1, y1)` on the 1024 canvas: the vertical bar the full extent at the
left, the horizontal bar from its left edge to the box's right edge at mid-height; the box
centred, moved right by `shift` times the gap between the box's centre and the area centroid, and
up by `lift`. -/
def bars (t : Turnstile) : Array (Float × Float × Float × Float) :=
  let (w, e) := (t.stroke, t.extent)
  let (av, xv) := (w * e, w / 2)
  let (ah, xh) := ((e - w) * w, w + (e - w) / 2)
  let cx := (av * xv + ah * xh) / (av + ah)
  let x0 := canvas / 2 - e / 2 + t.shift * (e / 2 - cx)
  let y0 := canvas / 2 - e / 2 - t.lift
  let ym := y0 + e / 2
  #[(x0, y0, x0 + w, y0 + e), (x0, ym - w / 2, x0 + e, ym + w / 2)]

/-- `v` rounded to the nearest whole number (halves away from zero, as Python's `round` is not;
the difference never matters here, where no coordinate is a half). -/
def rnd (v : Float) : Float := (v + 0.5).floor

/-- The bars at `n` pixels, hinted at 64 pixels and below (see the module docstring). -/
def hintedBars (t : Turnstile) (n : Nat) : Array (Float × Float × Float × Float) := Id.run do
  let k := n.toFloat / canvas
  let mut out := #[]
  let mut vx := 0.0
  let mut i := 0
  for (x0, y0, x1, y1) in bars t do
    let (x0, y0, x1, y1) := (x0 * k, y0 * k, x1 * k, y1 * k)
    if n > 64 then
      out := out.push (x0, y0, x1, y1)
    else
      let (x0, x1) := if i == 0 && x1 - x0 < 1 then ((x0 + x1) / 2 - 0.5, (x0 + x1) / 2 + 0.5)
        else (x0, x1)
      let (y0, y1) := if i == 1 && y1 - y0 < 1 then ((y0 + y1) / 2 - 0.5, (y0 + y1) / 2 + 0.5)
        else (y0, y1)
      let x0 := if i == 1 then (out[0]!).1 - vx else x0
      if i == 0 then vx := rnd x0 - x0
      let dy := if i == 1 then rnd y0 - y0 else 0
      let (x0, x1, y0, y1) := (x0 + vx, x1 + vx, y0 + dy, y1 + dy)
      let (x1, y0, y1) :=
        if n ≤ 32 then (if i == 0 then (x1, rnd y0, rnd y1) else (rnd x1, y0, y1))
        else (x1, y0, y1)
      out := out.push (x0, y0, x1, y1)
    i := i + 1
  return out

/-- The icon at `n × n` pixels: the shadow, the tile and the turnstile, mixed in the sRGB encoding
as the icon was first drawn. -/
def render (n : Nat) (t : Turnstile := turnstile) : Image :=
  let k := n.toFloat / canvas
  let d := Draw.new n n ⟨0, 0, 0, 0⟩ .srgb
  let tilePath := Outline.roundedRect (pad * k) (pad * k) (tile * k) (tile * k) (radius * k)
  let d := d.dropShadow tilePath 0 (shadowDrop * k) (shadowSigma * k) ⟨0, 0, 0, 90⟩
  let d := d.fill tilePath (background.paint (pad * k) (pad * k) ((pad + tile) * k)
    ((pad + tile) * k))
  let r := t.soft * t.stroke * k
  let bs := hintedBars t n
  let shape := bs.foldl (init := Outline.empty) fun p (x0, y0, x1, y1) =>
    p.append (Outline.roundedRect x0 y0 (x1 - x0) (y1 - y0) (if r ≥ 1 / 8 then r else 0))
  -- the gold spans the turnstile's unhinted bounding box
  let raw := bars t
  let (bx0, by0, _, by1) := raw[0]!
  let (_, _, bx1, _) := raw[1]!
  let d := d.fill shape (gold.paint (bx0 * k) (by0 * k) (bx1 * k) (by1 * k))
  d.toImage

/-- The Welcome page's mark: the icon at 256 pixels (64 points at 1×, 2× and 4×). -/
def logoSize : Nat := 256

/-- The macOS iconset: each file's name and its size in pixels (16 to 512 points at 1× and 2×). -/
def iconset : Array (String × Nat) := Id.run do
  let mut out := #[]
  for n in [16, 32, 128, 256, 512] do
    out := out.push (s!"icon_{n}x{n}.png", n)
    out := out.push (s!"icon_{n}x{n}@2x.png", 2 * n)
  return out

end IdeilArt.Icon
