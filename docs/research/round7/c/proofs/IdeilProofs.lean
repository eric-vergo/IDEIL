/-
Proof spike (agent C, round 7). Each theorem is about the definition the app runs, imported from
IDEiL's library unchanged. Timings and what each needed: `docs/research/round7/PROVABLE-PROPERTIES.md`.
-/
import Ideil.Core.Undo
import Ideil.Project.Serve

namespace IdeilProofs

open Ideil.Core

/-! ## Undo -/

/-- `keepWithin` always keeps the newest snapshot. -/
theorem keepWithin_cons (l b : Nat) (x : Buffer × Pos) (xs : List (Buffer × Pos)) :
    ∃ ys, keepWithin l b (x :: xs) = x :: ys :=
  ⟨_, rfl⟩

/-- Undo right after `record` gives back exactly the buffer recorded. -/
theorem undo_record (u : Undo) (before cur : Buffer) (after : Pos) :
    ∃ u', (u.record before after).undo cur = some (u', before) := by
  obtain ⟨ys, h⟩ := keepWithin_cons u.limit u.lineBudget (before, after) u.past
  simp [Undo.record, Undo.undo, h]

/-- Redo right after an undo gives back the buffer that was current (cursor where the edit left
it). -/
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

/-- The history never holds more than `max limit 1` snapshots. -/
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

theorem keepWithin_length (l b : Nat) (xs : List (Buffer × Pos)) :
    (keepWithin l b xs).length ≤ max l 1 := by
  cases xs with
  | nil => simp [keepWithin]
  | cons x rest =>
    simp only [keepWithin, List.length_cons]
    have := keepWithin_go_length (l - 1) (b - min b x.1.lineCount) rest
    omega

/-! ## Buffer -/

/-- A clamped position is on a line of the buffer (given the buffer's invariant). -/
theorem clamp_line_lt (b : Buffer) (p : Pos) (h : b.lines.size ≥ 1) :
    (b.clamp p).line < b.lineCount := by
  simp only [Buffer.clamp, Buffer.lineCount]
  omega

/-- Clamping twice is clamping once. -/
theorem clamp_clamp (b : Buffer) (p : Pos) (h : b.lines.size ≥ 1) :
    b.clamp (b.clamp p) = b.clamp p := by
  simp only [Buffer.clamp, Buffer.lineCount]
  have : min (min p.line (b.lines.size - 1)) (b.lines.size - 1) = min p.line (b.lines.size - 1) :=
    by omega
  simp only [this]
  congr 1
  omega

/-! ## The static server -/

open Ideil.Project.Serve in
/-- The server's path resolution never yields a `..` segment: whatever the request target, a
resolved file or directory has none. (The server's other half, that the file it then opens is
inside its root, is not provable here: `respond` follows symbolic links on disk.) -/
theorem resolvePath_no_dotdot (t : String) (segs : List String) (dirSlash : Bool)
    (h : resolvePath t = .file segs ∨ resolvePath t = .dir segs dirSlash) : ".." ∉ segs := by
  simp only [resolvePath] at h
  split at h
  · simp at h
  · split at h
    · simp at h
    · rename_i p _
      split at h
      · simp at h
      · rename_i hno
        simp only [Bool.or_eq_true, not_or] at hno
        have hany := hno.1.1
        simp only [List.any_eq_true, beq_iff_eq, not_exists, not_and] at hany
        intro hmem
        split at h <;> rcases h with h | h <;> simp at h <;>
          (first | (obtain ⟨rfl, -⟩ := h) | subst h) <;>
          exact hany ".." (by simpa using hmem) rfl

end IdeilProofs
