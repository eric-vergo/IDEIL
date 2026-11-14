/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeRecipe
import IdeilProofs.Core.Color

/-!
# The theme recipe's Fix and seeds

Properties of `Ideil.UI.ThemeRecipe`: the one-click Fix of a pair that misses its contrast target
moves the foreground in lightness only (the new colour is the old colour's hue and chroma at the
new lightness, or white or black at the end of the range), the new colour meets the target on the
pair's surface, and the only change to the recipe is that slot's foreground override in the shown
mode; a pinned slot is never moved. Setting a seed changes that seed and no other.

## Main statements

* `IdeilProofs.UI.ThemeRecipe.fixPairIn_fixed`: what a Fix that moved a foreground did.
* `IdeilProofs.UI.ThemeRecipe.fixPair_pinned`: Fix leaves a pinned slot's recipe unchanged.
* `IdeilProofs.UI.ThemeRecipe.get_set`, `get_set_of_ne`: a seed set reads back, the others are
  unchanged.
-/

namespace IdeilProofs.UI.ThemeRecipe

open Ideil.UI Ideil.UI.ThemeRules Ideil.Core.Color IdeilProofs.Core.Color

/-- When the one-click Fix moves a pair's foreground (`fixed r' l flipped`), the slot had an
explicit foreground `f` drawn on an explicit surface `b`, and the new colour `x`: is on one side of
the surface with at least the target's contrast (the `meets` test, on the rounded colour); has the
hue and chroma of `f` at lightness `l`, or is that side's extreme (white or black); and is the only
change, as the slot's foreground override in the recipe's mode, the rest of the slot's style as
the spec has it. -/
theorem fixPairIn_fixed (r : ThemeRecipe) (sp : Ideil.UI.ThemeSpec) (fg bg : ThemeSlot)
    (target : Float) (onFg : Bool) (r' : ThemeRecipe) (l : Float) (flipped : Bool)
    (h : r.fixPairIn sp fg bg target onFg = .fixed r' l flipped) :
    ∃ f b x dir, drawnFg? sp fg = some f ∧ ThemeRecipe.surfaceIn sp bg onFg = some b ∧
      meets dir b target x = true ∧
      (x = Rgb.ofOkLch ⟨l, f.toOkLch.c, f.toOkLch.h⟩ ∨ x = dir.extreme) ∧
      r' = r.setOverride r.mode fg { sp.get fg with fg := ofRgb x } := by
  unfold ThemeRecipe.fixPairIn at h
  split at h
  · simp at h
  · split at h
    · rename_i f b hf hb
      split at h
      · simp at h
      · dsimp only at h
        obtain ⟨own, hown⟩ : ∃ own : Dir, own = if relLum f ≥ relLum b then .lighter else .darker :=
          ⟨_, rfl⟩
        rw [← hown] at h
        have done (x : Rgb) (l0 : Float) (d : Dir) (fl : Bool)
            (hx : solveL f.toOkLch.h f.toOkLch.c b target d = .ok l0 x)
            (he : ThemeRecipe.FixResult.fixed (r.setOverride r.mode fg
              { sp.get fg with fg := ofRgb x }) l0 fl = .fixed r' l flipped) :
            ∃ f' b' x dir, drawnFg? sp fg = some f' ∧ ThemeRecipe.surfaceIn sp bg onFg = some b' ∧
              meets dir b' target x = true ∧
              (x = Rgb.ofOkLch ⟨l, f'.toOkLch.c, f'.toOkLch.h⟩ ∨ x = dir.extreme) ∧
              r' = r.setOverride r.mode fg { sp.get fg with fg := ofRgb x } := by
          simp only [ThemeRecipe.FixResult.fixed.injEq] at he
          obtain ⟨rfl, rfl, -⟩ := he
          exact ⟨f, b, x, d, hf, hb, solveL_ok_meets _ _ _ _ _ _ _ hx,
            solveL_ok_colour _ _ _ _ _ _ _ hx, rfl⟩
        split at h
        · rename_i l0 x hx
          exact done x l0 own false hx h
        · split at h
          · rename_i l0 x hx
            exact done x l0 _ true hx h
          · simp at h
    · simp at h

/-- Fix never moves a pinned slot: the recipe comes back unchanged. -/
theorem fixPair_pinned (r : ThemeRecipe) (fg bg : ThemeSlot) (target : Float)
    (h : r.isPinned fg = true) : r.fixPair fg bg target = r := by
  simp [ThemeRecipe.fixPair, ThemeRecipe.fixPairIn, h]

/-- A seed set (for the background, in mode `m`) reads back as the colour set. -/
theorem get_set (ss : Seeds) (s : Seed) (m : ThemeMode) (c : Rgb) :
    (ss.set s m c).get s m = c := by
  cases s <;> cases m <;> rfl

/-- Setting a seed leaves every other seed as it was (the background of either mode counts as one
seed here: the background's two modes are covered by `get_set` and the definitions). -/
theorem get_set_of_ne (ss : Seeds) (s s' : Seed) (m m' : ThemeMode) (c : Rgb) (h : s' ≠ s) :
    (ss.set s m c).get s' m' = ss.get s' m' := by
  cases s <;> cases s' <;> cases m <;> first | exact absurd rfl h | rfl

-- The statements are not vacuous: pinning the editor's slot makes Fix leave the recipe alone,
-- and a seed set reads back (evaluated).
#guard
  let r := ThemeRecipe.ideil.pin .editor
  r.fixPair .editor .editor 21 == r
#guard (Seeds.ideil.set .accent .dark Rgb.white).get .accent .light == Rgb.white
-- Fix does move a foreground: the editor's text asked for 15 on its own background (evaluated).
#guard match ThemeRecipe.ideil.fixPairIn ThemeRecipe.ideil.derive .editor .editor 15 with
  | .fixed .. => true
  | _ => false

end IdeilProofs.UI.ThemeRecipe
