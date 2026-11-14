/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Undo

/-!
# The undo history

Properties of `Ideil.Core.Undo`: an undo right after an edit gives back the buffer before it, a
redo right after an undo gives back the buffer that was current and an undo right after a redo the
buffer that was current before it; an edit clears what could be redone; a group of edits keeps the
snapshot taken before its first edit; and the history never holds more snapshots than its limit
allows, across any sequence of edits, undos and redos.

## Main statements

* `IdeilProofs.Core.Undo.undo_record`: undo after `record` returns the recorded buffer.
* `IdeilProofs.Core.Undo.redo_undo`: redo after undo returns the buffer that was current.
* `IdeilProofs.Core.Undo.undo_redo`: undo after redo returns the buffer that was current.
* `IdeilProofs.Core.Undo.redo_record`: after an edit there is nothing to redo.
* `IdeilProofs.Core.Undo.undo_eq_none_iff`: undo does nothing exactly when there is no snapshot.
* `IdeilProofs.Core.Undo.keepWithin_prefix`: trimming keeps the newest snapshots, in order.
* `IdeilProofs.Core.Undo.keepWithin_length_le`: the trimmed history has at most `max limit 1`
  entries.
* `IdeilProofs.Core.Undo.recordGrouped_past`: an edit that continues the open group keeps the
  group's first snapshot.
* `IdeilProofs.Core.Undo.bounded_record`, `bounded_recordGrouped`, `bounded_undo`,
  `bounded_redo`: the snapshots to undo and to redo number at most `max limit 1` together.
-/

namespace IdeilProofs.Core.Undo

open Ideil.Core

/-- `keepWithin` always keeps the newest snapshot. -/
theorem keepWithin_cons (l b : Nat) (x : Buffer × Pos) (xs : List (Buffer × Pos)) :
    ∃ ys, keepWithin l b (x :: xs) = x :: ys :=
  ⟨_, rfl⟩

/-- Undo right after `record` gives back exactly the buffer recorded. -/
theorem undo_record (u : Undo) (before cur : Buffer) (after : Pos) :
    ∃ u', (u.record before after).undo cur = some (u', before) := by
  obtain ⟨ys, h⟩ := keepWithin_cons u.limit u.lineBudget (before, after) u.past
  simp [Undo.record, Undo.undo, h]

/-- Redo right after an undo gives back the buffer that was current, with the cursor where the
edit had left it. -/
theorem redo_undo (u u' : Undo) (cur b : Buffer) (h : u.undo cur = some (u', b)) :
    ∃ u'' p, u'.redo b = some (u'', cur.setCursor p) := by
  unfold Undo.undo at h
  split at h
  · simp at h
  · rename_i b0 after rest heq
    simp only [Option.some.injEq, Prod.mk.injEq] at h
    obtain ⟨rfl, rfl⟩ := h
    simp only [Undo.redo, Option.some.injEq, Prod.mk.injEq, exists_and_left, exists_and_right,
      exists_eq', true_and]
    exact ⟨after, rfl⟩

/-- The trimming loop keeps at most as many snapshots as its count allows. -/
theorem keepWithin_go_length_le (n b : Nat) (xs : List (Buffer × Pos)) :
    (keepWithin.go n b xs).length ≤ n := by
  induction n generalizing b xs with
  | zero => simp [keepWithin.go]
  | succ n ih =>
    cases xs with
    | nil => simp [keepWithin.go]
    | cons y ys =>
      simp only [keepWithin.go]
      split
      · simp only [List.length_cons]; have := ih (b - y.1.lineCount) ys; omega
      · simp

/-- The history never holds more than `max limit 1` snapshots, whatever the line budget. -/
theorem keepWithin_length_le (l b : Nat) (xs : List (Buffer × Pos)) :
    (keepWithin l b xs).length ≤ max l 1 := by
  cases xs with
  | nil => simp [keepWithin]
  | cons x rest =>
    simp only [keepWithin, List.length_cons]
    have := keepWithin_go_length_le (l - 1) (b - min b x.1.lineCount) rest
    omega

/-- Undo right after a redo gives back the buffer that was current before the redo. -/
theorem undo_redo (u u' : Undo) (cur b : Buffer) (h : u.redo cur = some (u', b)) :
    ∃ u'', u'.undo b = some (u'', cur) := by
  unfold Undo.redo at h
  split at h
  · simp at h
  · simp only [Option.some.injEq, Prod.mk.injEq] at h
    obtain ⟨rfl, rfl⟩ := h
    simp [Undo.undo]

/-- After an edit is recorded there is nothing to redo: the snapshots undone before it are
dropped. -/
theorem redo_record (u : Undo) (before : Buffer) (after : Pos) (cur : Buffer) :
    (u.record before after).redo cur = none := by
  simp [Undo.record, Undo.redo]

/-- Undo does nothing (`none`) exactly when the history holds no snapshot. -/
theorem undo_eq_none_iff (u : Undo) (cur : Buffer) : u.undo cur = none ↔ u.past = [] := by
  unfold Undo.undo
  split <;> simp_all

/-- The trimming loop keeps a prefix of what it is given. -/
private theorem go_prefix (n b : Nat) (xs : List (Buffer × Pos)) : keepWithin.go n b xs <+: xs := by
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

/-- Trimming keeps a prefix of the history: the newest snapshots, in their order; it never
reorders or invents one. -/
theorem keepWithin_prefix (l b : Nat) (xs : List (Buffer × Pos)) : keepWithin l b xs <+: xs := by
  cases xs with
  | nil => exact List.nil_prefix
  | cons x rest =>
    simp only [keepWithin]
    exact List.prefix_cons_inj x |>.mpr (go_prefix _ _ rest)

/-- An edit that continues the open group (`Undo.continues`) records no snapshot of its own: the
snapshot taken before the group's first edit stays the newest, and only the cursor a redo will put
back moves to after this edit. What `continues` accepts (same kind, within the gap, adjacent) is
not restated here. -/
theorem recordGrouped_past (u : Undo) (before : Buffer) (after : Pos) (kind : EditKind)
    (nowMs gapMs : Nat) (b0 : Buffer) (a0 : Pos) (rest : List (Buffer × Pos))
    (hc : Undo.continues u.group before.cur after kind nowMs gapMs = true)
    (hp : u.past = (b0, a0) :: rest) :
    (u.recordGrouped before after kind nowMs gapMs).past = (b0, after) :: rest := by
  simp [Undo.recordGrouped, hc, hp]

/-- The history is within its limit: the snapshots to undo and the snapshots to redo number at
most `max limit 1` together. -/
def Bounded (u : Undo) : Prop := u.past.length + u.future.length ≤ max u.limit 1

/-- After `record` the history is within its limit, whatever it held before. -/
theorem bounded_record (u : Undo) (before : Buffer) (after : Pos) :
    Bounded (u.record before after) := by
  have := keepWithin_length_le u.limit u.lineBudget ((before, after) :: u.past)
  simp only [Bounded, Undo.record, List.length_nil]
  omega

/-- A grouped edit keeps the history within its limit. -/
theorem bounded_recordGrouped (u : Undo) (h : Bounded u) (before : Buffer) (after : Pos)
    (kind : EditKind) (nowMs gapMs : Nat) :
    Bounded (u.recordGrouped before after kind nowMs gapMs) := by
  unfold Undo.recordGrouped
  split
  · split
    · rename_i hp
      simp only [Bounded, hp] at h ⊢
      simp only [List.length_cons, List.length_nil] at h ⊢
      omega
    · exact bounded_record u before after
  · exact bounded_record u before after

/-- An undo keeps the history within its limit: one snapshot moves from the past to the
future. -/
theorem bounded_undo (u u' : Undo) (cur b : Buffer) (h : Bounded u)
    (hu : u.undo cur = some (u', b)) : Bounded u' := by
  unfold Undo.undo at hu
  split at hu
  · simp at hu
  · rename_i b0 a0 rest hp
    simp only [Option.some.injEq, Prod.mk.injEq] at hu
    obtain ⟨rfl, rfl⟩ := hu
    simp only [Bounded, hp, List.length_cons] at h ⊢
    omega

/-- A redo keeps the history within its limit: one snapshot moves from the future back to the
past. -/
theorem bounded_redo (u u' : Undo) (cur b : Buffer) (h : Bounded u)
    (hu : u.redo cur = some (u', b)) : Bounded u' := by
  unfold Undo.redo at hu
  split at hu
  · simp at hu
  · rename_i b0 rest hf
    simp only [Option.some.injEq, Prod.mk.injEq] at hu
    obtain ⟨rfl, rfl⟩ := hu
    simp only [Bounded, hf, List.length_cons] at h ⊢
    omega

-- The statements are not vacuous: the default history is bounded; an edit, its undo and the
-- redo give the buffers back; and a keystroke right after another continues its group.
example : Bounded ({} : Undo) := by unfold Bounded; decide
example : Undo.continues (some (.typing, 0, ⟨0, 1⟩)) ⟨0, 1⟩ ⟨0, 2⟩ .typing 10 1000 = true := by
  decide
#guard
  let b0 := Buffer.ofString "a"
  let b1 := Buffer.ofString "ab"
  match (({} : Undo).record b0 ⟨0, 2⟩).undo b1 with
  | some (u, x) => x.toString == "a" &&
      match u.redo x with
      | some (u', y) => y.toString == "ab" && (u'.undo y).map (·.2.toString) == some "a"
      | none => false
  | none => false

end IdeilProofs.Core.Undo
