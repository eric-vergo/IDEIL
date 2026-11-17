/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Color
import LeanTests.Support.Check

/-!
# Colour core tests

Run from `LeanTests/Gui.lean`'s `main`. Checks of `Ideil.Core.Color`:

1. OKLab and OKLCH of the sRGB primaries and white against the published values (CSS Color 4's
   sample conversions, Ottosson's matrices);
2. WCAG 2 ratios with known values (`#777777` on white 4.48, `#767676` 4.54, black on white 21);
3. 8-bit round trips (every grey and a thousand seeded colours survive sRGB → OKLCH → sRGB), the hex
   spelling and the rounding of out-of-range and `NaN` channels;
4. gamut mapping: a colour inside sRGB is kept, lightness 1 is white, and for a thousand seeded
   OKLCH colours (and `NaN`) the result is inside sRGB and its chroma not above the input's;
5. `solveL` on a thousand seeded hues, chromas, backgrounds, targets and sides: every `ok` meets
   its target on its side after writing the colour as hex and reading it back, and every
   `unreachable` is a case where white or black does not meet it either;
6. the colour-vision simulation: the identity matrix changes no colour, and every deficiency answers
   `none` while its matrix is missing.
-/

namespace ThColor

open Ideil.Core Ideil.Core.Color
open LeanTests.Support (Check)

/-- `|x - y| ≤ tol`. -/
private def near (x y tol : Float) : Bool := Float.abs (x - y) ≤ tol

/-- `#RRGGBB` read back as a colour (the test's own parser, by `Hex.hexVal?`). -/
private def ofHex? (s : String) : Option Rgb := do
  let cs := s.toList
  guard (cs.length == 7 && cs.head? == some '#')
  let ds ← (cs.drop 1).mapM Hex.hexVal?
  let byte (i : Nat) : UInt8 := (ds.getD i 0 * 16 + ds.getD (i + 1) 0).toUInt8
  return ⟨byte 0, byte 2, byte 4⟩

/-- A seeded stream of numbers, so that every run checks the same inputs. -/
private structure Gen where
  g : StdGen

/-- A number in `[lo, hi]` with a resolution of 10⁻⁶ of the range. -/
private def Gen.float (s : Gen) (lo hi : Float) : Float × Gen :=
  let (n, g) := randNat s.g 0 1000000
  (lo + (hi - lo) * n.toFloat / 1000000, ⟨g⟩)

/-- A natural number in `[lo, hi]`. -/
private def Gen.nat (s : Gen) (lo hi : Nat) : Nat × Gen :=
  let (n, g) := randNat s.g lo hi
  (n, ⟨g⟩)

/-- A random 8-bit colour. -/
private def Gen.rgb (s : Gen) : Rgb × Gen :=
  let (r, s) := s.nat 0 255
  let (g, s) := s.nat 0 255
  let (b, s) := s.nat 0 255
  (⟨r.toUInt8, g.toUInt8, b.toUInt8⟩, s)

/-- `n` seeded random 8-bit colours. -/
private def rgbs (seed n : Nat) : Array Rgb := Id.run do
  let mut s : Gen := ⟨mkStdGen seed⟩
  let mut out := #[]
  for _ in [0:n] do
    let (c, s') := s.rgb
    out := out.push c
    s := s'
  return out

/-- `n` seeded random OKLCH colours: lightness in `[-0.1, 1.1]`, chroma in `[0, 0.5]`, any hue. -/
private def lchs (seed n : Nat) : Array OkLch := Id.run do
  let mut s : Gen := ⟨mkStdGen seed⟩
  let mut out := #[]
  for _ in [0:n] do
    let (l, s1) := s.float (-0.1) 1.1
    let (c, s2) := s1.float 0 0.5
    let (h, s3) := s2.float 0 360
    out := out.push ⟨l, c, h⟩
    s := s3
  return out

/-- One `solveL` case: hue, chroma, background, target, side. -/
private structure Case where
  h : Float
  c : Float
  bg : Rgb
  target : Float
  dir : Dir

/-- `n` seeded `solveL` cases: chroma up to 0.37 (beyond every sRGB colour), targets from 1 to 21
with most between 1.5 and 8, the side with more room four times in five. -/
private def cases (seed n : Nat) : Array Case := Id.run do
  let mut s : Gen := ⟨mkStdGen seed⟩
  let mut out := #[]
  for _ in [0:n] do
    let (h, s1) := s.float 0 360
    let (c, s2) := s1.float 0 0.37
    let (bg, s3) := s2.rgb
    let (k, s4) := s3.nat 0 9
    let (t, s5) := if k == 0 then s4.float 1 21 else s4.float 1.5 8
    let (d, s6) := s5.nat 0 9
    let dir := if d == 0 then .lighter else if d == 1 then .darker else Dir.toward bg
    out := out.push ⟨h, c, bg, t, dir⟩
    s := s6
  return out

/-- The checks of the colour core (the module docstring lists them). -/
def run (ck : Check) : IO Unit := do
  -- 1. OKLab / OKLCH reference values
  let refs : List (String × Rgb × OkLab × OkLch) := [
    ("red", ⟨255, 0, 0⟩, ⟨0.627955, 0.224863, 0.125846⟩, ⟨0.627955, 0.257683, 29.2339⟩),
    ("green", ⟨0, 255, 0⟩, ⟨0.866440, -0.233888, 0.179498⟩, ⟨0.866440, 0.294827, 142.4953⟩),
    ("blue", ⟨0, 0, 255⟩, ⟨0.452014, -0.032457, -0.311528⟩, ⟨0.452014, 0.313214, 264.0520⟩),
    ("white", Rgb.white, ⟨1, 0, 0⟩, ⟨1, 0, 0⟩)]
  for (n, c, lab, lch) in refs do
    let got := c.toOkLab
    ck s!"colour: {n} converts to its reference OkLab value"
        (near got.l lab.l 1e-4 && near got.a lab.a 1e-4 && near got.b lab.b 1e-4)
      s!"{repr got}"
    let gl := c.toOkLch
    ck s!"colour: {n} converts to its reference OkLch value"
        (near gl.l lch.l 1e-4 && near gl.c lch.c 1e-4 &&
      (lch.c == 0 || near gl.h lch.h 0.01)) s!"{repr gl}"
  ck "colour: black converts to OkLab with zero lightness"
      (let k := Rgb.black.toOkLab; near k.l 0 1e-9 && near k.a 0 1e-9) ""
  -- 2. WCAG 2
  let r77 := contrast ⟨0x77, 0x77, 0x77⟩ Rgb.white
  ck "wcag #777777 on white = 4.48" (near r77 4.48 0.005) s!"{r77}"
  let r76 := contrast ⟨0x76, 0x76, 0x76⟩ Rgb.white
  ck "wcag #767676 on white = 4.54" (near r76 4.54 0.005) s!"{r76}"
  ck "wcag black on white = 21" (near (contrast Rgb.black Rgb.white) 21 1e-9) ""
  ck "wcag a colour on itself = 1" (near (contrast ⟨12, 200, 99⟩ ⟨12, 200, 99⟩) 1 1e-12) ""
  ck "wcag luminance of white and black"
    (near (relLum Rgb.white) 1 1e-9 && relLum Rgb.black == 0) ""
  let sym := (rgbs 11 200).toList.zip (rgbs 12 200).toList |>.all fun (a, b) =>
    contrast a b == contrast b a && contrast a b ≥ 1 && contrast a b ≤ 21
  ck "wcag ratio symmetric, within [1, 21]" sym ""
  -- 3. round trips, hex, rounding
  let greys := (List.range 256).filter fun v =>
    let c : Rgb := ⟨v.toUInt8, v.toUInt8, v.toUInt8⟩
    Rgb.ofOkLch c.toOkLch != c
  ck "every grey survives sRGB → OKLCH → sRGB" greys.isEmpty s!"{greys}"
  let bad := (rgbs 1 1000).filter fun c => Rgb.ofOkLch c.toOkLch != c
  ck "1000 colours survive sRGB → OKLCH → sRGB" bad.isEmpty s!"{bad.size}: {repr (bad.take 3)}"
  ck "colour: hex output is upper case" ((⟨255, 0, 171⟩ : Rgb).hex == "#FF00AB") ""
  let hexBack := (rgbs 2 1000).all fun c => ofHex? c.hex == some c
  ck "colour: hex output reads back to the same colour" hexBack ""
  ck "rounding clamps and maps NaN to 0"
    (toByte (-1) == 0 && toByte 2 == 255 && toByte (0.0 / 0.0) == 0 &&
     toByte (127.5 / 255) == 128 &&
     toByte (127.4 / 255) == 127) ""
  -- 4. gamut mapping
  let inside := (rgbs 3 300).all fun c =>
    let m := gamutMap c.toOkLch
    near m.r c.toRgbF.r 1e-5 && near m.g c.toRgbF.g 1e-5 && near m.b c.toRgbF.b 1e-5
  -- within 10⁻⁵ (Ottosson's ten-digit matrices round-trip to about 10⁻⁷ in linear light)
  ck "gamut map keeps a colour inside sRGB" inside ""
  ck "gamut map: lightness 1 is white, 0 is black"
    ((gamutMap ⟨1, 0.3, 40⟩).toRgb == Rgb.white && (gamutMap ⟨1.2, 0.1, 0⟩).toRgb == Rgb.white &&
     (gamutMap ⟨0, 0.3, 40⟩).toRgb == Rgb.black) ""
  let nan : Float := 0.0 / 0.0
  let probes := lchs 4 1000 ++ #[⟨nan, 0.1, 10⟩, ⟨0.5, nan, 10⟩, ⟨0.5, 0.2, nan⟩, ⟨0.5, 5, 30⟩]
  let outside := probes.filter fun c => !(gamutMap c).inUnit
  ck "gamut-mapped output is inside sRGB" outside.isEmpty s!"{repr (outside.take 3)}"
  let gained := (lchs 5 1000).filter fun c =>
    0 < c.l && c.l < 1 && (linearToOkLab (gamutMap c).toLinear).toLch.c > c.c + jnd
  ck "gamut map never adds chroma" gained.isEmpty s!"{repr (gained.take 3)}"
  let outOf := (lchs 6 1000).filter fun c => 0.05 < c.l && c.l < 0.95 && !c.toLinear.inUnit
  let mapped := outOf.filter fun c => (gamutMap c).inUnit
  ck "gamut map: the seeded set has colours outside sRGB"
    (outOf.size > 300 && mapped.size == outOf.size)
    s!"{outOf.size}"
  -- 5. solveL
  let cs := cases 7 1000
  let mut okN := 0
  let mut unN := 0
  let mut fails : Array String := #[]
  for k in cs do
    match solveL k.h k.c k.bg k.target k.dir with
    | .ok l rgb =>
      okN := okN + 1
      let back := ofHex? rgb.hex
      let good := back == some rgb && back.any (meets k.dir k.bg k.target) &&
        Rgb.ofOkLch ⟨l, k.c, k.h⟩ == rgb
      if !good then fails := fails.push s!"ok {k.bg.hex} {k.target} {l} {rgb.hex}"
    | .unreachable best ratio =>
      unN := unN + 1
      let good := best == k.dir.extreme && !meets k.dir k.bg k.target best &&
        ratio == contrast best k.bg
      if !good then fails := fails.push s!"unreachable {k.bg.hex} {k.target}"
  ck "solveL meets its target after hex rounding, or reports it unreachable (1000 cases)"
    (fails.isEmpty && okN > 500 && unN > 50) s!"ok {okN}, unreachable {unN}, {fails.toList.take 5}"
  let mid : Rgb := ⟨0x1E, 0x1E, 0x1E⟩
  ck "solveL: light text on Dark 2026's editor"
    (match solveL 250 0.1 mid 4.5 .lighter with
     | .ok _ c => contrast c mid ≥ 4.5 && contrast c mid < 4.6
     | _ => false) ""
  ck "solveL: 4.5 above #777777 is unreachable"
    (match solveL 250 0.1 ⟨0x77, 0x77, 0x77⟩ 4.5 .lighter with
     | .unreachable b _ => b == Rgb.white
     | _ => false) ""
  ck "colour: Dir.toward gives the direction to white or black"
      (Dir.toward Rgb.white == .darker && Dir.toward Rgb.black == .lighter &&
    Dir.toward mid == .lighter) ""
  -- 6. colour-vision simulation
  let idOk := (rgbs 8 1000).all fun c => simulateWith Mat3.id c == c
  ck "simulation with the identity matrix keeps every colour" idOk ""
  ck "no deficiency matrix until its terms are cleared"
    ([Cvd.protan, .deutan, .tritan].all fun k => (simulate? k Rgb.white).isNone) ""

end ThColor
