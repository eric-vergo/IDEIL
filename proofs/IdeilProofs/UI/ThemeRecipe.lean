/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeRecipe
import IdeilProofs.Core.Color

/-!
# The Fix command of the theme designer

These are properties of `Ideil.UI.ThemeRecipe`. The Fix command of the theme designer has two
forms:

* `fixOn` fixes one measured pair. This is the Fix of the card and of the Check page.
* `fixJointOn` fixes all measured pairs of one ink together. This is Fix all, and the Fix of a
  failure judged with more than one surface.

The two forms never move a pin. When they report that they moved an ink, these are true:

* The new 8-bit color meets the target on each requested surface. This is the rounded color that
  is written as hex.
* The new color has the hue and chroma of the old ink at the reported lightness. Or it is white or
  black at the end of the range.
* The only change to the recipe is the override of the ink channel of the slot in the shown mode
  (`setInk`). This channel is the foreground, or the background for a reversed cell. The rest of
  its style is as the spec has it.

A change of a seed is not proved here. One `#guard` at the end of the file evaluates one case.

## Main statements

* `IdeilProofs.UI.ThemeRecipe.setInk_rest`, `setInk_override_self`, `setInk_override_of_ne`:
  `setInk` changes the override of the ink channel of one slot in the shown mode, and nothing else.
* `IdeilProofs.UI.ThemeRecipe.fixOn_pinned`, `fixJointOn_pinned`: Fix answers `pinned` on a pin.
* `IdeilProofs.UI.ThemeRecipe.fixOn_fixed`, `fixJointOn_fixed`: what a Fix that moved an ink did.
* `IdeilProofs.UI.ThemeRecipe.fixOn_keeps_pins`, `fixJointOn_keeps_pins`: a Fix that moved an
  ink did not change the overrides of the pinned slots or the pins.
-/

namespace IdeilProofs.UI.ThemeRecipe

open Ideil.UI Ideil.UI.ThemeRules Ideil.Core.Color IdeilProofs.Core.Color

set_option maxRecDepth 100000 in
/-- `ThemeSlot.all` lists every slot at its constructor index. -/
private theorem all_ctorIdx (sl : ThemeSlot) : ThemeSlot.all[sl.ctorIdx]? = some sl := by
  cases sl <;> rfl

/-- The derived `==` on slots is equality. -/
private theorem slot_beq_iff (a b : ThemeSlot) : (a == b) = true ↔ a = b := by
  show (a.ctorIdx == b.ctorIdx) = true ↔ a = b
  constructor
  · intro h
    have h' : a.ctorIdx = b.ctorIdx := by simpa using h
    have := all_ctorIdx a
    rw [h', all_ctorIdx b] at this
    exact (Option.some.inj this).symm
  · rintro rfl; simp

/-- Different slots are not `==`. -/
private theorem slot_beq_false {a b : ThemeSlot} (h : a ≠ b) : (a == b) = false :=
  Bool.eq_false_iff.2 fun h' => h ((slot_beq_iff _ _).1 h')

/-- Inserting an element the predicate rejects does not change what `find?` finds. -/
private theorem find?_insertIdx_of_false {α : Type} (p : α → Bool) (b : α) (hb : p b = false) :
    ∀ (i : Nat) (l : List α), (l.insertIdx i b).find? p = l.find? p
  | 0, l => by simp [List.insertIdx, hb]
  | _ + 1, [] => by simp
  | i + 1, a :: l => by
    rw [List.insertIdx_succ_cons]
    simp only [List.find?_cons]
    rw [find?_insertIdx_of_false p b hb i l]

/-- `putSorted` is the list without the slot's entries, with the new entry inserted at a
position inside it. -/
private theorem putSorted_list {α : Type} (l : List (ThemeSlot × α)) (sl : ThemeSlot) (v : α) :
    ∃ i, i ≤ (l.filter (·.1 != sl)).length ∧
      ThemeRecipe.putSorted l.toArray sl v =
        ((l.filter (·.1 != sl)).insertIdx i (sl, v)).toArray := by
  unfold ThemeRecipe.putSorted
  simp only [List.filter_toArray', List.size_toArray, List.findIdx?_toArray,
    List.insertIdxIfInBounds_toArray]
  refine ⟨_, ?_, rfl⟩
  cases hf : List.findIdx? (fun x => decide (x.1.index > sl.index)) (l.filter (·.1 != sl)) with
  | none => simp
  | some j => exact Nat.le_of_lt (List.findIdx?_eq_some_iff_findIdx_eq.1 hf).1

/-- After `putSorted`, the slot's entry is the one put. -/
private theorem find?_putSorted_self {α : Type} (xs : Array (ThemeSlot × α)) (sl : ThemeSlot)
    (v : α) : (ThemeRecipe.putSorted xs sl v).find? (·.1 == sl) = some (sl, v) := by
  rcases xs with ⟨l⟩
  obtain ⟨i, hi, he⟩ := putSorted_list l sl v
  rw [he, List.find?_toArray]
  have hmem : (sl, v) ∈ (l.filter (·.1 != sl)).insertIdx i (sl, v) :=
    (List.mem_insertIdx hi).2 (Or.inl rfl)
  have hone : ∀ y ∈ (l.filter (·.1 != sl)).insertIdx i (sl, v), (y.1 == sl) = true →
      y = (sl, v) := by
    intro y hy hk
    rcases (List.mem_insertIdx hi).1 hy with rfl | hy
    · rfl
    · have := (List.mem_filter.1 hy).2
      simp [bne, hk] at this
  cases hf : List.find? (fun x : ThemeSlot × α => x.1 == sl)
      ((l.filter (·.1 != sl)).insertIdx i (sl, v)) with
  | none =>
    exact absurd ((slot_beq_iff sl sl).2 rfl) (List.find?_eq_none.1 hf _ hmem)
  | some y =>
    exact congrArg some (hone y (List.mem_of_find?_eq_some hf)
      (List.find?_some (p := fun x : ThemeSlot × α => x.1 == sl) hf))

/-- `putSorted` leaves what `find?` finds for every other slot as it was. -/
private theorem find?_putSorted_of_ne {α : Type} (xs : Array (ThemeSlot × α))
    (sl sl' : ThemeSlot) (v : α) (h : sl' ≠ sl) :
    (ThemeRecipe.putSorted xs sl v).find? (·.1 == sl') = xs.find? (·.1 == sl') := by
  rcases xs with ⟨l⟩
  obtain ⟨i, hi, he⟩ := putSorted_list l sl v
  rw [he, List.find?_toArray, List.find?_toArray]
  rw [find?_insertIdx_of_false (fun x : ThemeSlot × α => x.1 == sl') (sl, v)
    (slot_beq_false h.symm)]
  rw [List.find?_filter]
  congr 1
  funext x
  by_cases hx : (x.1 == sl') = true
  · have : x.1 = sl' := (slot_beq_iff _ _).1 hx
    rw [hx, this, bne, slot_beq_false h]; rfl
  · simp at hx; simp [hx]

/-- The style `setInk` gives slot `sl`: its style in `sp` with the ink channel (the foreground, or
with `inkBg` the background) set to `x`. -/
def inkStyle (sp : ThemeSpec) (sl : ThemeSlot) (inkBg : Bool) (x : Rgb) : Ideil.Term.Style :=
  if inkBg then { sp.get sl with bg := ofRgb x } else { sp.get sl with fg := ofRgb x }

/-- `setInk` is `setOverride` of the shown mode with `inkStyle`. -/
private theorem setInk_eq (r : ThemeRecipe) (sp : ThemeSpec) (sl : ThemeSlot) (inkBg : Bool)
    (x : Rgb) : r.setInk sp sl inkBg x = r.setOverride r.mode sl (inkStyle sp sl inkBg x) := by
  unfold ThemeRecipe.setInk inkStyle; cases inkBg <;> rfl

/-- An override after `setOverride`. In the mode that `setOverride` set, the override is looked up
in the new list. In the other mode, it is as it was. -/
private theorem override?_setOverride (r : ThemeRecipe) (m m' : ThemeMode) (sl sl' : ThemeSlot)
    (st : Ideil.Term.Style) :
    (r.setOverride m sl st).override? m' sl' =
      if m' = m then ((ThemeRecipe.putSorted (r.overrides m) sl st).find? (·.1 == sl')).map (·.2)
      else r.override? m' sl' := by
  cases m <;> cases m' <;> rfl

/-- `setInk` changes only the overrides. When the overrides of the two modes are put back, the
recipe is the same as at the start. The seeds, controls, names, pins and links do not change. -/
theorem setInk_rest (r : ThemeRecipe) (sp : ThemeSpec) (sl : ThemeSlot) (inkBg : Bool) (x : Rgb) :
    { r.setInk sp sl inkBg x with overDark := r.overDark, overLight := r.overLight } = r := by
  rcases r with ⟨nd, nl, rp, nat, md, sd, c, t, spr, od, ol, ps, ls, pd, fw⟩
  cases md <;> rfl

/-- After `setInk`, the override of slot `sl` in the shown mode is its style in `sp`, with the ink
channel set to `x` (`inkStyle`). -/
theorem setInk_override_self (r : ThemeRecipe) (sp : ThemeSpec) (sl : ThemeSlot) (inkBg : Bool)
    (x : Rgb) : (r.setInk sp sl inkBg x).override? r.mode sl = some (inkStyle sp sl inkBg x) := by
  simp [setInk_eq, override?_setOverride, find?_putSorted_self]

/-- `setInk` does not change the override of the other slots, or the overrides of the other mode.
-/
theorem setInk_override_of_ne (r : ThemeRecipe) (sp : ThemeSpec) (sl sl' : ThemeSlot)
    (inkBg : Bool) (x : Rgb) (m : ThemeMode) (h : sl' ≠ sl ∨ m ≠ r.mode) :
    (r.setInk sp sl inkBg x).override? m sl' = r.override? m sl' := by
  rw [setInk_eq, override?_setOverride]
  split
  · rename_i hm
    subst hm
    rcases h with h | h
    · rw [find?_putSorted_of_ne _ _ _ _ h]; rfl
    · exact absurd rfl h
  · rfl

/-- Fix never moves a pinned slot. On a pin, `fixOn` answers `pinned`, with no recipe. -/
theorem fixOn_pinned (r : ThemeRecipe) (sp : ThemeSpec) (fg : ThemeSlot) (inkBg : Bool)
    (f b : Rgb) (target : Float) (h : r.isPinned fg = true) :
    r.fixOn sp fg inkBg f b target = .pinned := by
  simp [ThemeRecipe.fixOn, h]

/-- Let `fixOn` report that it moved the ink `f` drawn on the surface `b` (`fixed r' l flipped`).
Then there is a new 8-bit color `x` and a side `dir` with these properties:

* `x` is on side `dir` of `b`, with at least the contrast of the target (the `meets` test, on the
  rounded color).
* `x` has the hue and chroma of `f` at lightness `l`, or it is the extreme of that side (white or
  black).
* `x` is the only change. It is the override of the ink channel of slot `fg` in the shown mode
  (`setInk`).
-/
theorem fixOn_fixed (r : ThemeRecipe) (sp : ThemeSpec) (fg : ThemeSlot) (inkBg : Bool)
    (f b : Rgb) (target : Float) (r' : ThemeRecipe) (l : Float) (flipped : Bool)
    (h : r.fixOn sp fg inkBg f b target = .fixed r' l flipped) :
    ∃ x dir, meets dir b target x = true ∧
      (x = Rgb.ofOkLch ⟨l, f.toOkLch.c, f.toOkLch.h⟩ ∨ x = dir.extreme) ∧
      r' = r.setInk sp fg inkBg x := by
  unfold ThemeRecipe.fixOn at h
  split at h
  · simp at h
  · split at h
    · simp at h
    · dsimp only at h
      split at h
      · rename_i l0 x hx
        simp only [ThemeRecipe.FixResult.fixed.injEq] at h
        obtain ⟨rfl, rfl, -⟩ := h
        exact ⟨x, _, solveL_ok_meets _ _ _ _ _ _ _ hx,
          (solveL_ok_colour _ _ _ _ _ _ _ hx).imp_right And.left, rfl⟩
      · split at h
        · rename_i l0 x hx
          simp only [ThemeRecipe.FixResult.fixed.injEq] at h
          obtain ⟨rfl, rfl, -⟩ := h
          exact ⟨x, _, solveL_ok_meets _ _ _ _ _ _ _ hx,
          (solveL_ok_colour _ _ _ _ _ _ _ hx).imp_right And.left, rfl⟩
        · simp at h

/-- `setInk` on an unpinned slot leaves the pins and every pinned slot's overrides as they were. -/
private theorem keeps_pins_of_setInk (r : ThemeRecipe) (sp : ThemeSpec) (fg : ThemeSlot)
    (inkBg : Bool) (x : Rgb) (hp : r.isPinned fg = false) :
    (r.setInk sp fg inkBg x).pins = r.pins ∧
      ∀ p m, r.isPinned p = true →
        (r.setInk sp fg inkBg x).override? m p = r.override? m p := by
  refine ⟨?_, fun p m hpin => setInk_override_of_ne _ _ _ _ _ _ _ (Or.inl ?_)⟩
  · have := congrArg ThemeRecipe.pins (setInk_rest r sp fg inkBg x)
    exact this
  · rintro rfl; simp [hp] at hpin

/-- A `fixOn` that moved an ink does not change the pins. It does not change the overrides of the
pinned slots in the two modes. -/
theorem fixOn_keeps_pins (r : ThemeRecipe) (sp : ThemeSpec) (fg : ThemeSlot) (inkBg : Bool)
    (f b : Rgb) (target : Float) (r' : ThemeRecipe) (l : Float) (flipped : Bool)
    (h : r.fixOn sp fg inkBg f b target = .fixed r' l flipped) :
    r'.pins = r.pins ∧
      ∀ p m, r.isPinned p = true → r'.override? m p = r.override? m p := by
  have hp : r.isPinned fg = false := by
    cases hq : r.isPinned fg
    · rfl
    · rw [fixOn_pinned _ _ _ _ _ _ _ hq] at h; simp at h
  obtain ⟨x, _, _, _, rfl⟩ := fixOn_fixed _ _ _ _ _ _ _ _ _ _ h
  exact keeps_pins_of_setInk _ _ _ _ _ hp

/-- Fix all never moves a pinned slot. On a pin, `fixJointOn` answers `pinned`, with no recipe. -/
theorem fixJointOn_pinned (r : ThemeRecipe) (sp : ThemeSpec) (fg : ThemeSlot) (inkBg : Bool)
    (f : Rgb) (surfaces : Array (Rgb × Float)) (h : r.isPinned fg = true) :
    r.fixJointOn sp fg inkBg f surfaces = .pinned := by
  simp [ThemeRecipe.fixJointOn, h]

/-- Take a left fold whose step keeps the accumulator or takes the element. Assume that `P` holds
for the start value (when there is one) and for each element of the list. Then `P` holds for the
result (when there is one). -/
private theorem foldl_pick {β : Type} (g : Option β → β → Option β)
    (hg : ∀ acc e, g acc e = acc ∨ g acc e = some e) (P : β → Prop) :
    ∀ (l : List β) (init : Option β), (∀ y, init = some y → P y) → (∀ e ∈ l, P e) →
      ∀ y, l.foldl g init = some y → P y
  | [], init, hi, _, y, hy => hi y hy
  | e :: l, init, hi, hl, y, hy => by
    refine foldl_pick g hg P l (g init e) ?_ (fun e' he' => hl e' (List.mem_cons_of_mem _ he')) y hy
    intro y' hy'
    rcases hg init e with h | h
    · rw [h] at hy'; exact hi y' hy'
    · rw [h] at hy'; cases hy'; exact hl e List.mem_cons_self

/-- Let `fixJointOn` report that it moved the ink `f` (`fixed r' l flipped`). Then there is a new
8-bit color `x` with these properties:

* On each requested surface, the contrast of `x` is at least the target of that surface (on the
  rounded color).
* `x` has the hue and chroma of `f` at lightness `l`, or it is white or black.
* `x` is the only change. It is the override of the ink channel of slot `fg` in the shown mode
  (`setInk`).
-/
theorem fixJointOn_fixed (r : ThemeRecipe) (sp : ThemeSpec) (fg : ThemeSlot) (inkBg : Bool)
    (f : Rgb) (surfaces : Array (Rgb × Float)) (r' : ThemeRecipe) (l : Float) (flipped : Bool)
    (h : r.fixJointOn sp fg inkBg f surfaces = .fixed r' l flipped) :
    ∃ (x : Rgb) (dir : Dir), (∀ bt ∈ surfaces, contrast x bt.1 ≥ bt.2) ∧
      (x = Rgb.ofOkLch ⟨l, f.toOkLch.c, f.toOkLch.h⟩ ∨ x = dir.extreme) ∧
      r' = r.setInk sp fg inkBg x := by
  unfold ThemeRecipe.fixJointOn at h
  split at h
  · simp at h
  · split at h
    · simp at h
    · dsimp only at h
      split at h
      · simp at h
      · split at h
        · rename_i l0 x hbest
          simp only [ThemeRecipe.FixResult.fixed.injEq] at h
          obtain ⟨rfl, rfl, -⟩ := h
          rw [← Array.foldl_toList] at hbest
          have hp := foldl_pick _ (by
            intro acc e
            rcases e with ⟨l1, x1⟩
            rcases acc with _ | ⟨l2, x2⟩
            · exact Or.inr rfl
            · dsimp only; split
              · exact Or.inr rfl
              · exact Or.inl rfl) (· ∈ _) _ none (by simp)
            (fun e he => Array.mem_toList_iff.1 he)
            _ hbest
          rw [Array.mem_filter] at hp
          obtain ⟨hc, hm⟩ := hp
          rw [Array.mem_flatMap] at hc
          obtain ⟨⟨b, t⟩, -, hc⟩ := hc
          rw [Array.mem_filterMap] at hc
          obtain ⟨d, -, hd⟩ := hc
          split at hd
          · rename_i l1 x1 hs
            simp only [Option.some.injEq, Prod.mk.injEq] at hd
            obtain ⟨rfl, rfl⟩ := hd
            refine ⟨x1, d, ?_, (solveL_ok_colour _ _ _ _ _ _ _ hs).imp_right And.left, rfl⟩
            intro bt hbt
            have := Array.all_eq_true_iff_forall_mem.1 hm bt hbt
            simpa using this
          · simp at hd
        · simp at h

/-- A `fixJointOn` that moved an ink does not change the pins. It does not change the overrides of
the pinned slots in the two modes. -/
theorem fixJointOn_keeps_pins (r : ThemeRecipe) (sp : ThemeSpec) (fg : ThemeSlot) (inkBg : Bool)
    (f : Rgb) (surfaces : Array (Rgb × Float)) (r' : ThemeRecipe) (l : Float) (flipped : Bool)
    (h : r.fixJointOn sp fg inkBg f surfaces = .fixed r' l flipped) :
    r'.pins = r.pins ∧
      ∀ p m, r.isPinned p = true → r'.override? m p = r.override? m p := by
  have hp : r.isPinned fg = false := by
    cases hq : r.isPinned fg
    · rfl
    · rw [fixJointOn_pinned _ _ _ _ _ _ hq] at h; simp at h
  obtain ⟨x, _, _, _, rfl⟩ := fixJointOn_fixed _ _ _ _ _ _ _ _ _ h
  exact keeps_pins_of_setInk _ _ _ _ _ hp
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
