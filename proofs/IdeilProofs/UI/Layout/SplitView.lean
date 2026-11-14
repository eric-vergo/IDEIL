/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Layout.SplitView
import Ideil.UI.Layout.Points
import Ideil.UI.Layout.Cells

/-!
# The split view

Properties of `Ideil.UI.SplitView`, VS Code's layout of a row or a column of panes, which lays out
the GUI's window and editor groups in points and the terminal's in cells: after a layout every view
is within its limits; the views fill the container exactly whenever the container is between the
sum of the minimums and the sum of the maximums; and a proportional split view (the editor groups)
laid out to one size and then another is laid out as if it had gone to the second size at once.

The app lays out every split view with `laidOut`, from a start whose sizes may be outside the
views' limits: the rows and columns (`Points.rowOf`, `Points.columnOf`, the terminal's
`Cells.cellRow` and `cellColumn`) save no proportions, so the layout clamps every view; the editor
groups (`Points.groupsOf`, the terminal's `Cells.cellGroups`) are built by `proportionalOf`, which
saves a proportion for every group and not all 0 (`proportionalOf_proportioned`), so the layout
clamps every group too. The hypotheses (`Starts`) are those starts, and no view's minimum above
its maximum (`Sane`); a start within the limits (`InLimits`) is covered as well.

Showing or hiding a view and resizing one from code (`setViewVisible`, `resizeView`) keep every
view within its limits; those two are Code-OSS's API, ported with the rest, which only the tests
call (the app does not show, hide or resize a view this way). Sash drags, and the rule that a
window resize changes only the High view while it stays within its limits, are checked by the
property tests (`LeanTests/SplitView.lean`) and not proved here.

## Main statements

* `IdeilProofs.UI.Layout.SplitView.clampSize_mem`: a clamped size is within the limits.
* `IdeilProofs.UI.Layout.SplitView.layout_inLimits`, `laidOut_inLimits`: after a layout every
  view is within its limits.
* `IdeilProofs.UI.Layout.SplitView.layout_contentSize`, `laidOut_contentSize`: the views fill the
  container whenever the limits allow it.
* `IdeilProofs.UI.Layout.SplitView.proportionalOf_proportioned`: the editor groups' start saves a
  proportion for every group.
* `IdeilProofs.UI.Layout.SplitView.groups_inLimits`: the GUI's editor groups are within their
  limits after every layout.
* `IdeilProofs.UI.Layout.SplitView.setViewVisible_inLimits`,
  `IdeilProofs.UI.Layout.SplitView.resizeView_inLimits`: showing, hiding and resizing a view keep
  every view within its limits.
* `IdeilProofs.UI.Layout.SplitView.layout_layout_proportional`: a proportional layout depends only
  on the saved proportions and the size.
-/

namespace IdeilProofs.UI.Layout.SplitView

open Ideil.UI Ideil.UI.SplitView

/-- A view is within its limits: at least its effective minimum and at most its effective maximum
(a hidden view's are 0, so its size is 0). -/
def InLimits (it : Item) : Prop := it.minimum ≤ it.size ∧ ∀ m, it.maximum = some m → it.size ≤ m

/-- A view's limits are consistent: its minimum is not above its maximum. -/
def Sane (it : Item) : Prop := ∀ m, it.view.maximumSize = some m → it.view.minimumSize ≤ m

/-- Every view of a split view has a saved proportion, and not all of them are 0: a proportional
split view as `proportionalOf` builds it (the editor groups). -/
def Proportioned (sv : SplitView) : Prop :=
  ∃ ps, sv.proportions = some ps ∧ (∀ i < sv.items.length, (ps.getD i none).isSome) ∧
    ∃ i w, i < sv.items.length ∧ ps.getD i none = some w ∧ 0 < w

/-- How a split view may start for the layout theorems: every view's limits are consistent
(`Sane`), and either every view is within its limits, or no proportions are saved (a row or a
column: the layout clamps every view), or every view has a saved proportion and not all are 0
(`Proportioned`: the editor groups). The app's split views start in the second or the third way,
with sizes that may be outside their limits. -/
def Starts (sv : SplitView) : Prop :=
  (∀ it ∈ sv.items, Sane it) ∧
    ((∀ it ∈ sv.items, InLimits it) ∨ sv.proportions = none ∨ Proportioned sv)

/-- A size clamped to `lo` and `hi` (`clampSize`) is within them when they are consistent, and at
least `lo` when there is no maximum. -/
theorem clampSize_mem (v : Int) (lo : Nat) (hi : Option Nat) (h : ∀ m, hi = some m → lo ≤ m) :
    lo ≤ clampSize v lo hi ∧ ∀ m, hi = some m → clampSize v lo hi ≤ m := by
  cases hi with
  | none =>
    simp only [clampSize, reduceCtorEq, Int.toNat_le, false_implies, implies_true, and_true]
    omega
  | some m =>
    have := h m rfl
    simp only [clampSize, Option.some.injEq, forall_eq']
    omega

/-- A view's shape: everything but its size. -/
private def shape (it : Item) : View × Bool × Option Nat := (it.view, it.visible, it.cachedSize)

/-- Within limits and consistent. -/
private def OK (it : Item) : Prop := Sane it ∧ InLimits it

/-- Two views of the same shape have the same limits and are equally consistent. -/
private theorem minimum_of_shape {a b : Item} (h : shape a = shape b) :
    a.minimum = b.minimum ∧ a.maximum = b.maximum ∧ (Sane a ↔ Sane b) := by
  simp only [shape, Prod.mk.injEq] at h
  obtain ⟨h1, h2, -⟩ := h
  simp [Item.minimum, Item.maximum, Sane, h1, h2]

/-- The default view (past the end of the list) is fine. -/
private theorem ok_default : OK (default : Item) := by
  have hv : (default : Item).view.maximumSize = none := rfl
  have hs : (default : Item).size = 0 := rfl
  refine ⟨?_, ?_, ?_⟩
  · intro m hm; rw [hv] at hm; cases hm
  · rw [hs]; unfold Item.minimum; split <;> simp_all <;> rfl
  · intro m hm; rw [hs]; exact Nat.zero_le _

/-- A consistent view with its size clamped to its limits is fine. -/
private theorem ok_clamp (it : Item) (hs : Sane it) (v : Int) :
    OK { it with size := clampSize v it.minimum it.maximum } := by
  refine ⟨hs, ?_⟩
  have hc : ∀ m, it.maximum = some m → it.minimum ≤ m := by
    intro m hm
    unfold Item.maximum at hm; unfold Item.minimum
    split at hm
    · simp_all; exact hs m hm
    · simp_all
  exact clampSize_mem v _ _ hc

/-- Setting a size keeps every view's shape. -/
private theorem setSize_shape (xs : List Item) (i s : Nat) :
    (setSize xs i s).map shape = xs.map shape := by
  unfold setSize
  rw [List.map_set]
  by_cases h : i < xs.length
  · have : shape { itemAt xs i with size := s } = (xs.map shape)[i]'(by simpa using h) := by
      simp [itemAt, shape, List.getD_eq_getElem?_getD, h]
    rw [this, List.set_getElem_self]
  · rw [List.set_eq_of_length_le (by simpa using h)]

/-- Lists of the same shapes have views of the same shape at every index. -/
private theorem itemAt_shape {xs ys : List Item} (h : xs.map shape = ys.map shape) (i : Nat) :
    shape (itemAt xs i) = shape (itemAt ys i) := by
  simp only [itemAt, List.getD_eq_getElem?_getD]
  have := congrArg (·[i]?) h
  simp only [List.getElem?_map] at this
  cases hx : xs[i]? <;> cases hy : ys[i]? <;> simp_all

/-- Setting a size keeps the number of views. -/
private theorem setSize_length (xs : List Item) (i s : Nat) :
    (setSize xs i s).length = xs.length := by
  simp [setSize]

/-- The view whose size was set has that size. -/
private theorem itemAt_setSize_self (xs : List Item) (i s : Nat) (h : i < xs.length) :
    itemAt (setSize xs i s) i = { itemAt xs i with size := s } := by
  simp [setSize, itemAt, List.getD_eq_getElem?_getD, h]

/-- Setting a size leaves the other views alone. -/
private theorem itemAt_setSize_ne (xs : List Item) (i j s : Nat) (h : j ≠ i) :
    itemAt (setSize xs i s) j = itemAt xs j := by
  simp [setSize, itemAt, List.getD_eq_getElem?_getD, Ne.symm h]

/-- A view of the same shape as a consistent view is consistent. -/
private theorem sane_of_shape {a b : Item} (h : shape a = shape b) (hb : Sane b) : Sane a :=
  (minimum_of_shape h).2.2.mpr hb

/-- Every view of a list is fine exactly when every index's view is (past the end: the default). -/
private theorem all_ok_iff (xs : List Item) : (∀ it ∈ xs, OK it) ↔ ∀ j, OK (itemAt xs j) := by
  constructor
  · intro h j
    simp only [itemAt, List.getD_eq_getElem?_getD]
    cases hj : xs[j]? with
    | none => exact ok_default
    | some it => exact h it (List.mem_of_getElem? hj)
  · intro h it hit
    obtain ⟨j, hj, rfl⟩ := List.getElem_of_mem hit
    have := h j
    simpa [itemAt, List.getD_eq_getElem?_getD, hj] using this

/-- A clamp step keeps every view fine. -/
private theorem ok_setSize (acc : List Item) (h : ∀ it ∈ acc, OK it) (i : Nat) (v : Int) :
    ∀ it ∈ setSize acc i (clampSize v (itemAt acc i).minimum (itemAt acc i).maximum), OK it := by
  intro it hit
  rcases List.mem_or_eq_of_mem_set hit with hm | rfl
  · exact h it hm
  · exact ok_clamp _ ((all_ok_iff acc).mp h i).1 v

/-- A fold whose every step leaves the views or clamps one to its limits keeps every view fine. -/
private theorem fold_ok {σ : Type} (f : List Item × σ → Nat → List Item × σ)
    (hf : ∀ acc x i, (f (acc, x) i).1 = acc ∨
      ∃ v, (f (acc, x) i).1 =
        setSize acc i (clampSize v (itemAt acc i).minimum (itemAt acc i).maximum))
    (o : List Nat) : ∀ (acc : List Item) (x : σ), (∀ it ∈ acc, OK it) →
      ∀ it ∈ (o.foldl f (acc, x)).1, OK it := by
  induction o with
  | nil => intro acc x h; exact h
  | cons i o ih =>
    intro acc x h
    simp only [List.foldl_cons]
    have hstep : ∀ it ∈ (f (acc, x) i).1, OK it := by
      rcases hf acc x i with he | ⟨v, he⟩
      · rw [he]; exact h
      · rw [he]; exact ok_setSize acc h i v
    exact ih _ _ hstep

/-- What a fold of clamp steps keeps: the views' shapes; the visited views fine; the others as they
were. -/
private def CoverInv (items0 acc : List Item) (V : List Nat) : Prop :=
  acc.map shape = items0.map shape ∧ (∀ j ∈ V, OK (itemAt acc j)) ∧
    (∀ j, j ∉ V → itemAt acc j = itemAt items0 j)

/-- A fold whose every step clamps the view it visits (to the limits of the views it started from)
leaves every visited view fine and the others as they were. -/
private theorem fold_cover {σ : Type} (items0 : List Item) (hS : ∀ i, Sane (itemAt items0 i))
    (f : List Item × σ → Nat → List Item × σ)
    (hf : ∀ acc x i, ∃ v, (f (acc, x) i).1 =
      setSize acc i (clampSize v (itemAt items0 i).minimum (itemAt items0 i).maximum))
    (o : List Nat) : ∀ (acc : List Item) (x : σ) (V : List Nat), CoverInv items0 acc V →
      CoverInv items0 (o.foldl f (acc, x)).1 (V ++ o) := by
  induction o with
  | nil => intro acc x V h; simpa using h
  | cons i o ih =>
    intro acc x V h
    simp only [List.foldl_cons]
    rw [show V ++ i :: o = (V ++ [i]) ++ o by simp]
    apply ih
    obtain ⟨hsh, hok, hsame⟩ := h
    obtain ⟨v, hv⟩ := hf acc x i
    rw [hv]
    have hshi := itemAt_shape hsh i
    obtain ⟨hmin, hmax, -⟩ := minimum_of_shape hshi
    refine ⟨by rw [setSize_shape]; exact hsh, ?_, ?_⟩
    · intro j hj
      by_cases hji : j = i
      · subst hji
        by_cases hl : j < acc.length
        · rw [itemAt_setSize_self _ _ _ hl, ← hmin, ← hmax]
          exact ok_clamp _ (sane_of_shape hshi (hS j)) v
        · simp only [itemAt, setSize, List.getD_eq_getElem?_getD]
          rw [List.getElem?_eq_none (by simp; omega)]
          exact ok_default
      · rw [itemAt_setSize_ne _ _ _ _ hji]
        rcases List.mem_append.mp hj with h | h
        · exact hok j h
        · exact absurd (List.mem_singleton.mp h) hji
    · intro j hj
      have hj' : j ∉ V ∧ j ≠ i := by simpa [not_or] using hj
      rw [itemAt_setSize_ne _ _ _ _ hj'.2]
      exact hsame j hj'.1

/-- Two folds of clamp steps in a row (`resizeCore`'s views before and after the sash): every
view visited by either is fine, and every view that was fine still is. -/
private theorem ok_of_two_folds {σ τ : Type} (items0 : List Item) (hS : ∀ i, Sane (itemAt items0 i))
    (f : List Item × σ → Nat → List Item × σ) (g : List Item × τ → Nat → List Item × τ)
    (hf : ∀ acc x i, ∃ v, (f (acc, x) i).1 =
      setSize acc i (clampSize v (itemAt items0 i).minimum (itemAt items0 i).maximum))
    (hg : ∀ acc x i, ∃ v, (g (acc, x) i).1 =
      setSize acc i (clampSize v (itemAt items0 i).minimum (itemAt items0 i).maximum))
    (up dn : List Nat) (x : σ) (y : τ) (j : Nat) (hj : OK (itemAt items0 j) ∨ j ∈ up) :
    OK (itemAt (dn.foldl g ((up.foldl f (items0, x)).1, y)).1 j) := by
  have h0 : CoverInv items0 items0 [] := ⟨rfl, by simp, fun _ _ => rfl⟩
  have h1 := fold_cover items0 hS f hf up items0 x [] h0
  have h2 := fold_cover items0 hS g hg dn _ y _ h1
  obtain ⟨-, hok, hsame⟩ := h2
  by_cases hm : j ∈ [] ++ up ++ dn
  · exact hok j hm
  · rw [hsame j hm]
    rcases hj with h | h
    · exact h
    · simp [h] at hm

/-- `resizeCore` leaves fine every view that was fine and every view it visits before the sash. -/
private theorem resizeCore_ok (items : List Item) (hS : ∀ i, Sane (itemAt items i)) (index : Nat)
    (delta : Int) (sizes lows highs : List Nat) (oMin oMax : Option Int) (j : Nat)
    (hj : OK (itemAt items j) ∨
      (index < items.length ∧ j ∈ priorityOrder (List.range (index + 1)).reverse lows highs)) :
    OK (itemAt (resizeCore items index delta sizes lows highs oMin oMax).1 j) := by
  unfold resizeCore
  dsimp only
  split
  · rename_i hn
    rcases hj with h | h
    · exact h
    · omega
  · apply ok_of_two_folds items hS
    · intro acc x i; exact ⟨_, rfl⟩
    · intro acc x i; exact ⟨_, rfl⟩
    · rcases hj with h | h
      · exact Or.inl h
      · exact Or.inr h.2

/-- Handing out empty space keeps every view fine. -/
private theorem distribute_ok (sv : SplitView) (lpi : Option Nat) (h : ∀ it ∈ sv.items, OK it) :
    ∀ it ∈ (sv.distributeEmptySpace lpi).items, OK it := by
  unfold distributeEmptySpace
  dsimp only
  apply fold_ok _ _ _ _ _ h
  intro acc x i
  dsimp only
  split
  · exact Or.inl rfl
  · exact Or.inr ⟨_, rfl⟩

/-- `pushToStart` reorders a list. -/
private theorem pushToStart_perm (l : List Nat) (v : Nat) : List.Perm (pushToStart l v) l := by
  unfold pushToStart
  split
  · rename_i h
    exact (List.perm_cons_erase (List.contains_iff_mem.mp h)).symm
  · exact List.Perm.refl _

/-- `pushToEnd` reorders a list. -/
private theorem pushToEnd_perm (l : List Nat) (v : Nat) : List.Perm (pushToEnd l v) l := by
  unfold pushToEnd
  split
  · rename_i h
    exact (List.perm_append_singleton _ _).trans
      (List.perm_cons_erase (List.contains_iff_mem.mp h)).symm
  · exact List.Perm.refl _

/-- A fold of reorderings reorders. -/
private theorem foldl_push_perm (f : List Nat → Nat → List Nat) (hf : ∀ l v, List.Perm (f l v) l)
    (vs l : List Nat) : List.Perm (vs.foldl f l) l := by
  induction vs generalizing l with
  | nil => exact List.Perm.refl _
  | cons v vs ih => exact (ih _).trans (hf l v)

/-- `priorityOrder` reorders the indexes it is given. -/
private theorem priorityOrder_perm (l lows highs : List Nat) :
    List.Perm (priorityOrder l lows highs) l :=
  (foldl_push_perm _ pushToEnd_perm lows _).trans (foldl_push_perm _ pushToStart_perm highs _)

/-- Saving the proportions keeps the views. -/
private theorem saveProportions_items (sv : SplitView) : sv.saveProportions.items = sv.items := by
  unfold saveProportions; split <;> rfl

/-- Showing or hiding a fine view leaves it fine. -/
private theorem ok_setVisible (it : Item) (h : OK it) (visible : Bool) (s? : Option Nat) :
    OK (it.setVisible visible s?) := by
  unfold Item.setVisible
  split
  · exact h
  · split
    · rename_i hv
      refine ⟨h.1, ?_⟩
      have := clampSize_mem ((it.cachedSize.getD 0 : Nat) : Int) it.view.minimumSize
        it.view.maximumSize h.1
      simpa [InLimits, Item.minimum, Item.maximum] using this
    · refine ⟨h.1, ?_⟩
      simp [InLimits, Item.minimum, Item.maximum]

/-- Showing or hiding a view keeps every view within its limits (the view comes back at its
cached size clamped to its limits; the others take up the difference within theirs). This is
Code-OSS's `setViewVisible`, ported with the split view; only the tests call it, the app does
not. -/
theorem setViewVisible_inLimits (sv : SplitView) (index : Nat) (visible : Bool)
    (h : ∀ it ∈ sv.items, Sane it ∧ InLimits it) :
    ∀ it ∈ (sv.setViewVisible index visible).items, InLimits it := by
  have hok : ∀ it ∈ sv.items, OK it := h
  suffices ∀ it ∈ (sv.setViewVisible index visible).items, OK it from fun it hit => (this it hit).2
  unfold setViewVisible
  split
  · exact hok
  · rw [saveProportions_items]
    apply distribute_ok
    intro it hit
    rcases List.mem_or_eq_of_mem_set hit with hm | rfl
    · exact hok it hm
    · exact ok_setVisible _ ((all_ok_iff _).mp hok index) _ _

/-- Resizing a view from code to any size keeps every view within its limits. This is Code-OSS's
`resizeView`, ported with the split view; only the tests call it, the app does not. -/
theorem resizeView_inLimits (sv : SplitView) (index size : Nat)
    (h : ∀ it ∈ sv.items, Sane it ∧ InLimits it) :
    ∀ it ∈ (sv.resizeView index size).items, InLimits it := by
  have hok : ∀ it ∈ sv.items, OK it := h
  suffices ∀ it ∈ (sv.resizeView index size).items, OK it from fun it hit => (this it hit).2
  unfold resizeView
  split
  · exact hok
  · rename_i hn
    unfold relayout
    dsimp only
    rw [saveProportions_items]
    apply distribute_ok
    rw [all_ok_iff]
    intro j
    dsimp only
    have hsh := setSize_shape sv.items index (clampSize size (itemAt sv.items index).minimum
      (some (match (itemAt sv.items index).maximum with
        | none => sv.size
        | some m => min m sv.size)))
    apply resizeCore_ok
    · intro i
      exact sane_of_shape (itemAt_shape hsh i) ((all_ok_iff _).mp hok i).1
    · by_cases hji : j = index
      · right
        subst hji
        refine ⟨by rw [setSize_length]; omega, ?_⟩
        rw [(priorityOrder_perm _ _ _).mem_iff, List.mem_reverse, List.mem_range, setSize_length]
        omega
      · left
        rw [itemAt_setSize_ne _ _ _ _ hji]
        exact (all_ok_iff _).mp hok j

/-- One step of handing out empty space: toward the view's limit, never past zero, and a
remainder left over only when the view reached its limit. -/
private theorem clamp_step (lo size : Nat) (hi : Option Nat) (hlo : lo ≤ size)
    (hhi : ∀ m, hi = some m → size ≤ m) (e : Int) :
    (0 < e → 0 ≤ e - ((clampSize (size + e) lo hi : Nat) - size) ∧
        e - ((clampSize (size + e) lo hi : Nat) - size) ≤ e ∧
        (0 < e - ((clampSize (size + e) lo hi : Nat) - size) →
          hi = some (clampSize (size + e) lo hi))) ∧
      (e < 0 → e ≤ e - ((clampSize (size + e) lo hi : Nat) - size) ∧
        e - ((clampSize (size + e) lo hi : Nat) - size) ≤ 0 ∧
        (e - ((clampSize (size + e) lo hi : Nat) - size) < 0 →
          clampSize (size + e) lo hi = lo)) := by
  cases hi with
  | none =>
    simp only [clampSize, reduceCtorEq]
    omega
  | some m =>
    have := hhi m rfl
    simp only [clampSize, Option.some.injEq]
    omega

/-- Setting a view's size changes the content by the difference. -/
private theorem sum_setSize (acc : List Item) (i s : Nat) (h : i < acc.length) :
    ((setSize acc i s).map (·.size)).sum + (itemAt acc i).size = (acc.map (·.size)).sum + s := by
  induction acc generalizing i with
  | nil => simp at h
  | cons a acc ih =>
    cases i with
    | zero => simp [setSize, itemAt]; omega
    | succ i =>
      have := ih i (by simpa using h)
      simp only [setSize, itemAt, List.getD_cons_succ, List.set_cons_succ, List.map_cons,
        List.sum_cons] at this ⊢
      omega

/-- What handing out empty space keeps: the content and the remainder make the container; every
view fine; with space still to give, every view visited at its maximum; with space still to take,
every view visited at its minimum. -/
private def DInv (n : Nat) (T : Int) (acc : List Item) (e : Int) (S : List Nat) : Prop :=
  acc.length = n ∧ (((acc.map (·.size)).sum : Nat) : Int) + e = T ∧ (∀ it ∈ acc, OK it) ∧
    (0 < e → ∀ j ∈ S, (itemAt acc j).maximum = some (itemAt acc j).size) ∧
    (e < 0 → ∀ j ∈ S, (itemAt acc j).size = (itemAt acc j).minimum)

/-- The fold of `distributeEmptySpace` keeps `DInv` over the indexes it visits once each. -/
private theorem dist_fold (n : Nat) (T : Int) (f : List Item × Int → Nat → List Item × Int)
    (hf : ∀ acc e i, f (acc, e) i = if e == 0 then (acc, e) else
      (setSize acc i (clampSize ((itemAt acc i).size + e) (itemAt acc i).minimum
          (itemAt acc i).maximum),
        e - ((clampSize ((itemAt acc i).size + e) (itemAt acc i).minimum
          (itemAt acc i).maximum : Nat) - (itemAt acc i).size)))
    (o : List Nat) (hnd : o.Nodup) (hlt : ∀ i ∈ o, i < n) :
    ∀ acc e S, (∀ i ∈ o, i ∉ S) → DInv n T acc e S →
      DInv n T (o.foldl f (acc, e)).1 (o.foldl f (acc, e)).2 (S ++ o) := by
  induction o with
  | nil => intro acc e S _ h; simpa using h
  | cons i o ih =>
    intro acc e S hdisj h
    simp only [List.foldl_cons]
    rw [show S ++ i :: o = (S ++ [i]) ++ o by simp]
    have hnd' := (List.nodup_cons.mp hnd)
    obtain ⟨hlen, hsum, hok, hmax, hmin⟩ := h
    have hi : i < n := hlt i (by simp)
    have hiS : i ∉ S := hdisj i (by simp)
    apply ih hnd'.2 (fun j hj => hlt j (by simp [hj]))
    · intro j hj hjS
      rcases List.mem_append.mp hjS with h | h
      · exact hdisj j (by simp [hj]) h
      · rw [List.mem_singleton.mp h] at hj; exact hnd'.1 hj
    rw [hf]
    by_cases he : e = 0
    · subst he
      simp only [BEq.rfl, ↓reduceIte]
      refine ⟨hlen, hsum, hok, ?_, ?_⟩ <;> intro h <;> omega
    · simp only [beq_iff_eq, he, ↓reduceIte]
      have hokI := (all_ok_iff acc).mp hok i
      have hcl := clamp_step _ _ _ hokI.2.1 hokI.2.2 e
      generalize hs : clampSize ((itemAt acc i).size + e) (itemAt acc i).minimum
        (itemAt acc i).maximum = s at hcl
      have hil : i < acc.length := by omega
      have hsum' := sum_setSize acc i s hil
      refine ⟨by rw [setSize_length]; exact hlen, by omega, ?_, ?_, ?_⟩
      · rw [← hs]; exact ok_setSize acc hok i _
      · intro hpos j hj
        rcases List.mem_append.mp hj with hjS | hjI
        · have hji : j ≠ i := fun h => hiS (h ▸ hjS)
          rw [itemAt_setSize_ne _ _ _ _ hji]
          exact hmax (by omega) j hjS
        · rw [List.mem_singleton.mp hjI, itemAt_setSize_self _ _ _ hil]
          by_cases hep : 0 < e
          · exact (hcl.1 hep).2.2 hpos
          · omega
      · intro hneg j hj
        rcases List.mem_append.mp hj with hjS | hjI
        · have hji : j ≠ i := fun h => hiS (h ▸ hjS)
          rw [itemAt_setSize_ne _ _ _ _ hji]
          exact hmin (by omega) j hjS
        · rw [List.mem_singleton.mp hjI, itemAt_setSize_self _ _ _ hil]
          by_cases hen : e < 0
          · exact (hcl.2 hen).2.2 hneg
          · omega

/-- A fold that only sets sizes keeps every view's shape. -/
private theorem fold_shape {σ : Type} (f : List Item × σ → Nat → List Item × σ)
    (hf : ∀ acc x i, (f (acc, x) i).1 = acc ∨ ∃ s, (f (acc, x) i).1 = setSize acc i s)
    (o : List Nat) :
    ∀ (acc : List Item) (x : σ), (o.foldl f (acc, x)).1.map shape = acc.map shape := by
  induction o with
  | nil => intro acc x; rfl
  | cons i o ih =>
    intro acc x
    simp only [List.foldl_cons]
    rw [ih]
    rcases hf acc x i with h | ⟨s, h⟩
    · rw [h]
    · rw [h, setSize_shape]

/-- Lists of the same shapes have the same minimums. -/
private theorem minimumSize_eq (xs ys : List Item) (h : xs.map shape = ys.map shape) :
    (xs.map (·.minimum)).sum = (ys.map (·.minimum)).sum := by
  have e (zs : List Item) : zs.map (·.minimum) =
      (zs.map shape).map fun p => if p.2.1 then p.1.minimumSize else 0 := by
    rw [List.map_map]; rfl
  rw [e, e, h]

/-- Lists of the same shapes have the same maximum. -/
private theorem maximumSize_eq (xs ys : List Item) (h : xs.map shape = ys.map shape) :
    ({ items := xs } : SplitView).maximumSize = ({ items := ys } : SplitView).maximumSize := by
  have e (zs : List Item) : ({ items := zs } : SplitView).maximumSize =
      ((zs.map shape).map fun p => if p.2.1 then p.1.maximumSize else some 0).foldl
        (fun acc m => do return (← acc) + (← m)) (some 0) := by
    simp only [maximumSize, List.map_map, List.foldl_map]; rfl
  rw [e, e, h]

/-- With every view at its maximum, the sum of the maximums is the content. -/
private theorem foldl_max (xs : List Item) (h : ∀ it ∈ xs, it.maximum = some it.size) (a : Nat) :
    xs.foldl (fun acc it => do return (← acc) + (← it.maximum)) (some a) =
      some (a + (xs.map (·.size)).sum) := by
  induction xs generalizing a with
  | nil => simp
  | cons x xs ih =>
    simp only [List.foldl_cons, h x (by simp)]
    rw [show (do return (← some a) + (← some x.size) : Option Nat) = some (a + x.size) from rfl,
      ih (fun it hit => h it (by simp [hit]))]
    simp [Nat.add_assoc]

/-- Handing out empty space keeps every view's shape. -/
private theorem distribute_shape (sv : SplitView) (lpi : Option Nat) :
    (sv.distributeEmptySpace lpi).items.map shape = sv.items.map shape := by
  unfold distributeEmptySpace
  dsimp only
  apply fold_shape
  intro acc x i
  dsimp only
  split
  · exact Or.inl rfl
  · exact Or.inr ⟨_, rfl⟩

/-- Handing out empty space over a reordering of every index fills a feasible container. -/
private theorem fold_content (items : List Item) (T : Int)
    (f : List Item × Int → Nat → List Item × Int)
    (hf : ∀ acc e i, f (acc, e) i = if e == 0 then (acc, e) else
      (setSize acc i (clampSize ((itemAt acc i).size + e) (itemAt acc i).minimum
          (itemAt acc i).maximum),
        e - ((clampSize ((itemAt acc i).size + e) (itemAt acc i).minimum
          (itemAt acc i).maximum : Nat) - (itemAt acc i).size)))
    (o : List Nat) (hperm : List.Perm o (List.range items.length).reverse)
    (hok : ∀ it ∈ items, OK it) (hminT : (((items.map (·.minimum)).sum : Nat) : Int) ≤ T)
    (hmaxT : ∀ m, ({ items } : SplitView).maximumSize = some m → T ≤ m) (e0 : Int)
    (he0 : (((items.map (·.size)).sum : Nat) : Int) + e0 = T) :
    ((((o.foldl f (items, e0)).1.map (·.size)).sum : Nat) : Int) = T := by
  have hmem : ∀ j, j ∈ o ↔ j < items.length := by
    intro j; rw [hperm.mem_iff, List.mem_reverse, List.mem_range]
  have hnd : o.Nodup := (hperm.trans (List.reverse_perm _)).nodup_iff.mpr List.nodup_range
  have h0 : DInv items.length T items e0 [] :=
    ⟨rfl, he0, hok, fun _ _ h => by simp at h, fun _ _ h => by simp at h⟩
  have hd := dist_fold items.length T f hf o hnd (fun i hi => (hmem i).mp hi) items e0 []
    (fun _ _ h => by simp at h) h0
  have hsh : (o.foldl f (items, e0)).1.map shape = items.map shape := by
    apply fold_shape
    intro acc x i
    rw [hf]
    split
    · exact Or.inl rfl
    · exact Or.inr ⟨_, rfl⟩
  generalize o.foldl f (items, e0) = r at hd hsh ⊢
  obtain ⟨acc, e⟩ := r
  obtain ⟨hlen, hsum, -, hmx, hmn⟩ := hd
  simp only at hlen hsum hmx hmn hsh ⊢
  have hall (P : Item → Prop) (hP : ∀ j ∈ [] ++ o, P (itemAt acc j)) : ∀ it ∈ acc, P it := by
    intro it hit
    obtain ⟨j, hj, rfl⟩ := List.getElem_of_mem hit
    have := hP j (by simp [hmem]; omega)
    simpa [itemAt, List.getD_eq_getElem?_getD, hj] using this
  rcases Int.lt_trichotomy e 0 with hneg | hz | hpos
  · have hm := hall (fun it => it.size = it.minimum) (hmn hneg)
    have : (acc.map (·.minimum)).sum = (acc.map (·.size)).sum :=
      congrArg List.sum (List.map_congr_left fun it hit => (hm it hit).symm)
    rw [minimumSize_eq acc items hsh] at this
    omega
  · omega
  · have hm := hall (fun it => it.maximum = some it.size) (hmx hpos)
    have := hmaxT _ (by
      rw [maximumSize_eq items acc hsh.symm]
      show acc.foldl _ (some 0) = _
      rw [foldl_max acc hm 0, Nat.zero_add])
    omega

/-- `distributeEmptySpace` fills a container the limits allow. -/
private theorem distribute_content (sv : SplitView) (lpi : Option Nat)
    (hok : ∀ it ∈ sv.items, OK it) (hmin : sv.minimumSize ≤ sv.size)
    (hmax : ∀ m, sv.maximumSize = some m → sv.size ≤ m) :
    (sv.distributeEmptySpace lpi).contentSize = sv.size := by
  unfold distributeEmptySpace
  dsimp only
  apply Int.ofNat.inj
  apply fold_content sv.items sv.size (fun x i => if x.2 == 0 then (x.1, x.2) else
    (setSize x.1 i (clampSize ((itemAt x.1 i).size + x.2) (itemAt x.1 i).minimum
      (itemAt x.1 i).maximum),
      x.2 - ((clampSize ((itemAt x.1 i).size + x.2) (itemAt x.1 i).minimum
        (itemAt x.1 i).maximum : Nat) - (itemAt x.1 i).size))) (fun acc e i => rfl)
  · split
    · exact priorityOrder_perm _ _ _
    · exact (pushToEnd_perm _ _).trans (priorityOrder_perm _ _ _)
  · exact hok
  · exact Int.ofNat_le.mpr hmin
  · intro m hm; exact Int.ofNat_le.mpr (hmax m hm)
  · simp only [contentSize, sizes]
    omega

/-- `resizeCore` keeps every view's shape. -/
private theorem resizeCore_shape (items : List Item) (index : Nat) (delta : Int)
    (sizes lows highs : List Nat) (oMin oMax : Option Int) :
    (resizeCore items index delta sizes lows highs oMin oMax).1.map shape = items.map shape := by
  unfold resizeCore
  dsimp only
  split
  · rfl
  · rw [fold_shape _ (fun _ _ _ => Or.inr ⟨_, rfl⟩), fold_shape _ (fun _ _ _ => Or.inr ⟨_, rfl⟩)]

/-- A member of a list of numbers is at most their sum. -/
private theorem le_sum_of_mem (l : List Nat) (a : Nat) (h : a ∈ l) : a ≤ l.sum := by
  induction l with
  | nil => simp at h
  | cons x l ih =>
    rcases List.mem_cons.mp h with rfl | h
    · simp
    · have := ih h; simp; omega

/-- A view of a list is in it, below its length. -/
private theorem itemAt_mem (xs : List Item) (j : Nat) (h : j < xs.length) : itemAt xs j ∈ xs := by
  simp only [itemAt, List.getD_eq_getElem?_getD, List.getElem?_eq_getElem h, Option.getD_some]
  exact List.getElem_mem h

/-- Past the end of a list, `itemAt` is the default view. -/
private theorem itemAt_of_le (xs : List Item) (j : Nat) (h : xs.length ≤ j) :
    itemAt xs j = default := by
  simp [itemAt, List.getD_eq_getElem?_getD, List.getElem?_eq_none h]

/-- Every view of a list of consistent views, and the default one past its end, is consistent. -/
private theorem all_sane (xs : List Item) (h : ∀ it ∈ xs, Sane it) (i : Nat) :
    Sane (itemAt xs i) := by
  by_cases hi : i < xs.length
  · exact h _ (itemAt_mem xs i hi)
  · rw [itemAt_of_le xs i (by omega)]; exact ok_default.1

/-- The saved proportions of a `Proportioned` split view add up to more than 0. -/
private theorem proportioned_total (sv : SplitView) (ps : List (Option Nat))
    (hw : ∃ i w, i < sv.items.length ∧ ps.getD i none = some w ∧ 0 < w) :
    0 < (List.filterMap (fun i => ps.getD i none) (List.range sv.items.length)).sum := by
  obtain ⟨i, w, hi, hwi, hw0⟩ := hw
  have hm : w ∈ List.filterMap (fun i => ps.getD i none) (List.range sv.items.length) :=
    List.mem_filterMap.mpr ⟨i, List.mem_range.mpr hi, hwi⟩
  have := le_sum_of_mem _ _ hm
  omega

/-- What a layout does before it hands out the empty space, from any start of `Starts`: it sets
the container's size and leaves every view within its limits (without saved proportions every
view goes through `resizeCore`'s clamp; with a proportion for every view and a positive total
every view is clamped to its share), and every view's shape as it was. -/
private theorem layout_pre (sv : SplitView) (size : Nat) (h : Starts sv) :
    ∃ sv' : SplitView, sv.layout size = sv'.distributeEmptySpace ∧ sv'.size = size ∧
      (∀ it ∈ sv'.items, OK it) ∧ sv'.items.map shape = sv.items.map shape := by
  obtain ⟨hS0, hstart⟩ := h
  have hS : ∀ i, Sane (itemAt sv.items i) := all_sane _ hS0
  unfold layout
  dsimp only
  refine ⟨_, rfl, ?_, ?_, ?_⟩
  · split <;> rfl
  · split
    · rename_i hnone
      rw [all_ok_iff]
      intro j
      apply resizeCore_ok _ hS _ _ _ _ _ _ _ j
      by_cases hj : j < sv.items.length
      · rcases hstart with hin | -
        · exact Or.inl ⟨hS j, hin _ (itemAt_mem _ j hj)⟩
        · refine Or.inr ⟨by omega, ?_⟩
          rw [(priorityOrder_perm _ _ _).mem_iff, List.mem_reverse, List.mem_range]
          omega
      · exact Or.inl (by rw [itemAt_of_le _ j (by omega)]; exact ok_default)
    · rename_i ps hps
      intro it hit
      simp only [List.mem_map] at hit
      obtain ⟨⟨i, it0⟩, hmem, rfl⟩ := hit
      have hi : i < sv.items.length := List.mem_range.mp (List.of_mem_zip hmem).1
      have hS1 : Sane it0 := hS0 it0 (List.of_mem_zip hmem).2
      dsimp only
      rcases hstart with hin | hnone | ⟨ps', hps', hs, hw⟩
      · have h0 : OK it0 := ⟨hS1, hin it0 (List.of_mem_zip hmem).2⟩
        split
        · split
          · exact ok_clamp it0 hS1 _
          · exact h0
        · exact h0
      · rw [hps] at hnone; cases hnone
      · rw [hps] at hps'
        cases hps'
        have htot := proportioned_total sv ps hw
        split
        · simp only [htot, ↓reduceIte]
          exact ok_clamp it0 hS1 _
        · rename_i hn
          have := hs i hi
          rw [hn] at this
          cases this
  · split
    · exact resizeCore_shape _ _ _ _ _ _ _ _
    · rw [List.map_map]
      refine (List.map_congr_left (g := shape ∘ Prod.snd) fun p _ => ?_).trans ?_
      · obtain ⟨i, it0⟩ := p
        simp only [Function.comp_apply]
        split
        · split <;> rfl
        · rfl
      · rw [← List.map_map, List.map_snd_zip (by simp)]

/-- After a layout to any size every view is within its limits, from any start of `Starts`: the
views within their limits, a row or a column without saved proportions, or a split view with a
proportion for every view (sizes outside the limits included). -/
theorem layout_inLimits (sv : SplitView) (size : Nat) (h : Starts sv) :
    ∀ it ∈ (sv.layout size).items, InLimits it := by
  obtain ⟨sv', he, -, hok', -⟩ := layout_pre sv size h
  rw [he]
  exact fun it hit => (distribute_ok sv' none hok' it hit).2

/-- The views fill the container exactly: after a layout to `size`, from any start of `Starts`, the
views' sizes add up to it whenever it is at least the sum of the views' minimums and at most the
sum of their maximums (the limits allow it). Below the minimums the views overflow the container;
that case is not covered. -/
theorem layout_contentSize (sv : SplitView) (size : Nat) (h : Starts sv)
    (hmin : sv.minimumSize ≤ size) (hmax : ∀ m, sv.maximumSize = some m → size ≤ m) :
    (sv.layout size).contentSize = size := by
  obtain ⟨sv', he, hs, hok', hsh⟩ := layout_pre sv size h
  rw [he]
  apply (distribute_content sv' none hok' _ _).trans hs
  · rw [hs]
    show (sv'.items.map (·.minimum)).sum ≤ size
    rw [minimumSize_eq _ _ hsh]; exact hmin
  · intro m hm
    rw [hs]
    apply hmax
    rw [← hm]
    exact maximumSize_eq _ _ hsh.symm

/-- Handing out empty space keeps the container and the proportions. -/
private theorem distribute_fields (sv : SplitView) (lpi : Option Nat) :
    (sv.distributeEmptySpace lpi).size = sv.size ∧
      (sv.distributeEmptySpace lpi).proportions = sv.proportions ∧
      (sv.distributeEmptySpace lpi).proportionalLayout = sv.proportionalLayout := by
  unfold distributeEmptySpace; exact ⟨rfl, rfl, rfl⟩

/-- A layout keeps the proportions and every view's shape. -/
private theorem layout_fields (sv : SplitView) (s : Nat) :
    (sv.layout s).proportions = sv.proportions ∧
      (sv.layout s).proportionalLayout = sv.proportionalLayout ∧
      (sv.layout s).items.map shape = sv.items.map shape := by
  unfold layout
  dsimp only
  refine ⟨?_, ?_, ?_⟩
  · rw [(distribute_fields _ _).2.1]; split <;> rfl
  · rw [(distribute_fields _ _).2.2]; split <;> rfl
  · rw [distribute_shape]
    split
    · exact resizeCore_shape _ _ _ _ _ _ _ _
    · rw [List.map_map]
      refine (List.map_congr_left (g := shape ∘ Prod.snd) fun p _ => ?_).trans ?_
      · obtain ⟨i, it0⟩ := p
        simp only [Function.comp_apply]
        split
        · split <;> rfl
        · rfl
      · rw [← List.map_map, List.map_snd_zip (by simp)]

/-- A proportional split view in which every view has a saved proportion and one of them is not 0
(the editor groups), laid out to one size and then to another, has the sizes it gets when laid out
to the second size at once: the ratio survives any sequence of window sizes. With every saved
proportion 0 the layout keeps the sizes it has, and this is not claimed. -/
theorem layout_layout_proportional (sv : SplitView) (ps : List (Option Nat)) (s1 s2 : Nat)
    (hp : sv.proportions = some ps) (hs : ∀ i < sv.items.length, (ps.getD i none).isSome)
    (hw : ∃ i w, i < sv.items.length ∧ ps.getD i none = some w ∧ 0 < w) :
    ((sv.layout s1).layout s2).sizes = (sv.layout s2).sizes := by
  suffices (sv.layout s1).layout s2 = sv.layout s2 by rw [this]
  obtain ⟨hp1, hpl1, hsh1⟩ := layout_fields sv s1
  have hlen : (sv.layout s1).items.length = sv.items.length := by
    simpa using congrArg List.length hsh1
  generalize sv.layout s1 = L1 at hp1 hpl1 hsh1 hlen
  rw [hp] at hp1
  unfold layout
  rw [hp1, hp]
  dsimp only
  rw [hlen, hpl1]
  have hnone :
      List.filter (fun i => (ps.getD i none).isNone) (List.range sv.items.length) = [] := by
    rw [List.filter_eq_nil_iff]
    intro i hi
    have := hs i (List.mem_range.mp hi)
    simpa [Option.isNone_iff_eq_none, Option.isSome_iff_ne_none] using this
  have htot : 0 < (List.filterMap (fun i => ps.getD i none) (List.range sv.items.length)).sum := by
    obtain ⟨i, w, hi, hwi, hw0⟩ := hw
    have hm : w ∈ List.filterMap (fun i => ps.getD i none) (List.range sv.items.length) :=
      List.mem_filterMap.mpr ⟨i, List.mem_range.mpr hi, hwi⟩
    have := le_sum_of_mem _ _ hm
    omega
  simp only [hnone, List.map_nil, List.sum_nil, htot, ↓reduceIte]
  congr 2
  apply List.ext_getElem
  · simp [hlen]
  · intro k h1 h2
    simp only [List.getElem_map, List.getElem_zip, List.getElem_range]
    have hk : k < sv.items.length := by simp at h2; omega
    have hkl : k < L1.items.length := by omega
    obtain ⟨w, hwk⟩ := Option.isSome_iff_exists.mp (hs k hk)
    have hshk : shape L1.items[k] = shape sv.items[k] := by
      have := congrArg (·[k]?) hsh1
      simp only [List.getElem?_map, List.getElem?_eq_getElem hk, List.getElem?_eq_getElem hkl,
        Option.map_some, Option.some.injEq] at this
      exact this
    obtain ⟨hmn, hmx, -⟩ := minimum_of_shape hshk
    simp only [shape, Prod.mk.injEq] at hshk
    obtain ⟨hv, hvis, hc⟩ := hshk
    rw [hwk]
    dsimp only
    rw [hmn, hmx, hv, hvis, hc]

/-- What `laidOut` returns: the layout, or the split view as it stands when it fills `size` and
every shown view is within its limits. -/
private theorem laidOut_cases (sv : SplitView) (size : Nat) :
    sv.laidOut size = sv.layout size ∨
      (sv.laidOut size = sv ∧ sv.contentSize = size ∧ ∀ it ∈ sv.items, (!it.visible ||
        (decide (it.view.minimumSize ≤ it.size) &&
          it.view.maximumSize.all fun x => decide (it.size ≤ x))) = true) := by
  unfold laidOut
  dsimp only
  split <;> split
  all_goals first
    | exact Or.inl rfl
    | (rename_i hc
       simp only [Bool.and_eq_true, beq_iff_eq, List.all_eq_true] at hc
       exact Or.inr ⟨rfl, hc.1.1.2, hc.2⟩)

/-- `laidOut`, the layout every split view of the app goes through, leaves every view within its
limits, from any start of `Starts` in which a hidden view has size 0 (as `SplitView.item` and
`fixedItem` hide one): it either keeps a split view that is laid out already, or lays it out. -/
theorem laidOut_inLimits (sv : SplitView) (size : Nat) (h : Starts sv)
    (hhid : ∀ it ∈ sv.items, it.visible = false → it.size = 0) :
    ∀ it ∈ (sv.laidOut size).items, InLimits it := by
  rcases laidOut_cases sv size with he | ⟨he, -, hw⟩
  · rw [he]; exact layout_inLimits sv size h
  · rw [he]
    intro it hit
    have hwi := hw it hit
    cases hv : it.visible
    · have h0 := hhid it hit hv
      simp [InLimits, Item.minimum, Item.maximum, hv, h0]
    · simp only [hv, Bool.not_true, Bool.false_or, Bool.and_eq_true, decide_eq_true_eq] at hwi
      refine ⟨by simpa [Item.minimum, hv] using hwi.1, fun m hm => ?_⟩
      simp only [Item.maximum, hv, ↓reduceIte] at hm
      simpa [hm] using hwi.2

/-- After `laidOut`, from any start of `Starts`, the views fill the container whenever the limits
allow it. -/
theorem laidOut_contentSize (sv : SplitView) (size : Nat) (h : Starts sv)
    (hmin : sv.minimumSize ≤ size) (hmax : ∀ m, sv.maximumSize = some m → size ≤ m) :
    (sv.laidOut size).contentSize = size := by
  rcases laidOut_cases sv size with he | ⟨he, hc, -⟩
  · rw [he]; exact layout_contentSize sv size h hmin hmax
  · rw [he]; exact hc

/-- A split view built by `proportionalOf` from at least one view saves a proportion for every
view, and not all of them are 0: the sizes when one is not 0, else 1 for each. -/
theorem proportionalOf_proportioned (views : List (View × Nat)) (h : views ≠ []) :
    Proportioned (proportionalOf views) := by
  unfold proportionalOf
  dsimp only
  refine ⟨_, rfl, fun i hi => ?_, ?_⟩
  · simp only [List.length_map] at hi
    simp [List.getD_eq_getElem?_getD, hi]
  · split
    · rename_i heven
      obtain ⟨v, rest, rfl⟩ := List.exists_cons_of_ne_nil h
      exact ⟨0, 1, by simp, by simp, Nat.one_pos⟩
    · rename_i heven
      simp only [Bool.not_eq_true, List.all_eq_false, beq_iff_eq] at heven
      obtain ⟨it, hit, hne⟩ := heven
      obtain ⟨i, hi, rfl⟩ := List.getElem_of_mem hit
      refine ⟨i, _, by simpa using hi, ?_, Nat.pos_of_ne_zero hne⟩
      simp only [List.length_map] at hi
      simp [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hi]

/-- The GUI's two editor groups (`Points.groups`, each at least 220 points) are within their
limits after every layout, whatever the saved proportions `l`, `r` and the room (`Points.groupsOf`
builds the start with `proportionalOf`). -/
theorem groups_inLimits (l r room : Nat) :
    ∀ it ∈ (Layout.Points.groups l r room).items, InLimits it := by
  apply laidOut_inLimits
  · refine ⟨?_, Or.inr (Or.inr (proportionalOf_proportioned _ (by simp)))⟩
    intro it hit
    simp only [Layout.Points.groupsOf, proportionalOf, List.map_cons, List.map_nil,
      List.mem_cons, List.not_mem_nil, or_false] at hit
    rcases hit with rfl | rfl <;> intro m hm <;> simp [Part.editorGroup] at hm
  · intro it hit hv
    simp only [Layout.Points.groupsOf, proportionalOf, List.map_cons, List.map_nil,
      List.mem_cons, List.not_mem_nil, or_false] at hit
    rcases hit with rfl | rfl <;> simp at hv

-- The app's start is not within the limits: the terminal's two editor groups in a 100-column
-- editor, as `Cells.cellGroups 0 100` builds them, start at one cell each, below the minimum of
-- 30, so `InLimits` fails there, while `Starts` holds and the layout gives each 50 (evaluated).
#guard
  let g : View := { minimumSize := Layout.splitMinGroup }
  let sv := proportionalOf [(g, 1), (g, 1)]
  let within (it : Item) : Bool := it.minimum ≤ it.size && it.maximum.all (it.size ≤ ·)
  !(sv.items.all within) && sv.proportions == some [some 1, some 1] &&
    (sv.laidOut 100).sizes == [50, 50] && Layout.cellGroups 0 100 == 50

-- The statements are not vacuous: a side bar (at least 170) and an editor (High, at least 220)
-- in a 1500-point row are within their limits and fill 900 points, and two proportional groups
-- of 1 : 2 keep their ratio through 600 points (evaluated).
#guard
  let sv := SplitView.ofViews [(Part.sideBar, 300), (Part.editorW, 1200)] 1500
  let within (it : Item) : Bool := it.minimum ≤ it.size && it.maximum.all (it.size ≤ ·)
  -- the hypotheses: every view within its limits, and 900 between the minimums and maximums
  sv.items.all within && sv.minimumSize ≤ 900 && sv.maximumSize.isNone &&
    (sv.layout 900).sizes == [300, 600] && (sv.layout 900).contentSize == 900
#guard
  let sv := SplitView.proportionalOf [(Part.editorGroup, 400), (Part.editorGroup, 800)]
  sv.proportions == some [some 400, some 800] &&
    ((sv.layout 600).layout 1500).sizes == (sv.layout 1500).sizes &&
    (sv.layout 1500).sizes == [500, 1000]

end IdeilProofs.UI.Layout.SplitView
