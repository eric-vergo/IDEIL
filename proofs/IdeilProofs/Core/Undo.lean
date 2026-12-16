/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
-/
import Ideil.Core.Undo
import IdeilProofs.Core.LineDiff
import IdeilProofs.Support

/-!
# The undo history

These are properties of `Ideil.Core.Undo`, the history of changes:

* An undo directly after an edit gives back the buffer before the edit.
* A redo directly after an undo gives back the buffer that was current.
* An undo directly after a redo gives back the buffer that was current before the redo.
* An edit that continues the open group keeps the group as one step. An undo takes this step back
  to the buffer before the first edit of the group.
* An edit clears the steps that a redo can do.
* The history never holds more steps than its limit permits, after each sequence of edits, undos
  and redos.

The history records an edit with the lines that it kept at the two ends (`LineDiff`). The editor
gives `LineDiff.of` of the lines before and after the edit, and this value describes the edit
(`IdeilProofs.Core.LineDiff.of_valid`). Thus the hypotheses below are true for each edit that the
editor records.

## Main statements

* `IdeilProofs.Core.Undo.apply_inverse`, `apply_back`: a change and its inverse cancel. The change
  recorded for an edit takes the lines after the edit back to the lines before it.
* `IdeilProofs.Core.Undo.undo_record`: undo after `record` returns the buffer before the edit.
* `IdeilProofs.Core.Undo.undo_recordGrouped`: undo after an edit that continues the group returns
  the buffer before the first edit of the group.
* `IdeilProofs.Core.Undo.redo_undo`: redo after undo returns the lines of the buffer that was
  current, with the cursor at some position.
* `IdeilProofs.Core.Undo.undo_redo`: undo after redo returns the buffer that was current.
* `IdeilProofs.Core.Undo.redo_record`: after an edit there is nothing to redo.
* `IdeilProofs.Core.Undo.undo_eq_none_iff`: undo does nothing exactly when there is no step to
  undo.
* `IdeilProofs.Core.Undo.keepWithin_prefix`: the trim keeps the newest steps, in their order.
* `IdeilProofs.Core.Undo.keepWithin_length_le`: the history after the trim has at most
  `max limit 1` steps.
* `IdeilProofs.Core.Undo.keepWithin_share`: a tail within both limits needs no trim.
* `IdeilProofs.Core.Undo.keepWithin_lines`: the lines fit the budget or only one step remains.
* `IdeilProofs.Core.Undo.bounded_record`, `bounded_recordGrouped`, `bounded_undo`,
  `bounded_redo`: the steps to undo and the steps to redo are at most `max limit 1` together.
-/

namespace IdeilProofs.Core.Undo

open Ideil.Core
open IdeilProofs.Core.LineDiff (Valid)

/-! ## Changes -/

/-- If `p + s` is at most the size of an array, then the array is the join of its lines `[0, p)`,
`[p, size - s)` and `[size - s, size)`. -/
theorem extract_three (a : Array String) (p s : Nat) (h : p + s ≤ a.size) :
    a.extract 0 p ++ a.extract p (a.size - s) ++ a.extract (a.size - s) a.size = a := by
  apply Array.ext
  · simp; omega
  · intro i h1 h2
    simp only [Array.size_append, Array.size_extract] at h1
    simp only [Array.getElem_append, Array.size_append, Array.size_extract, Array.getElem_extract]
    repeat' split
    all_goals (congr 1; omega)

/-- A change made on `ls` gives the kept lines at the two ends of `ls`, with `mid` between them.
This is also true when the definition sets the one line in place. -/
theorem apply_eq (c : LineChange) (ls : Array String) :
    c.apply ls = ls.extract 0 (c.kept ls).1 ++ c.mid ++
      ls.extract (ls.size - (c.kept ls).2) ls.size := by
  simp only [LineChange.apply]
  split
  · rename_i h
    simp only [Bool.and_eq_true, beq_iff_eq] at h
    obtain ⟨h1, h2⟩ := h
    generalize (c.kept ls).1 = p at h2 ⊢
    generalize (c.kept ls).2 = s at h2 ⊢
    have hm : c.mid = #[c.mid[0]!] := by
      apply Array.ext
      · simp [h1]
      · intro i hi _
        have : i = 0 := by simp at *; omega
        subst this
        simp [getElem!_pos c.mid 0 (by omega)]
    rw [hm, show ls.size - s = p + 1 by omega]
    apply Array.ext
    · simp; omega
    · intro i h3 h4
      simp only [Array.set!_eq_setIfInBounds, Array.size_setIfInBounds] at h3
      simp only [Array.set!_eq_setIfInBounds, Array.getElem_append,
        Array.size_append, Array.size_extract, Array.getElem_extract, List.size_toArray,
        List.length_cons, List.length_nil] at h3 ⊢
      repeat' split
      all_goals
        rw [Array.getElem_setIfInBounds]
        split
        all_goals first | omega | (simp; done) | (congr 1; omega) | (simp at *; omega)
  · rfl

/-- The inverse of a change, made on the lines that the change gave, gives back the lines that the
change was made on. -/
theorem apply_inverse (c : LineChange) (ls : Array String) :
    (c.inverse ls).apply (c.apply ls) = ls := by
  simp only [LineChange.inverse, apply_eq, LineChange.kept]
  generalize hp : min c.pre ls.size = p
  generalize hs : min c.suf (ls.size - p) = s
  have hps : p + s ≤ ls.size := by omega
  have hR : (ls.extract 0 p ++ c.mid ++ ls.extract (ls.size - s) ls.size).size =
      p + c.mid.size + s := by simp; omega
  rw [hR, show min p (p + c.mid.size + s) = p by omega,
    show min s (p + c.mid.size + s - p) = s by omega]
  have e1 : (ls.extract 0 p ++ c.mid ++ ls.extract (ls.size - s) ls.size).extract 0 p =
      ls.extract 0 p := by
    simp only [Array.extract_append, Array.size_extract, Array.extract_extract]
    simp [show min p ls.size = p by omega]
  have e2 : (ls.extract 0 p ++ c.mid ++ ls.extract (ls.size - s) ls.size).extract
      (p + c.mid.size + s - s) (p + c.mid.size + s) = ls.extract (ls.size - s) ls.size := by
    simp only [Array.extract_append, Array.size_extract, Array.extract_extract]
    simp [show min p ls.size = p by omega]
    rw [Array.extract_empty_of_stop_le_start (by omega),
      show min (ls.size - s + s) ls.size = ls.size by omega]
    simp
  rw [e1, e2]
  exact extract_three ls p s hps

/-- Let `d` describe the edit from `old` to `new`. Then the change recorded for the edit
(`LineChange.back`), made on the lines after the edit, gives back the lines before it. -/
theorem apply_back (old new : Array String) (d : Ideil.Core.LineDiff) (h : Valid d old new) :
    (LineChange.back old d).apply new = old := by
  obtain ⟨h1, h2, h3, h4⟩ := h
  simp only [LineChange.back, apply_eq, LineChange.kept,
    show min d.pre new.size = d.pre by omega, show min d.suf (new.size - d.pre) = d.suf by omega]
  rw [← h3, ← h4]
  exact extract_three old d.pre d.suf h1

/-- If two arrays agree on the lines that a change keeps, then the change gives the same lines on
the two arrays. -/
theorem apply_congr (c : LineChange) (a b : Array String) (hpa : c.pre + c.suf ≤ a.size)
    (hpb : c.pre + c.suf ≤ b.size) (h3 : a.extract 0 c.pre = b.extract 0 c.pre)
    (h4 : a.extract (a.size - c.suf) a.size = b.extract (b.size - c.suf) b.size) :
    c.apply a = c.apply b := by
  simp only [apply_eq, LineChange.kept, show min c.pre a.size = c.pre by omega,
    show min c.suf (a.size - c.pre) = c.suf by omega, show min c.pre b.size = c.pre by omega,
    show min c.suf (b.size - c.pre) = c.suf by omega, h3, h4]

/-- Take changes made in order. Their inverses, made in their order, give back the lines that the
first change was made on, and then the changes in `acc` are made. -/
theorem applyAll_invertAll (cs : List LineChange) (ls : Array String) (acc : List LineChange) :
    LineChange.applyAll (LineChange.invertAll cs ls acc) (LineChange.applyAll cs ls) =
      LineChange.applyAll acc ls := by
  induction cs generalizing ls acc with
  | nil => rfl
  | cons c cs ih =>
    simp only [LineChange.invertAll, LineChange.applyAll]
    rw [ih, LineChange.applyAll, apply_inverse]

/-- A step and its reverse cancel. The reverse, made on the buffer that the step gave back, gives
back the lines that the step was made on. -/
theorem restore_reverse (st : UndoStep) (cur : Buffer) (p : Pos) (g : Nat) (a : Pos) :
    ((st.reverse cur p g a).restore (st.restore cur)).lines = cur.lines := by
  simp only [UndoStep.reverse, UndoStep.restore]
  exact applyAll_invertAll st.changes cur.lines []

/-! ## Trimming -/

/-- `keepWithin` always keeps the newest step. -/
theorem keepWithin_cons (l b : Nat) (x : UndoStep) (xs : List UndoStep) :
    ∃ ys, keepWithin l b (x :: xs) = x :: ys :=
  ⟨_, rfl⟩

/-- The trim loop keeps at most as many steps as its count `n`. -/
theorem keepWithin_go_length_le (n b : Nat) (xs : List UndoStep) :
    (keepWithin.go n b xs).length ≤ n := by
  induction n generalizing b xs with
  | zero => simp [keepWithin.go]
  | succ n ih =>
    cases xs with
    | nil => simp [keepWithin.go]
    | cons y ys =>
      simp only [keepWithin.go]
      split
      · simp only [List.length_cons]; have := ih (b - y.lines) ys; omega
      · simp

/-- Sharing the tail has the same result as trimming it, even with a zero limit. -/
theorem keepWithin_share (n b : Nat) (xs : List UndoStep) :
    keepWithin.fits n b xs = true → keepWithin.go n b xs = xs := by
  induction n generalizing b xs with
  | zero => cases xs <;> simp [keepWithin.fits, keepWithin.go]
  | succ n ih =>
    cases xs with
    | nil => simp [keepWithin.go]
    | cons y ys =>
      simp only [keepWithin.fits, keepWithin.go]
      split
      · intro h
        rw [ih _ _ h]
      · simp

/-- Sharing does not change the retained prefix. -/
private theorem trim_cons (l b : Nat) (x : UndoStep) (xs : List UndoStep) :
    keepWithin l b (x :: xs) =
      x :: (if x.lines ≤ b then keepWithin.go (l - 1) (b - x.lines) xs else []) := by
  simp only [keepWithin]
  split
  · rw [ite_eq_right (by omega)]
  · rename_i h
    rw [ite_eq_left (Nat.le_of_not_gt h)]
    split
    · rename_i fits
      rw [keepWithin_share _ _ _ fits]
    · rfl

/-- For each line budget, `keepWithin` keeps at most `max limit 1` steps. -/
theorem keepWithin_length_le (l b : Nat) (xs : List UndoStep) :
    (keepWithin l b xs).length ≤ max l 1 := by
  cases xs with
  | nil => simp [keepWithin]
  | cons x rest =>
    simp only [trim_cons, List.length_cons]
    split
    · have := keepWithin_go_length_le (l - 1) (b - x.lines) rest
      omega
    · simp
      omega

/-- The trimming loop keeps a prefix of what it is given. -/
private theorem go_prefix (n b : Nat) (xs : List UndoStep) : keepWithin.go n b xs <+: xs := by
  induction n generalizing b xs with
  | zero => simp [keepWithin.go]
  | succ n ih =>
    cases xs with
    | nil => simp [keepWithin.go]
    | cons y ys =>
      simp only [keepWithin.go]
      split
      · exact (List.prefix_cons_inj y).mpr (ih _ ys)
      · exact List.nil_prefix

/-- The trim keeps a prefix of the history, that is, the newest steps in their order. It never
reorders a step or adds a step. -/
theorem keepWithin_prefix (l b : Nat) (xs : List UndoStep) : keepWithin l b xs <+: xs := by
  cases xs with
  | nil => exact List.nil_prefix
  | cons x rest =>
    simp only [trim_cons]
    apply (List.prefix_cons_inj x).mpr
    split
    · exact go_prefix _ _ rest
    · exact List.nil_prefix

/-- The additional steps fit the remaining budget. -/
private theorem go_lines (n b : Nat) (xs : List UndoStep) :
    ((keepWithin.go n b xs).map UndoStep.lines).sum ≤ b := by
  induction n generalizing b xs with
  | zero => simp [keepWithin.go]
  | succ n ih =>
    cases xs with
    | nil => simp [keepWithin.go]
    | cons y ys =>
      simp only [keepWithin.go]
      split
      · simp only [List.map_cons, List.sum_cons]
        have := ih (b - y.lines) ys
        omega
      · simp

/-- The retained steps fit the line budget, or only the newest step remains. -/
theorem keepWithin_lines (l b : Nat) (x : UndoStep) (xs : List UndoStep) :
    ((keepWithin l b (x :: xs)).map UndoStep.lines).sum ≤ b ∨
      keepWithin l b (x :: xs) = [x] := by
  simp only [trim_cons]
  split
  · left
    simp only [List.map_cons, List.sum_cons]
    have := go_lines (l - 1) (b - x.lines) xs
    omega
  · exact Or.inr rfl

/-! ## Undo and redo -/

/-- An answer `some (x, y)` is `some (a, z)` for some `a` when `y = z`. -/
private theorem exists_some {α β : Type} (x : α) (y z : β) (h : y = z) :
    ∃ a, some (x, y) = some (a, z) := ⟨x, by rw [h]⟩

/-- Let `d` describe the edit, as `LineDiff.of` does (`IdeilProofs.Core.LineDiff.of_valid`). Then
an undo directly after `record` gives back exactly the buffer before the edit. -/
theorem undo_record (u : Undo) (before cur : Buffer) (d : Ideil.Core.LineDiff) (after : Pos)
    (h : Valid d before.lines cur.lines) :
    ∃ u', (u.record before d after).undo cur = some (u', before) := by
  obtain ⟨ys, hk⟩ := keepWithin_cons u.limit u.lineBudget
    { changes := [LineChange.back before.lines d], cursor := before.cursor,
      goalCol := before.goalCol, after } u.past
  simp only [Undo.record, Undo.undo, hk]
  apply exists_some
  simp only [UndoStep.restore, LineChange.applyAll, apply_back _ _ _ h]
  exact IdeilProofs.Support.buffer_ext _ _ rfl rfl rfl

/-- An edit that continues the open group joins the step of the group. Let `d` describe the edit
from `before` to `cur`. Then an undo directly after the edit gives back the buffer that the step
of the group gave back before the edit. That is the buffer before the first edit of the group.
This statement does not repeat what `continues` accepts (same kind, in the gap, adjacent). -/
theorem undo_recordGrouped (u u₀ : Undo) (before cur b₀ : Buffer) (d : Ideil.Core.LineDiff)
    (after : Pos) (kind : EditKind) (nowMs gapMs : Nat)
    (hc : Undo.continues u.group before.cur after kind nowMs gapMs = true)
    (hu : u.undo before = some (u₀, b₀)) (h : Valid d before.lines cur.lines) :
    ∃ u', (u.recordGrouped before d after kind nowMs gapMs).undo cur = some (u', b₀) := by
  unfold Undo.undo at hu
  split at hu
  · simp at hu
  · rename_i st rest hp
    simp only [Option.some.injEq, Prod.mk.injEq] at hu
    obtain ⟨-, rfl⟩ := hu
    simp only [Undo.recordGrouped, hc, ↓reduceIte, hp, keepWithin, Undo.undo]
    apply exists_some
    obtain ⟨h1, h2, h3, h4⟩ := h
    simp only [UndoStep.restore, Buffer.mk.injEq, and_true]
    split
    · rename_i c cs hcs
      rw [hcs]
      split
      · rename_i heq
        simp only [Bool.and_eq_true, beq_iff_eq] at heq
        obtain ⟨hp', hs'⟩ := heq
        simp only [LineChange.applyAll]
        rw [apply_congr c cur.lines before.lines (by omega) (by omega)
          (by rw [hp']; exact h3.symm) (by rw [hs']; exact h4.symm)]
      · simp only [LineChange.applyAll]
        rw [apply_back _ _ _ ⟨h1, h2, h3, h4⟩]
    · rename_i hcs
      simp only [hcs, LineChange.applyAll]
      exact apply_back _ _ _ ⟨h1, h2, h3, h4⟩

/-- A redo directly after an undo gives back the buffer that was current, with its cursor at some
position `p`. -/
theorem redo_undo (u u' : Undo) (cur b : Buffer) (h : u.undo cur = some (u', b)) :
    ∃ u'' p, u'.redo b = some (u'', cur.setCursor p) := by
  unfold Undo.undo at h
  split at h
  · simp at h
  · rename_i st rest heq
    simp only [Option.some.injEq, Prod.mk.injEq] at h
    obtain ⟨rfl, rfl⟩ := h
    simp only [keepWithin, Undo.redo]
    have := restore_reverse st cur (cur.setCursor st.after).cursor
      (cur.setCursor st.after).goalCol st.after
    have hb : (st.reverse cur (cur.setCursor st.after).cursor (cur.setCursor st.after).goalCol
        st.after).restore (st.restore cur) = cur.setCursor st.after := by
      simp only [UndoStep.restore, UndoStep.reverse] at this ⊢
      simp only [this, Buffer.setCursor]
      exact IdeilProofs.Support.buffer_ext _ _ rfl rfl rfl
    exact ⟨_, st.after, by rw [hb]⟩

/-- An undo directly after a redo gives back the buffer that was current before the redo. -/
theorem undo_redo (u u' : Undo) (cur b : Buffer) (h : u.redo cur = some (u', b)) :
    ∃ u'', u'.undo b = some (u'', cur) := by
  unfold Undo.redo at h
  split at h
  · simp at h
  · rename_i st rest heq
    simp only [Option.some.injEq, Prod.mk.injEq] at h
    obtain ⟨rfl, rfl⟩ := h
    simp only [keepWithin, Undo.undo]
    apply exists_some
    have := restore_reverse st cur cur.cursor cur.goalCol (st.restore cur).cur
    simp only [UndoStep.restore, UndoStep.reverse] at this ⊢
    simp only [this]
    exact IdeilProofs.Support.buffer_ext _ _ rfl rfl rfl

/-- After the history records an edit, there is nothing to redo. The history drops the steps that
were undone before the edit. -/
theorem redo_record (u : Undo) (before : Buffer) (d : Ideil.Core.LineDiff) (after : Pos)
    (cur : Buffer) : (u.record before d after).redo cur = none := by
  simp [Undo.record, Undo.redo]

/-- Undo does nothing (`none`) exactly when the history has no step to undo (`u.past = []`). -/
theorem undo_eq_none_iff (u : Undo) (cur : Buffer) : u.undo cur = none ↔ u.past = [] := by
  unfold Undo.undo
  split <;> simp_all

/-! ## The limit -/

/-- The property that the history is in its limit. That is, the steps to undo and the steps to redo
are at most `max limit 1` together. -/
def Bounded (u : Undo) : Prop := u.past.length + u.future.length ≤ max u.limit 1

/-- After `record`, the history is in its limit, for each history before it. -/
theorem bounded_record (u : Undo) (before : Buffer) (d : Ideil.Core.LineDiff) (after : Pos) :
    Bounded (u.record before d after) := by
  have := keepWithin_length_le u.limit u.lineBudget
    ({ changes := [LineChange.back before.lines d], cursor := before.cursor,
       goalCol := before.goalCol, after } :: u.past)
  simp only [Bounded, Undo.record, List.length_nil]
  omega

/-- If the history is in its limit, then a grouped edit keeps it in its limit. -/
theorem bounded_recordGrouped (u : Undo) (h : Bounded u) (before : Buffer)
    (d : Ideil.Core.LineDiff) (after : Pos) (kind : EditKind) (nowMs gapMs : Nat) :
    Bounded (u.recordGrouped before d after kind nowMs gapMs) := by
  unfold Undo.recordGrouped
  split
  · split
    · rename_i hp
      simp only [Bounded, hp] at h ⊢
      simp only [List.length_nil, Nat.add_zero]
      apply Nat.le_trans (keepWithin_prefix _ _ _).length_le
      simp only [List.length_cons] at h ⊢
      omega
    · exact bounded_record u before d after
  · exact bounded_record u before d after

/-- If the history is in its limit, then an undo keeps it in its limit. The undo moves one step
from the past to the future. -/
theorem bounded_undo (u u' : Undo) (cur b : Buffer) (h : Bounded u)
    (hu : u.undo cur = some (u', b)) : Bounded u' := by
  unfold Undo.undo at hu
  split at hu
  · simp at hu
  · rename_i st rest hp
    simp only [Option.some.injEq, Prod.mk.injEq] at hu
    obtain ⟨rfl, rfl⟩ := hu
    simp only [Bounded, hp, List.length_cons] at h ⊢
    have le (xs : List UndoStep) : (keepWithin u.limit u.lineBudget xs).length ≤ xs.length :=
      (keepWithin_prefix _ _ _).length_le
    apply Nat.le_trans (Nat.add_le_add (Nat.le_refl _) (le _))
    simp only [List.length_cons]
    omega

/-- If the history is in its limit, then a redo keeps it in its limit. The redo moves one step from
the future back to the past. -/
theorem bounded_redo (u u' : Undo) (cur b : Buffer) (h : Bounded u)
    (hu : u.redo cur = some (u', b)) : Bounded u' := by
  unfold Undo.redo at hu
  split at hu
  · simp at hu
  · rename_i st rest hf
    simp only [Option.some.injEq, Prod.mk.injEq] at hu
    obtain ⟨rfl, rfl⟩ := hu
    simp only [Bounded, hf, List.length_cons] at h ⊢
    have le (xs : List UndoStep) : (keepWithin u.limit u.lineBudget xs).length ≤ xs.length :=
      (keepWithin_prefix _ _ _).length_le
    apply Nat.le_trans (Nat.add_le_add (le _) (Nat.le_refl _))
    simp only [List.length_cons]
    omega

-- The statements are not vacuous: the default history is bounded; the diff the editor passes
-- describes the edit; an edit, its undo and the redo give the buffers back; and a keystroke right
-- after another continues its group.
example : Bounded ({} : Undo) := by unfold Bounded; decide
example : Valid (Ideil.Core.LineDiff.of #["a"] #["ab"]) #["a"] #["ab"] :=
  IdeilProofs.Core.LineDiff.of_valid _ _
example : Undo.continues (some (.typing, 0, ⟨0, 1⟩)) ⟨0, 1⟩ ⟨0, 2⟩ .typing 10 1000 = true := by
  decide
#guard
  let b0 := Buffer.ofString "a"
  let b1 := Buffer.ofString "ab"
  match (({} : Undo).record b0 (Ideil.Core.LineDiff.of b0.lines b1.lines) ⟨0, 2⟩).undo b1 with
  | some (u, x) => x.toString == "a" &&
      match u.redo x with
      | some (u', y) => y.toString == "ab" && (u'.undo y).map (·.2.toString) == some "a"
      | none => false
  | none => false

end IdeilProofs.Core.Undo
