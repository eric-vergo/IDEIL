# WP7-TH1: the colour core

2026-11-13, TH1. The theme designer (seeds and roles, a Check page, one-click Fix that changes only
lightness) needs colour arithmetic the product did not have: OKLab/OKLCH, gamut mapping, WCAG 2
contrast, a lightness solver and colour-blindness simulation. All of it is in one new pure module,
`Ideil/Core/Color.lean`, in the Core layer (no `Lean.*` import), so that every later layer can use it.

## The 8-bit colour type

- **Chosen: a Core type `Ideil.Core.Color.Rgb` with three `UInt8` fields.** The screen's colour
  (`Ideil.Term.Color.rgb r g b`, also `UInt8`) lives in the Term layer, which Core may not import; a
  structure with the same field types converts in one line either way, and `UInt8` makes "inside
  0..255" true by construction, which later proofs need not restate.
- *`Nat × Nat × Nat`* (what the test's WCAG helper took): channels out of range are representable and
  every function would need to clamp. Rejected.
- *Moving the code into the Term layer next to `Color`*: the colour science has nothing to do with the
  terminal, and the UI's recipe code would import a terminal module for it. Rejected.

## The solver's contract

- **Chosen: `solveL h c bg target dir : Solved`, decided on the rounded 8-bit colour.** `Solved.ok l
  rgb` always meets the target on its side: the bisection keeps the end farther from the background
  meeting it (white at lightness 1, black at 0, which gamut mapping gives exactly), so no separate
  "check again after rounding, then nudge" step is needed. `Solved.unreachable best ratio` returns the
  extreme and its ratio, so the Fix can still say how far it gets.
- *Solving in floating point and checking after rounding*: rounding can push the colour below the
  target, and the repair loop that follows has no simple invariant. Rejected.
- The side is an argument (`Dir.lighter`, `Dir.darker`); `Dir.toward bg` names the side with more
  room, for callers that have no rule saying which side.

## Gamut mapping

CSS Color 4's procedure as written (binary search on chroma, JND 0.02, ε 0.0001), with two changes
that do not alter its answers on ordinary input: the loop is a `for` over at most 64 halvings (no
`while`, for proofs; 64 halvings shrink any finite chroma below ε), and the result is clamped into
`[0, 1]`, so it is inside sRGB for every input, `NaN` included.

## Colour-blindness matrices: left out behind a stub

The brief asks for Machado, Oliveira and Fernandes (2009) at severity 1.0, with the terms of use
checked first. The authors' page publishes the matrices with no statement of terms (read 2026-11-13);
the paper itself is an IEEE publication. The terms are therefore unclear, and, as the brief says for
that case, the values are not in the repository: `cvdMatrix?` answers `none` for every kind and
`simulate?` with it. The machinery is in place (`Mat3`, `simulateWith`, applied in linear light), so
adding the matrices once cleared is a data change plus a reference-value test.

## No hex parser

The module writes hex (`Rgb.hex`, upper case like the theme file) but does not parse it: the theme
file's parser (`ThemeSpec.hexBytes?`) already exists in the UI layer, and a second one in Core would
be a parallel helper. The test reads hex back with a few lines over `Hex.hexVal?`.

## Defaults taken, pending the owner's review

1. The colour-blindness matrices are not included until their terms are cleared (above); the Check
   page's colour-blindness view (TH7) waits on that answer.
2. `solveL` returns the lightness closest to the background that meets the target (the smallest change
   in contrast), not the closest to the colour's current lightness; with Fix changing only lightness on
   the side the colour is on, the two agree whenever the current colour fails.
