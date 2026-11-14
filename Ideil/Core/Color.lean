/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Hex

/-!
# Colour science

The colour arithmetic the theme designer builds on: 8-bit sRGB and its linear light, Björn
Ottosson's OKLab and its polar form OKLCH, mapping an OKLCH colour into the sRGB gamut, the WCAG 2
relative luminance and contrast ratio, the lightness that reaches a contrast target, and the
machinery for simulating colour-vision deficiencies. Everything here is pure arithmetic on
`Float`s; nothing is drawn or read.

## Main definitions

* `Rgb`: an 8-bit sRGB colour; `Rgb.hex` writes it `#RRGGBB`.
* `RgbF`: three `Float` channels, sRGB-encoded or linear as each function says;
  `RgbF.toRgb` rounds to 8 bits.
* `OkLab`, `OkLch`: Ottosson's perceptual space and its lightness / chroma / hue form;
  `linearToOkLab`, `OkLab.toLinear`, `OkLab.toLch`, `OkLch.toLab`, `deltaEOK`.
* `gamutMap`: an OKLCH colour inside sRGB by CSS Color 4's chroma reduction.
* `relLum`, `contrast`: the WCAG 2 relative luminance and contrast ratio.
* `solveL`: the lightness, for a fixed hue and chroma, whose 8-bit colour reaches a contrast target
  against a background on a given side of it (`Solved`).
* `Cvd`, `Mat3`, `simulateWith`, `simulate?`: colour-vision-deficiency simulation as a 3×3 matrix
  in linear light.

## Implementation notes

* Hue is in degrees, in `[0, 360)`; an achromatic colour gets hue 0.
* `gamutMap` follows CSS Color 4 section "Gamut Mapping" (binary search on chroma at fixed
  lightness and hue, just-noticeable difference 0.02 in ΔE OK, ε 0.0001), with a fixed bound on the
  number of halvings so that it is a plain `for` loop; its result is clamped into `[0, 1]`, so it is
  inside sRGB whatever the input (also `NaN`).
* The WCAG linearisation threshold is 0.04045 (WCAG 2.2; the 0.03928 of earlier WCAG 2 texts gives
  the same value for every 8-bit channel).
* `solveL` decides on the rounded 8-bit colour, so its answer holds after writing the colour as hex.
  It keeps the invariant "the upper end meets the target" through a bisection, so `Solved.ok` always
  meets the target; `Solved.unreachable` means the extreme (white or black) does not.
* `cvdMatrix?` has no matrices yet: the published values of Machado, Oliveira and Fernandes (2009)
  come without stated terms of use, so `simulate?` answers `none` until they are cleared.
  `simulateWith` is the machinery the matrices plug into.
* No APCA.

## References

* <https://bottosson.github.io/posts/oklab/> (OKLab and its matrices).
* <https://www.w3.org/TR/css-color-4/> (OKLCH, gamut mapping).
* <https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html> (WCAG 2 contrast).
* `docs/decisions/WP7-TH1-colour-core.md`: the choices made here.
-/

namespace Ideil.Core.Color

/-! ### Types -/

/-- An 8-bit sRGB colour. -/
structure Rgb where
  /-- Red, 0 to 255. -/
  r : UInt8
  /-- Green, 0 to 255. -/
  g : UInt8
  /-- Blue, 0 to 255. -/
  b : UInt8
deriving Repr, BEq, Inhabited, Hashable

/-- Three `Float` channels on the unit scale: sRGB-encoded or linear light, as each function says.
-/
structure RgbF where
  /-- Red. -/
  r : Float
  /-- Green. -/
  g : Float
  /-- Blue. -/
  b : Float
deriving Repr, Inhabited

/-- A colour in OKLab: perceived lightness `l` (0 black, 1 white) and the opponent axes `a`
(green to red) and `b` (blue to yellow). -/
structure OkLab where
  /-- Lightness. -/
  l : Float
  /-- Green (negative) to red (positive). -/
  a : Float
  /-- Blue (negative) to yellow (positive). -/
  b : Float
deriving Repr, Inhabited

/-- A colour in OKLCH: lightness, chroma (distance from grey) and hue in degrees. -/
structure OkLch where
  /-- Lightness, as `OkLab.l`. -/
  l : Float
  /-- Chroma, `√(a² + b²)`. -/
  c : Float
  /-- Hue in degrees. -/
  h : Float
deriving Repr, Inhabited

/-! ### 8-bit sRGB -/

namespace Rgb

/-- `#FFFFFF`. -/
def white : Rgb := ⟨255, 255, 255⟩

/-- `#000000`. -/
def black : Rgb := ⟨0, 0, 0⟩

/-- `#RRGGBB`, upper case (the theme file's spelling). -/
def hex (c : Rgb) : String := Hex.rgbHexUpper c.r.toNat c.g.toNat c.b.toNat

/-- The channels on the unit scale, still sRGB-encoded. -/
def toRgbF (c : Rgb) : RgbF :=
  ⟨c.r.toNat.toFloat / 255, c.g.toNat.toFloat / 255, c.b.toNat.toFloat / 255⟩

end Rgb

/-- `x` clamped into `[0, 1]`; `NaN` gives 0. -/
def clampUnit (x : Float) : Float := if x ≥ 0 then (if x ≤ 1 then x else 1) else 0

/-- The nearest 8-bit value of a unit-scale channel (clamped first; `NaN` gives 0). -/
def toByte (x : Float) : UInt8 :=
  let v := (clampUnit x * 255).round
  if v ≥ 255 then 255 else if v ≥ 0 then v.toUInt8 else 0

/-- One sRGB-encoded channel to linear light (the sRGB transfer curve, extended linearly below 0).
-/
def decode (x : Float) : Float :=
  if x ≤ 0.04045 then x / 12.92 else Float.pow ((x + 0.055) / 1.055) 2.4

/-- One linear-light channel to sRGB encoding, the inverse of `decode`. -/
def encode (x : Float) : Float :=
  if x ≤ 0.0031308 then 12.92 * x else 1.055 * Float.pow x (1 / 2.4) - 0.055

namespace RgbF

/-- Each channel through `f`. -/
def map (f : Float → Float) (c : RgbF) : RgbF := ⟨f c.r, f c.g, f c.b⟩

/-- Every channel in `[0, 1]` (no tolerance; `NaN` is outside). -/
def inUnit (c : RgbF) : Bool :=
  0 ≤ c.r && c.r ≤ 1 && 0 ≤ c.g && c.g ≤ 1 && 0 ≤ c.b && c.b ≤ 1

/-- Every channel clamped into `[0, 1]`. -/
def clamp (c : RgbF) : RgbF := c.map clampUnit

/-- sRGB-encoded channels to linear light. -/
def toLinear (c : RgbF) : RgbF := c.map decode

/-- Linear-light channels to sRGB encoding. -/
def ofLinear (c : RgbF) : RgbF := c.map encode

/-- sRGB-encoded channels rounded to the nearest 8-bit colour (clamped first). -/
def toRgb (c : RgbF) : Rgb := ⟨toByte c.r, toByte c.g, toByte c.b⟩

end RgbF

/-! ### OKLab and OKLCH -/

/-- Linear sRGB to OKLab (Ottosson's two matrices with a cube root between). -/
def linearToOkLab (c : RgbF) : OkLab :=
  let l := 0.4122214708 * c.r + 0.5363325363 * c.g + 0.0514459929 * c.b
  let m := 0.2119034982 * c.r + 0.6806995451 * c.g + 0.1073969566 * c.b
  let s := 0.0883024619 * c.r + 0.2817188376 * c.g + 0.6299787005 * c.b
  let (l, m, s) := (l.cbrt, m.cbrt, s.cbrt)
  ⟨0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
   1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
   0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s⟩

/-- OKLab to linear sRGB, the inverse of `linearToOkLab` (outside `[0, 1]` for a colour outside
the sRGB gamut). -/
def OkLab.toLinear (c : OkLab) : RgbF :=
  let l := c.l + 0.3963377774 * c.a + 0.2158037573 * c.b
  let m := c.l - 0.1055613458 * c.a - 0.0638541728 * c.b
  let s := c.l - 0.0894841775 * c.a - 1.2914855480 * c.b
  let (l, m, s) := (l * l * l, m * m * m, s * s * s)
  ⟨4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
   -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
   -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s⟩

/-- π, for the degree conversions. -/
def pi : Float := 3.14159265358979323846

/-- OKLab to OKLCH; the hue in `[0, 360)`, 0 for grey. -/
def OkLab.toLch (c : OkLab) : OkLch :=
  let h := Float.atan2 c.b c.a * 180 / pi
  ⟨c.l, Float.sqrt (c.a * c.a + c.b * c.b), if h < 0 then h + 360 else h⟩

/-- OKLCH to OKLab. -/
def OkLch.toLab (c : OkLch) : OkLab :=
  let r := c.h * pi / 180
  ⟨c.l, c.c * Float.cos r, c.c * Float.sin r⟩

/-- OKLCH to linear sRGB, not clipped. -/
def OkLch.toLinear (c : OkLch) : RgbF := c.toLab.toLinear

/-- The OKLab coordinates of an 8-bit colour. -/
def Rgb.toOkLab (c : Rgb) : OkLab := linearToOkLab c.toRgbF.toLinear

/-- The OKLCH coordinates of an 8-bit colour. -/
def Rgb.toOkLch (c : Rgb) : OkLch := c.toOkLab.toLch

/-- ΔE OK: the Euclidean distance in OKLab (CSS Color 4's colour difference). -/
def deltaEOK (x y : OkLab) : Float :=
  let (dl, da, db) := (x.l - y.l, x.a - y.a, x.b - y.b)
  Float.sqrt (dl * dl + da * da + db * db)

/-! ### Gamut mapping -/

/-- The just-noticeable difference of CSS Color 4's gamut mapping, in ΔE OK. -/
def jnd : Float := 0.02

/-- The chroma precision at which `gamutMap`'s search stops. -/
def gamutEps : Float := 0.0001

/-- The most halvings `gamutMap` makes: enough to bring any finite chroma below `gamutEps` long
before it ends (64 halvings divide by more than 10¹⁹). -/
def gamutSteps : Nat := 64

/-- `OkLch.toLab` with the hue's cosine `cs` and sine `sn` given (the same numbers). -/
def OkLch.toLabWith (c : OkLch) (cs sn : Float) : OkLab := ⟨c.l, c.c * cs, c.c * sn⟩

/-- `clipOf` with the hue's cosine `cs` and sine `sn` given (the same numbers). -/
def clipOfWith (c : OkLch) (cs sn : Float) : RgbF × Float :=
  let lab := c.toLabWith cs sn
  let cl := lab.toLinear.clamp
  (cl, deltaEOK (linearToOkLab cl) lab)

/-- An OKLCH colour clipped into sRGB, in linear light, with its ΔE OK from the unclipped one. -/
def clipOf (c : OkLch) : RgbF × Float :=
  let cl := c.toLinear.clamp
  (cl, deltaEOK (linearToOkLab cl) c.toLab)

/-- `gamutMap` with the hue's cosine `cs` and sine `sn` given (the same numbers; a caller that
maps many colours of one hue computes them once). -/
def gamutMapWith (c : OkLch) (cs sn : Float) : RgbF := Id.run do
  if c.l ≥ 1 then return ⟨1, 1, 1⟩
  if c.l ≤ 0 then return ⟨0, 0, 0⟩
  let lin := (c.toLabWith cs sn).toLinear
  if lin.inUnit then return lin.ofLinear.clamp
  let (cl0, e0) := clipOfWith c cs sn
  if e0 < jnd then return cl0.ofLinear.clamp
  let mut lo := 0.0
  let mut hi := c.c
  let mut loIn := true
  let mut clipped := cl0
  for _ in [0:gamutSteps] do
    if hi - lo ≤ gamutEps then break
    let mid := (lo + hi) / 2
    let cur : OkLch := { c with c := mid }
    if loIn && (cur.toLabWith cs sn).toLinear.inUnit then
      lo := mid
      continue
    let (cl, e) := clipOfWith cur cs sn
    clipped := cl
    if e < jnd then
      if jnd - e < gamutEps then return clipped.ofLinear.clamp
      loIn := false
      lo := mid
    else
      hi := mid
  return clipped.ofLinear.clamp

/-- An OKLCH colour inside sRGB, sRGB-encoded, by CSS Color 4's gamut mapping: lightness 1 or more
is white, 0 or less black; a colour already inside is kept; otherwise chroma is reduced at fixed
lightness and hue until clipping the colour moves it less than `jnd`, and the clipped colour is
the answer. Every channel of the result is in `[0, 1]`. -/
def gamutMap (c : OkLch) : RgbF :=
  let r := c.h * pi / 180
  gamutMapWith c (Float.cos r) (Float.sin r)

/-- The 8-bit colour of an OKLCH colour, gamut-mapped and rounded. -/
def Rgb.ofOkLch (c : OkLch) : Rgb := (gamutMap c).toRgb

/-- `(gamutMapWith ⟨l, c, h⟩ cs sn).toRgb` (the hue's cosine `cs` and sine `sn` given): for a
colour inside sRGB the same arithmetic on plain numbers, without building the intermediate
colours; `gamutMapWith` otherwise. -/
def Rgb.ofOkLchWith (l c h cs sn : Float) : Rgb :=
  if l ≥ 1 || l ≤ 0 then (gamutMapWith ⟨l, c, h⟩ cs sn).toRgb else
  let (a, b) := (c * cs, c * sn)
  -- `OkLab.toLinear`
  let l' := l + 0.3963377774 * a + 0.2158037573 * b
  let m' := l - 0.1055613458 * a - 0.0638541728 * b
  let s' := l - 0.0894841775 * a - 1.2914855480 * b
  let (l3, m3, s3) := (l' * l' * l', m' * m' * m', s' * s' * s')
  let r := 4.0767416621 * l3 - 3.3077115913 * m3 + 0.2309699292 * s3
  let g := -1.2684380046 * l3 + 2.6097574011 * m3 - 0.3413193965 * s3
  let bl := -0.0041960863 * l3 - 0.7034186147 * m3 + 1.7076147010 * s3
  if 0 ≤ r && r ≤ 1 && 0 ≤ g && g ≤ 1 && 0 ≤ bl && bl ≤ 1 then
    ⟨toByte (clampUnit (encode r)), toByte (clampUnit (encode g)), toByte (clampUnit (encode bl))⟩
  else (gamutMapWith ⟨l, c, h⟩ cs sn).toRgb

/-! ### WCAG 2 contrast -/

/-- `decode` of every 8-bit channel value on the unit scale (`Rgb.toRgbF`'s), by value. -/
def decodeTable : Array Float := (Array.range 256).map fun i => decode (i.toFloat / 255)

/-- The WCAG 2 relative luminance of an 8-bit colour, from 0 (black) to 1 (white): the channels
through `decode` (read from `decodeTable`), weighted. -/
def relLum (c : Rgb) : Float :=
  0.2126 * decodeTable[c.r.toNat]! + 0.7152 * decodeTable[c.g.toNat]! +
    0.0722 * decodeTable[c.b.toNat]!

/-- The WCAG 2 contrast ratio of two colours, from 1 to 21, symmetric in its arguments. -/
def contrast (x y : Rgb) : Float :=
  let (a, b) := (relLum x, relLum y)
  (max a b + 0.05) / (min a b + 0.05)

/-! ### The lightness solver -/

/-- Which side of the background a foreground is solved on. -/
inductive Dir where
  /-- At least as light as the background (luminance not lower). -/
  | lighter
  /-- At most as light as the background (luminance not higher). -/
  | darker
deriving Repr, BEq, Inhabited

/-- The side with more room for contrast against `bg`: lighter when white contrasts with it at
least as much as black does. -/
def Dir.toward (bg : Rgb) : Dir :=
  if contrast Rgb.white bg ≥ contrast Rgb.black bg then .lighter else .darker

/-- The extreme colour on a side: white when lighter, black when darker. -/
def Dir.extreme : Dir → Rgb
  | .lighter => Rgb.white
  | .darker => Rgb.black

/-- `c` is on side `dir` of `bg` and contrasts with it at least `target`. -/
def meets (dir : Dir) (bg : Rgb) (target : Float) (c : Rgb) : Bool :=
  let side := match dir with
    | .lighter => relLum c ≥ relLum bg
    | .darker => relLum c ≤ relLum bg
  side && contrast c bg ≥ target

/-- The answer of `solveL`. -/
inductive Solved where
  /-- Lightness `l` gives `rgb`, which meets the target. -/
  | ok (l : Float) (rgb : Rgb)
  /-- Not even the extreme on that side meets the target: `best` is that extreme, `ratio` its
  contrast with the background. -/
  | unreachable (best : Rgb) (ratio : Float)
deriving Repr, Inhabited

/-- The number of halvings `solveL` makes (lightness to better than 10⁻⁹). -/
def solveSteps : Nat := 32

/-- The lightness, for hue `h` and chroma `c`, whose gamut-mapped 8-bit colour meets `target`
against `bg` on side `dir`, as close to the background as the search finds: a bisection on
lightness in `[0, 1]` that keeps the end farther from the background meeting the target (white at
1, black at 0). The test is made on the rounded colour, so the result still meets the target when
written as hex. `Solved.unreachable` when white (lighter) or black (darker) does not meet it. -/
def solveL (h c : Float) (bg : Rgb) (target : Float) (dir : Dir) : Solved := Id.run do
  let ext := dir.extreme
  if !meets dir bg target ext then return .unreachable ext (contrast ext bg)
  -- the hue's cosine and sine once (`gamutMapWith`), and the background's luminance once
  let r := h * pi / 180
  let (cs, sn) := (Float.cos r, Float.sin r)
  let at? (l : Float) : Rgb := Rgb.ofOkLchWith l c h cs sn
  let lb := relLum bg
  let meets (c : Rgb) : Bool :=
    let lc := relLum c
    let side := match dir with
      | .lighter => lc ≥ lb
      | .darker => lc ≤ lb
    side && (max lc lb + 0.05) / (min lc lb + 0.05) ≥ target
  -- `good` meets the target, `bad` is the other end; both move toward each other
  let mut good : Float := if dir == .lighter then 1 else 0
  let mut bad : Float := if dir == .lighter then 0 else 1
  let mut best := ext
  for _ in [0:solveSteps] do
    let mid := (good + bad) / 2
    let rgb := at? mid
    if meets rgb then
      good := mid
      best := rgb
    else
      bad := mid
  return .ok good best

/-! ### Colour-vision deficiency -/

/-- The three dichromacies the designer previews. -/
inductive Cvd where
  /-- No working long-wavelength cones (red-blind). -/
  | protan
  /-- No working medium-wavelength cones (green-blind). -/
  | deutan
  /-- No working short-wavelength cones (blue-blind). -/
  | tritan
deriving Repr, BEq, Inhabited

/-- A 3×3 matrix, row by row. -/
structure Mat3 where
  /-- Row 1, column 1. -/
  m00 : Float
  /-- Row 1, column 2. -/
  m01 : Float
  /-- Row 1, column 3. -/
  m02 : Float
  /-- Row 2, column 1. -/
  m10 : Float
  /-- Row 2, column 2. -/
  m11 : Float
  /-- Row 2, column 3. -/
  m12 : Float
  /-- Row 3, column 1. -/
  m20 : Float
  /-- Row 3, column 2. -/
  m21 : Float
  /-- Row 3, column 3. -/
  m22 : Float
deriving Repr, Inhabited

/-- The identity matrix. -/
def Mat3.id : Mat3 := ⟨1, 0, 0, 0, 1, 0, 0, 0, 1⟩

/-- The matrix times the column `(r, g, b)`. -/
def Mat3.apply (m : Mat3) (v : RgbF) : RgbF :=
  ⟨m.m00 * v.r + m.m01 * v.g + m.m02 * v.b,
   m.m10 * v.r + m.m11 * v.g + m.m12 * v.b,
   m.m20 * v.r + m.m21 * v.g + m.m22 * v.b⟩

/-- `c` as seen through the simulation matrix `m`, applied in linear light, clamped and rounded.
-/
def simulateWith (m : Mat3) (c : Rgb) : Rgb :=
  (m.apply c.toRgbF.toLinear).clamp.ofLinear.toRgb

/-- The simulation matrix of a deficiency at full severity. None is included yet: the published
matrices (Machado, Oliveira and Fernandes 2009) carry no stated terms of use, so every kind
answers `none` until the terms are cleared and the values added here. -/
def cvdMatrix? (_ : Cvd) : Option Mat3 := none

/-- `c` as a viewer with the deficiency `k` sees it, or `none` while `cvdMatrix? k` is missing. -/
def simulate? (k : Cvd) (c : Rgb) : Option Rgb := (cvdMatrix? k).map (simulateWith · c)

end Ideil.Core.Color
