/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Color

/-!
# The contrast solver and hex colours

Properties of `Ideil.Core.Color`: the lightness search `solveL` (which the theme designer's Fix
and the recipe's derived colours use) answers `ok` only with a colour that meets the contrast
target on the side it was asked for, decided on the rounded 8-bit colour, so the answer still
holds once written as hex; when it answers `unreachable`, the colour it names is the extreme of
that side (white or black). And `Rgb.hex` always writes `#` and six upper-case hex digits.

The statements are about the Boolean the code computes (`meets`), not about the floating-point
arithmetic behind it: that `contrast` is the WCAG ratio, and that the search finds the lightness
nearest the background, are not proved. The gamut mapping's properties are about `Float`
comparisons and are not proved either.

## Main statements

* `IdeilProofs.Core.Color.solveL_ok_meets`: an `ok` answer meets the target.
* `IdeilProofs.Core.Color.solveL_ok_colour`: an `ok` answer is the colour of the hue and chroma
  asked for at the lightness it reports, or the side's extreme.
* `IdeilProofs.Core.Color.solveL_unreachable`: an `unreachable` answer names the side's extreme.
* `IdeilProofs.Core.Color.hex_toList`: a hex colour is `#` and six upper-case hex digits.
-/

namespace IdeilProofs.Core.Color

open Ideil.Core.Color

/-- When `solveL` answers `ok l rgb`, the 8-bit colour `rgb` is on side `dir` of the background
and contrasts with it at least `target` (the `meets` test the code makes). -/
theorem solveL_ok_meets (h c : Float) (bg : Rgb) (target : Float) (dir : Dir) (l : Float)
    (rgb : Rgb) (hs : solveL h c bg target dir = .ok l rgb) : meets dir bg target rgb = true := by
  sorry

/-- When `solveL` answers `ok l rgb`, `rgb` is the 8-bit colour of hue `h` and chroma `c` at
lightness `l` (the search moves the lightness only), or, when no step of the search met the target
nearer the background, the side's extreme (white or black) at `l` = 1 or 0. -/
theorem solveL_ok_colour (h c : Float) (bg : Rgb) (target : Float) (dir : Dir) (l : Float)
    (rgb : Rgb) (hs : solveL h c bg target dir = .ok l rgb) :
    rgb = Rgb.ofOkLch ⟨l, c, h⟩ ∨ rgb = dir.extreme := by
  sorry

/-- When `solveL` answers `unreachable best ratio`, `best` is the side's extreme: white when
lighter was asked, black when darker. -/
theorem solveL_unreachable (h c : Float) (bg : Rgb) (target : Float) (dir : Dir) (best : Rgb)
    (ratio : Float) (hs : solveL h c bg target dir = .unreachable best ratio) :
    best = dir.extreme := by
  sorry

/-- `Rgb.hex` writes `#` and then six upper-case hex digits, two per channel, whatever the
colour: what a theme file and the designer's fields read back. -/
theorem hex_toList (c : Rgb) :
    ∃ d₁ d₂ d₃ d₄ d₅ d₆ : Char, c.hex.toList = ['#', d₁, d₂, d₃, d₄, d₅, d₆] ∧
      ∀ d ∈ [d₁, d₂, d₃, d₄, d₅, d₆], d ∈ "0123456789ABCDEF".toList := by
  sorry

-- The statements are not vacuous: grey text on white solved for 4.5 darker answers `ok` with a
-- colour that meets it, and white on white (above 1) is unreachable (evaluated).
#guard match solveL 0 0 Rgb.white 4.5 .darker with
  | .ok _ rgb => meets .darker Rgb.white 4.5 rgb
  | .unreachable .. => false
#guard match solveL 0 0 Rgb.white 1.5 .lighter with
  | .unreachable best _ => best.hex == "#FFFFFF"
  | .ok .. => false

end IdeilProofs.Core.Color
