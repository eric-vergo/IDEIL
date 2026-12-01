/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Undo
import IdeilProofs.Core.LineDiff
import IdeilProofs.Support

/-!
# The undo history

Properties of `Ideil.Core.Undo`, the history of changes: an undo right after an edit gives back the
buffer before it, a redo right after an undo gives back the buffer that was current and an undo
right after a redo the buffer that was current before it; an edit that continues the open group
leaves the group one step, which an undo takes back to the buffer before the group's first edit;
an edit clears what could be redone; and the history never holds more steps than its limit allows,
across any sequence of edits, undos and redos.

An edit is recorded with the lines it kept at both ends (`LineDiff`); the editor passes
`LineDiff.of` of the lines before and after the edit, which describes the edit
(`IdeilProofs.Core.LineDiff.of_valid`), so the hypotheses below hold for every edit it records.

## Main statements

* `IdeilProofs.Core.Undo.apply_inverse`, `apply_back`: a change and its inverse cancel; the change
  recorded for an edit takes the lines after it back to the lines before it.
* `IdeilProofs.Core.Undo.undo_record`: undo after `record` returns the buffer before the edit.
* `IdeilProofs.Core.Undo.undo_recordGrouped`: undo after an edit that continues the group returns
  the buffer before the group's first edit.
* `IdeilProofs.Core.Undo.redo_undo`: redo after undo returns the buffer that was current.
* `IdeilProofs.Core.Undo.undo_redo`: undo after redo returns the buffer that was current.
* `IdeilProofs.Core.Undo.redo_record`: after an edit there is nothing to redo.
* `IdeilProofs.Core.Undo.undo_eq_none_iff`: undo does nothing exactly when there is no step.
* `IdeilProofs.Core.Undo.keepWithin_prefix`: trimming keeps the newest steps, in order.
* `IdeilProofs.Core.Undo.keepWithin_length_le`: the trimmed history has at most `max limit 1`
  steps.
* `IdeilProofs.Core.Undo.bounded_record`, `bounded_recordGrouped`, `bounded_undo`,
  `bounded_redo`: the steps to undo and to redo number at most `max limit 1` together.
-/

namespace IdeilProofs.Core.Undo

open Ideil.Core
open IdeilProofs.Core.LineDiff (Valid)

/-! ## Changes -/

/-- An array is its lines `[0, p)`, `[p, size - s)` and `[size - s, size)`. -/
theorem extract_three (a : Array String) (p s : Nat) (h : p + s ≤ a.size) :
    a.extract 0 p ++ a.extract p (a.size - s) ++ a.extract (a.size - s) a.size = a := by
  apply Array.ext
  · simp; omega
  · intro i h1 h2
    simp only [Array.size_append, Array.size_extract] at h1
    simp only [Array.getElem_append, Array.size_append, Array.size_extract, Array.getElem_extract]
    repeat' split
    all_goals (congr 1; omega)

/-- A change made: the kept lines at both ends of `ls`, `mid` between, also when the definition
sets the one line in place. -/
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

/-- A change's inverse, made on the lines the change gave, gives back the lines it was made on. -/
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

/-- The change recorded for an edit (`LineChange.back`), made on the lines after it, gives back
the lines before it, when `d` describes the edit. -/
theorem apply_back (old new : Array String) (d : Ideil.Core.LineDiff) (h : Valid d old new) :
    (LineChange.back old d).apply new = old := by
  obtain ⟨h1, h2, h3, h4⟩ := h
  simp only [LineChange.back, apply_eq, LineChange.kept,
    show min d.pre new.size = d.pre by omega, show min d.suf (new.size - d.pre) = d.suf by omega]
  rw [← h3, ← h4]
  exact extract_three old d.pre d.suf h1

/-- A change gives the same lines on two arrays that agree on the lines it keeps. -/
theorem apply_congr (c : LineChange) (a b : Array String) (hpa : c.pre + c.suf ≤ a.size)
    (hpb : c.pre + c.suf ≤ b.size) (h3 : a.extract 0 c.pre = b.extract 0 c.pre)
    (h4 : a.extract (a.size - c.suf) a.size = b.extract (b.size - c.suf) b.size) :
    c.apply a = c.apply b := by
  simp only [apply_eq, LineChange.kept, show min c.pre a.size = c.pre by omega,
    show min c.suf (a.size - c.pre) = c.suf by omega, show min c.pre b.size = c.pre by omega,
    show min c.suf (b.size - c.pre) = c.suf by omega, h3, h4]

/-- The inverses of changes made in order, made in their order, give back the lines the first
change was made on (and then the changes in `acc`). -/
theorem applyAll_invertAll (cs : List LineChange) (ls : Array String) (acc : List LineChange) :
    LineChange.applyAll (LineChange.invertAll cs ls acc) (LineChange.applyAll cs ls) =
      LineChange.applyAll acc ls := by
  induction cs generalizing ls acc with
  | nil => rfl
  | cons c cs ih =>
    simp only [LineChange.invertAll, LineChange.applyAll]
    rw [ih, LineChange.applyAll, apply_inverse]

/-- A step and its reverse cancel: the reverse, made on the buffer the step gave back, gives back
the lines it was made on. -/
theorem restore_reverse (st : UndoStep) (cur : Buffer) (p : Pos) (g : Nat) (a : Pos) :
    ((st.reverse cur p g a).restore (st.restore cur)).lines = cur.lines := by
  simp only [UndoStep.reverse, UndoStep.restore]
  exact applyAll_invertAll st.changes cur.lines []

/-! ## Trimming -/

/-- `keepWithin` always keeps the newest step. -/
theorem keepWithin_cons (l b : Nat) (x : UndoStep) (xs : List UndoStep) :
    ∃ ys, keepWithin l b (x :: xs) = x :: ys :=
  ⟨_, rfl⟩

/-- The trimming loop keeps at most as many steps as its count allows. -/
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

/-- The history never holds more than `max limit 1` steps, whatever the line budget. -/
theorem keepWithin_length_le (l b : Nat) (xs : List UndoStep) :
    (keepWithin l b xs).length ≤ max l 1 := by
  cases xs with
  | nil => simp [keepWithin]
  | cons x rest =>
    simp only [keepWithin, List.length_cons]
    have := keepWithin_go_length_le (l - 1) (b - min b x.lines) rest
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

/-- Trimming keeps a prefix of the history: the newest steps, in their order; it never reorders
or invents one. -/
theorem keepWithin_prefix (l b : Nat) (xs : List UndoStep) : keepWithin l b xs <+: xs := by
  cases xs with
  | nil => exact List.nil_prefix
  | cons x rest =>
    simp only [keepWithin]
    exact List.prefix_cons_inj x |>.mpr (go_prefix _ _ rest)

/-! ## Undo and redo -/

/-- An answer `some (x, y)` is `some (a, z)` for some `a` when `y = z`. -/
private theorem exists_some {α β : Type} (x : α) (y z : β) (h : y = z) :
    ∃ a, some (x, y) = some (a, z) := ⟨x, by rw [h]⟩

/-- Undo right after `record` gives back exactly the buffer before the edit, when `d` describes
the edit (as `LineDiff.of` does: `IdeilProofs.Core.LineDiff.of_valid`). -/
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

/-- An edit that continues the open group joins the group's step: an undo right after it gives
back the buffer the group's step gave back before it (the buffer before the group's first edit),
when `d` describes the edit from `before` to `cur`. What `continues` accepts (same kind, within
the gap, adjacent) is not restated here. -/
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
    simp only [Undo.recordGrouped, hc, ↓reduceIte, hp, Undo.undo]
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

/-- Redo right after an undo gives back the buffer that was current, with the cursor where the
edit had left it. -/
theorem redo_undo (u u' : Undo) (cur b : Buffer) (h : u.undo cur = some (u', b)) :
    ∃ u'' p, u'.redo b = some (u'', cur.setCursor p) := by
  unfold Undo.undo at h
  split at h
  · simp at h
  · rename_i st rest heq
    simp only [Option.some.injEq, Prod.mk.injEq] at h
    obtain ⟨rfl, rfl⟩ := h
    simp only [Undo.redo]
    have := restore_reverse st cur (cur.setCursor st.after).cursor
      (cur.setCursor st.after).goalCol st.after
    have hb : (st.reverse cur (cur.setCursor st.after).cursor (cur.setCursor st.after).goalCol
        st.after).restore (st.restore cur) = cur.setCursor st.after := by
      simp only [UndoStep.restore, UndoStep.reverse] at this ⊢
      simp only [this, Buffer.setCursor]
      exact IdeilProofs.Support.buffer_ext _ _ rfl rfl rfl
    exact ⟨_, st.after, by rw [hb]⟩

/-- Undo right after a redo gives back the buffer that was current before the redo. -/
theorem undo_redo (u u' : Undo) (cur b : Buffer) (h : u.redo cur = some (u', b)) :
    ∃ u'', u'.undo b = some (u'', cur) := by
  unfold Undo.redo at h
  split at h
  · simp at h
  · rename_i st rest heq
    simp only [Option.some.injEq, Prod.mk.injEq] at h
    obtain ⟨rfl, rfl⟩ := h
    simp only [Undo.undo]
    apply exists_some
    have := restore_reverse st cur cur.cursor cur.goalCol (st.restore cur).cur
    simp only [UndoStep.restore, UndoStep.reverse] at this ⊢
    simp only [this]
    exact IdeilProofs.Support.buffer_ext _ _ rfl rfl rfl

/-- After an edit is recorded there is nothing to redo: the steps undone before it are dropped. -/
theorem redo_record (u : Undo) (before : Buffer) (d : Ideil.Core.LineDiff) (after : Pos)
    (cur : Buffer) : (u.record before d after).redo cur = none := by
  simp [Undo.record, Undo.redo]

/-- Undo does nothing (`none`) exactly when the history holds no step. -/
theorem undo_eq_none_iff (u : Undo) (cur : Buffer) : u.undo cur = none ↔ u.past = [] := by
  unfold Undo.undo
  split <;> simp_all

/-! ## The limit -/

/-- The history is within its limit: the steps to undo and the steps to redo number at most
`max limit 1` together. -/
def Bounded (u : Undo) : Prop := u.past.length + u.future.length ≤ max u.limit 1

/-- After `record` the history is within its limit, whatever it held before. -/
theorem bounded_record (u : Undo) (before : Buffer) (d : Ideil.Core.LineDiff) (after : Pos) :
    Bounded (u.record before d after) := by
  have := keepWithin_length_le u.limit u.lineBudget
    ({ changes := [LineChange.back before.lines d], cursor := before.cursor,
       goalCol := before.goalCol, after } :: u.past)
  simp only [Bounded, Undo.record, List.length_nil]
  omega

/-- A grouped edit keeps the history within its limit. -/
theorem bounded_recordGrouped (u : Undo) (h : Bounded u) (before : Buffer)
    (d : Ideil.Core.LineDiff) (after : Pos) (kind : EditKind) (nowMs gapMs : Nat) :
    Bounded (u.recordGrouped before d after kind nowMs gapMs) := by
  unfold Undo.recordGrouped
  split
  · split
    · rename_i hp
      simp only [Bounded, hp] at h ⊢
      simp only [List.length_cons, List.length_nil] at h ⊢
      omega
    · exact bounded_record u before d after
  · exact bounded_record u before d after

/-- An undo keeps the history within its limit: one step moves from the past to the future. -/
theorem bounded_undo (u u' : Undo) (cur b : Buffer) (h : Bounded u)
    (hu : u.undo cur = some (u', b)) : Bounded u' := by
  unfold Undo.undo at hu
  split at hu
  · simp at hu
  · rename_i st rest hp
    simp only [Option.some.injEq, Prod.mk.injEq] at hu
    obtain ⟨rfl, rfl⟩ := hu
    simp only [Bounded, hp, List.length_cons] at h ⊢
    omega

/-- A redo keeps the history within its limit: one step moves from the future back to the past. -/
theorem bounded_redo (u u' : Undo) (cur b : Buffer) (h : Bounded u)
    (hu : u.redo cur = some (u', b)) : Bounded u' := by
  unfold Undo.redo at hu
  split at hu
  · simp at hu
  · rename_i st rest hf
    simp only [Option.some.injEq, Prod.mk.injEq] at hu
    obtain ⟨rfl, rfl⟩ := hu
    simp only [Bounded, hf, List.length_cons] at h ⊢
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
