/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Undo

/-!
# The undo history

Properties of `Ideil.Core.Undo`: an undo right after an edit gives back the buffer before it, a
redo right after an undo gives back the buffer that was current, and the history never holds more
snapshots than its limit allows.

## Main statements

* `IdeilProofs.Core.Undo.undo_record`: undo after `record` returns the recorded buffer.
* `IdeilProofs.Core.Undo.redo_undo`: redo after undo returns the buffer that was current.
* `IdeilProofs.Core.Undo.keepWithin_length`: the trimmed history has at most `max limit 1`
  entries.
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
    simp at h
    obtain ⟨rfl, rfl⟩ := h
    simp [Undo.redo]
    exact ⟨after, rfl⟩

/-- The trimming loop keeps at most as many snapshots as its count allows. -/
theorem keepWithin_go_length (n b : Nat) (xs : List (Buffer × Pos)) :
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
theorem keepWithin_length (l b : Nat) (xs : List (Buffer × Pos)) :
    (keepWithin l b xs).length ≤ max l 1 := by
  cases xs with
  | nil => simp [keepWithin]
  | cons x rest =>
    simp only [keepWithin, List.length_cons]
    have := keepWithin_go_length (l - 1) (b - min b x.1.lineCount) rest
    omega

end IdeilProofs.Core.Undo
