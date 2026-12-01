/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Color

/-!
# The contrast solver and hex colors

These are properties of `Ideil.Core.Color`. The Fix command of the theme designer and the derived
colors of the recipe use the lightness search `solveL`. This search answers `ok` only with a color
that meets the contrast target on the requested side. The search makes this decision on the
rounded 8-bit color, thus the answer stays true after the color is written as hex. When the search
answers `unreachable`, the color that it names is the extreme of that side (white or black).
Also, `Rgb.hex` always writes `#` and six upper-case hex digits.

The statements are about the Boolean that the code calculates (`meets`). They are not about the
floating-point arithmetic behind it. Two properties are not proved: that `contrast` is the WCAG
ratio, and that the search finds the lightness nearest to the background. The properties of the
gamut mapping are about `Float` comparisons, and they are not proved either.

## Main statements

* `IdeilProofs.Core.Color.solveL_ok_meets`: an `ok` answer meets the target.
* `IdeilProofs.Core.Color.solveL_ok_colour`: an `ok` answer is the color of the requested hue and
  chroma at the lightness that it reports. Or it is the extreme of the side, with the lightness at
  the end of that side (1 or 0).
* `IdeilProofs.Core.Color.solveL_unreachable`: an `unreachable` answer names the extreme of the
  side.
* `IdeilProofs.Core.Color.hex_toList`: a hex color is `#` and six upper-case hex digits.
-/

namespace IdeilProofs.Core.Color

open Ideil.Core.Color

/-- An invariant of a loop in `Id` whose body always continues. -/
private theorem forIn_inv {β : Type} (xs : List Nat) (init : β) (f : Nat → β → Id (ForInStep β))
    (P : β → Prop) (h0 : P init) (hf : ∀ x b, P b → ∃ b', f x b = pure (.yield b') ∧ P b') :
    P (forIn xs init f).run := by
  induction xs generalizing init with
  | nil => exact h0
  | cons x xs ih =>
    obtain ⟨b', hb', hp⟩ := hf x init h0
    simp only [List.forIn_cons, hb']
    exact ih b' hp

/-- If `solveL` gives the answer `ok l rgb`, then `rgb` meets the target
(`meets dir bg target rgb`). Also, one of these is true:

* `rgb` is the color with the asked hue and chroma at the lightness `l`.
* `rgb` is the extreme of side `dir`, and `l` is the end of that side (1 for `.lighter`, 0 if not).
-/
private theorem solveL_ok (h c : Float) (bg : Rgb) (target : Float) (dir : Dir) (l : Float)
    (rgb : Rgb) (hs : solveL h c bg target dir = .ok l rgb) :
    meets dir bg target rgb = true ∧ (rgb = Rgb.ofOkLch ⟨l, c, h⟩ ∨
      (rgb = dir.extreme ∧ l = if dir == .lighter then 1 else 0)) := by
  unfold solveL at hs
  simp only [Std.Legacy.Range.forIn_eq_forIn_range'] at hs
  split at hs
  · simp at hs
  · rename_i hm
    simp only [Bool.not_eq_true', Bool.not_eq_false] at hm
    simp only [Id.run_bind, Id.run_pure, Solved.ok.injEq] at hs
    obtain ⟨rfl, rfl⟩ := hs
    let P : Float × Float × Rgb → Prop := fun s => meets dir bg target s.2.2 = true ∧
      (s.2.2 = Rgb.ofOkLch ⟨s.1, c, h⟩ ∨
        (s.2.2 = dir.extreme ∧ s.1 = if dir == .lighter then 1 else 0))
    have key := fun (xs : List Nat) (init : Float × Float × Rgb) (hi : P init) =>
      forIn_inv xs init (fun _ s =>
        if meets dir bg target (Rgb.ofOkLch { l := (s.fst + s.snd.fst) / 2, c := c, h := h }) = true
        then pure (ForInStep.yield ((s.fst + s.snd.fst) / 2, s.snd.fst,
          Rgb.ofOkLch { l := (s.fst + s.snd.fst) / 2, c := c, h := h }))
        else pure (ForInStep.yield (s.fst, (s.fst + s.snd.fst) / 2, s.snd.snd))) P hi (by
          intro x b hb
          split
          · rename_i hmid
            exact ⟨_, rfl, hmid, Or.inl rfl⟩
          · exact ⟨_, rfl, hb⟩)
    exact key _ _ ⟨hm, Or.inr ⟨rfl, rfl⟩⟩

/-- When `solveL` answers `ok l rgb`, the 8-bit color `rgb` passes the `meets` test of the code.
This test is that `rgb` is on side `dir` of the background, with a contrast of at least `target`.
-/
theorem solveL_ok_meets (h c : Float) (bg : Rgb) (target : Float) (dir : Dir) (l : Float)
    (rgb : Rgb) (hs : solveL h c bg target dir = .ok l rgb) : meets dir bg target rgb = true :=
  (solveL_ok h c bg target dir l rgb hs).1

/-- When `solveL` answers `ok l rgb`, `rgb` is the 8-bit color of hue `h` and chroma `c` at
lightness `l` (the search changes only the lightness). Or `rgb` is the extreme of the side, and
`l` is the end of the search on that side. The extreme is white with `l = 1` for `.lighter`, and
black with `l = 0` for `.darker`. -/
theorem solveL_ok_colour (h c : Float) (bg : Rgb) (target : Float) (dir : Dir) (l : Float)
    (rgb : Rgb) (hs : solveL h c bg target dir = .ok l rgb) :
    rgb = Rgb.ofOkLch ⟨l, c, h⟩ ∨
      (rgb = dir.extreme ∧ l = if dir == .lighter then 1 else 0) :=
  (solveL_ok h c bg target dir l rgb hs).2

/-- When `solveL` answers `unreachable best ratio`, `best` is the extreme of the side. This is
white for `.lighter` and black for `.darker`. -/
theorem solveL_unreachable (h c : Float) (bg : Rgb) (target : Float) (dir : Dir) (best : Rgb)
    (ratio : Float) (hs : solveL h c bg target dir = .unreachable best ratio) :
    best = dir.extreme := by
  unfold solveL at hs
  by_cases hm : meets dir bg target dir.extreme = true
  · simp [hm] at hs
  · simp only [hm, Bool.not_false, ↓reduceIte, Id.run_pure, Solved.unreachable.injEq] at hs
    exact hs.1.symm

/-- Every digit `Hex.digitUpper` gives is an upper-case hex digit. -/
private theorem digit_mem (n : Nat) :
    Ideil.Core.Hex.digitUpper n ∈ "0123456789ABCDEF".toList := by
  unfold Ideil.Core.Hex.digitUpper
  have : n % 16 < 16 := Nat.mod_lt _ (by decide)
  generalize n % 16 = k at this
  revert k
  decide

/-- For each color `c`, `Rgb.hex c` is `#` followed by six characters. Each of these six
characters is an upper-case hex digit (`0`–`9`, `A`–`F`). Theme files and the fields of the
designer read this form. -/
theorem hex_toList (c : Rgb) :
    ∃ d₁ d₂ d₃ d₄ d₅ d₆ : Char, c.hex.toList = ['#', d₁, d₂, d₃, d₄, d₅, d₆] ∧
      ∀ d ∈ [d₁, d₂, d₃, d₄, d₅, d₆], d ∈ "0123456789ABCDEF".toList := by
  refine ⟨Ideil.Core.Hex.digitUpper (c.r.toNat / 16), Ideil.Core.Hex.digitUpper c.r.toNat,
    Ideil.Core.Hex.digitUpper (c.g.toNat / 16), Ideil.Core.Hex.digitUpper c.g.toNat,
    Ideil.Core.Hex.digitUpper (c.b.toNat / 16), Ideil.Core.Hex.digitUpper c.b.toNat, ?_, ?_⟩
  · simp [Rgb.hex, Ideil.Core.Hex.rgbHexUpper, Ideil.Core.Hex.hexByteUpper]
  · simp only [List.mem_cons, List.not_mem_nil, or_false]
    rintro d (rfl | rfl | rfl | rfl | rfl | rfl) <;> exact digit_mem _

-- The statements are not vacuous: grey text on white solved for 4.5 darker answers `ok` with a
-- colour that meets it, and white on white (above 1) is unreachable (evaluated).
#guard match solveL 0 0 Rgb.white 4.5 .darker with
  | .ok _ rgb => meets .darker Rgb.white 4.5 rgb
  | .unreachable .. => false
#guard match solveL 0 0 Rgb.white 1.5 .lighter with
  | .unreachable best _ => best.hex == "#FFFFFF"
  | .ok .. => false

end IdeilProofs.Core.Color
