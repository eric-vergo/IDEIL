/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeRecipe
import IdeilProofs.Core.Color

/-!
# The theme designer's Fix and the recipe's seeds

Properties of `Ideil.UI.ThemeRecipe`. The theme designer's Fix is `fixOn` (one measured pair: the
card's and the Check page's Fix) and `fixJointOn` (every measured pair of one ink at once: Fix all,
and Fix of a failure judged with several surfaces). Both never move a pin; when they report that
they moved an ink, the new 8-bit colour (the rounded colour that is written as hex) meets the
target on every surface asked for, it is the old ink's hue and chroma at the reported lightness
(or white or black at the end of the range), and the only change to the recipe is the shown mode's
override of the slot's ink channel (`setInk`): its foreground, or its background for a reversed
cell, the rest of its style as the spec has it. Setting a seed changes that seed and no other.

## Main statements

* `IdeilProofs.UI.ThemeRecipe.setInk_rest`, `setInk_override_self`, `setInk_override_of_ne`:
  `setInk` changes the shown mode's override of one slot's ink channel and nothing else.
* `IdeilProofs.UI.ThemeRecipe.fixOn_pinned`, `fixJointOn_pinned`: Fix answers `pinned` on a pin.
* `IdeilProofs.UI.ThemeRecipe.fixOn_fixed`, `fixJointOn_fixed`: what a Fix that moved an ink did.
* `IdeilProofs.UI.ThemeRecipe.fixOn_keeps_pins`, `fixJointOn_keeps_pins`: a Fix that moved an
  ink left every pinned slot's overrides, and the pins, as they were.
* `IdeilProofs.UI.ThemeRecipe.get_set`, `get_set_of_ne`: a seed set reads back, the others are
  unchanged.
-/

namespace IdeilProofs.UI.ThemeRecipe

open Ideil.UI Ideil.UI.ThemeRules Ideil.Core.Color IdeilProofs.Core.Color

/-- The style `setInk` gives slot `sl`: its style in `sp` with the ink channel (the foreground, or
with `inkBg` the background) set to `x`. -/
def inkStyle (sp : ThemeSpec) (sl : ThemeSlot) (inkBg : Bool) (x : Rgb) : Ideil.Term.Style :=
  if inkBg then { sp.get sl with bg := ofRgb x } else { sp.get sl with fg := ofRgb x }

/-- `setInk` changes only the overrides: with both modes' overrides put back, the recipe is the
one it started from (seeds, controls, names, pins and links unchanged). -/
theorem setInk_rest (r : ThemeRecipe) (sp : ThemeSpec) (sl : ThemeSlot) (inkBg : Bool) (x : Rgb) :
    { r.setInk sp sl inkBg x with overDark := r.overDark, overLight := r.overLight } = r := by
  sorry

/-- After `setInk`, slot `sl`'s override in the shown mode is its style in `sp` with the ink
channel set to `x` (`inkStyle`). -/
theorem setInk_override_self (r : ThemeRecipe) (sp : ThemeSpec) (sl : ThemeSlot) (inkBg : Bool)
    (x : Rgb) : (r.setInk sp sl inkBg x).override? r.mode sl = some (inkStyle sp sl inkBg x) := by
  sorry

/-- `setInk` leaves the override of every other slot, and every override of the other mode, as it
was. -/
theorem setInk_override_of_ne (r : ThemeRecipe) (sp : ThemeSpec) (sl sl' : ThemeSlot)
    (inkBg : Bool) (x : Rgb) (m : ThemeMode) (h : sl' ≠ sl ∨ m ≠ r.mode) :
    (r.setInk sp sl inkBg x).override? m sl' = r.override? m sl' := by
  sorry

/-- Fix never moves a pinned slot: on a pin `fixOn` answers `pinned`, with no recipe. -/
theorem fixOn_pinned (r : ThemeRecipe) (sp : ThemeSpec) (fg : ThemeSlot) (inkBg : Bool)
    (f b : Rgb) (target : Float) (h : r.isPinned fg = true) :
    r.fixOn sp fg inkBg f b target = .pinned := by
  sorry

/-- When `fixOn` reports that it moved the ink `f` drawn on the surface `b` (`fixed r' l
flipped`), the new 8-bit colour `x`: is on one side of `b` with at least the target's contrast
(the `meets` test, on the rounded colour); has the hue and chroma of `f` at lightness `l`, or is
that side's extreme (white or black); and is the only change, as the shown mode's override of slot
`fg`'s ink channel (`setInk`). -/
theorem fixOn_fixed (r : ThemeRecipe) (sp : ThemeSpec) (fg : ThemeSlot) (inkBg : Bool)
    (f b : Rgb) (target : Float) (r' : ThemeRecipe) (l : Float) (flipped : Bool)
    (h : r.fixOn sp fg inkBg f b target = .fixed r' l flipped) :
    ∃ x dir, meets dir b target x = true ∧
      (x = Rgb.ofOkLch ⟨l, f.toOkLch.c, f.toOkLch.h⟩ ∨ x = dir.extreme) ∧
      r' = r.setInk sp fg inkBg x := by
  sorry

/-- A `fixOn` that moved an ink leaves the pins, and every override of every pinned slot in both
modes, as they were. -/
theorem fixOn_keeps_pins (r : ThemeRecipe) (sp : ThemeSpec) (fg : ThemeSlot) (inkBg : Bool)
    (f b : Rgb) (target : Float) (r' : ThemeRecipe) (l : Float) (flipped : Bool)
    (h : r.fixOn sp fg inkBg f b target = .fixed r' l flipped) :
    r'.pins = r.pins ∧
      ∀ p m, r.isPinned p = true → r'.override? m p = r.override? m p := by
  sorry

/-- Fix all never moves a pinned slot: on a pin `fixJointOn` answers `pinned`, with no recipe. -/
theorem fixJointOn_pinned (r : ThemeRecipe) (sp : ThemeSpec) (fg : ThemeSlot) (inkBg : Bool)
    (f : Rgb) (surfaces : Array (Rgb × Float)) (h : r.isPinned fg = true) :
    r.fixJointOn sp fg inkBg f surfaces = .pinned := by
  sorry

/-- When `fixJointOn` reports that it moved the ink `f` (`fixed r' l flipped`), the new 8-bit
colour `x` contrasts with every surface asked for at least that surface's target (on the rounded
colour); has the hue and chroma of `f` at lightness `l`, or is white or black; and is the only
change, as the shown mode's override of slot `fg`'s ink channel (`setInk`). -/
theorem fixJointOn_fixed (r : ThemeRecipe) (sp : ThemeSpec) (fg : ThemeSlot) (inkBg : Bool)
    (f : Rgb) (surfaces : Array (Rgb × Float)) (r' : ThemeRecipe) (l : Float) (flipped : Bool)
    (h : r.fixJointOn sp fg inkBg f surfaces = .fixed r' l flipped) :
    ∃ (x : Rgb) (dir : Dir), (∀ bt ∈ surfaces, contrast x bt.1 ≥ bt.2) ∧
      (x = Rgb.ofOkLch ⟨l, f.toOkLch.c, f.toOkLch.h⟩ ∨ x = dir.extreme) ∧
      r' = r.setInk sp fg inkBg x := by
  sorry

/-- A `fixJointOn` that moved an ink leaves the pins, and every override of every pinned slot in
both modes, as they were. -/
theorem fixJointOn_keeps_pins (r : ThemeRecipe) (sp : ThemeSpec) (fg : ThemeSlot) (inkBg : Bool)
    (f : Rgb) (surfaces : Array (Rgb × Float)) (r' : ThemeRecipe) (l : Float) (flipped : Bool)
    (h : r.fixJointOn sp fg inkBg f surfaces = .fixed r' l flipped) :
    r'.pins = r.pins ∧
      ∀ p m, r.isPinned p = true → r'.override? m p = r.override? m p := by
  sorry

/-- A seed set (for the background, in mode `m`) reads back as the colour set. -/
theorem get_set (ss : Seeds) (s : Seed) (m : ThemeMode) (c : Rgb) :
    (ss.set s m c).get s m = c := by
  cases s <;> cases m <;> rfl

/-- Setting a seed leaves every other seed as it was (the background of either mode counts as one
seed here: the background's two modes are covered by `get_set` and the definitions). -/
theorem get_set_of_ne (ss : Seeds) (s s' : Seed) (m m' : ThemeMode) (c : Rgb) (h : s' ≠ s) :
    (ss.set s m c).get s' m' = ss.get s' m' := by
  cases s <;> cases s' <;> cases m <;> first | exact absurd rfl h | rfl

-- The hypotheses can be met (evaluated). A grey ink on a dark surface asked for 7 is moved, on
-- its own side and on the foreground channel or the background channel; on a pin it is not.
#guard match ThemeRecipe.ideil.fixOn ThemeSpec.ideilDark .tokKeyword false ⟨120, 120, 120⟩
    ⟨30, 30, 30⟩ 7 with
  | .fixed _ _ flipped => !flipped
  | _ => false
#guard match ThemeRecipe.ideil.fixOn ThemeSpec.ideilDark .selection true ⟨120, 120, 120⟩
    ⟨30, 30, 30⟩ 7 with
  | .fixed .. => true
  | _ => false
#guard (ThemeRecipe.ideil.pin .tokKeyword).fixOn ThemeSpec.ideilDark .tokKeyword false
    ⟨120, 120, 120⟩ ⟨30, 30, 30⟩ 7 == .pinned
-- Fix all moves an ink to meet two surfaces together, and leaves a pin alone.
#guard match ThemeRecipe.ideil.fixJointOn ThemeSpec.ideilDark .tokKeyword false ⟨120, 120, 120⟩
    #[(⟨30, 30, 30⟩, 7), (⟨45, 45, 45⟩, 4.5)] with
  | .fixed .. => true
  | _ => false
#guard (ThemeRecipe.ideil.pin .tokKeyword).fixJointOn ThemeSpec.ideilDark .tokKeyword false
    ⟨120, 120, 120⟩ #[(⟨30, 30, 30⟩, 7)] == .pinned
#guard (Seeds.ideil.set .accent .dark Rgb.white).get .accent .light == Rgb.white

end IdeilProofs.UI.ThemeRecipe
