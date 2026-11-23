/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.SaveCheck
import Ideil.UI.RunDisk

/-!
# A save never writes over a file it has not seen

Properties of `Ideil.Core.SaveStep.decide`, the decision `Ideil.Rt.IO.writeChecked` follows for
every save of a user's file (`Document.save`), and of `Ideil.UI.RunDisk.decide`, the disk check
every open tab goes through. Given what the tab recorded of its file at load or its last save and
what a look at the path found:

* a save writes only where it found nothing (an exclusive create) or where it found exactly the
  file the tab recorded (a replacement, checked again at the swap); a file found where the tab
  recorded none, or a file other than the recorded one, is a conflict, and anything that is not a
  regular file is refused;
* the answer to the conflict's question (Overwrite, Save As's Replace) replaces exactly the file
  the question named, and a file that changed once more is asked about again;
* the disk check never leaves a tab quiet about a regular file at its path that it did not record,
  except to say a notice it already said once.

That the writer's create is exclusive and its swap compares the file it moved aside with the
identity found here are the system's part (`O_EXCL`, `renamex_np`), checked by the unit tests
with a stand-in writer between the steps (`LeanTests/SafeSave.lean`), not proved here.

## Main statements

* `IdeilProofs.Core.SaveCheck.decide_writes_iff`: a save writes exactly when nothing is at the
  path or the recorded file is.
* `IdeilProofs.Core.SaveCheck.decide_replace`: a replacement names the file found, which is the
  recorded one.
* `IdeilProofs.Core.SaveCheck.decide_absent_file`: a file found where the tab recorded none is a
  conflict.
* `IdeilProofs.Core.SaveCheck.decide_ofFound`: after an answer, the same file is replaced and a
  changed one is a conflict again.
* `IdeilProofs.Core.SaveCheck.disk_keep_file`: the disk check keeps a tab quiet about a regular
  file only when it recorded that file, or already said its notice.
-/

namespace IdeilProofs.Core.SaveCheck

open Ideil.Core

/-- The stamp of a file matches exactly that file. -/
private theorem stamp_matches (id id' : FileId) : id.stamp.matches id' = true ↔ id' = id := by
  obtain ⟨a, b, c, m⟩ := id
  obtain ⟨a', b', c', m'⟩ := id'
  simp only [FileId.stamp, Stamp.matches, Option.all_some, Bool.and_eq_true, beq_iff_eq,
    FileId.mk.injEq, Prod.mk.injEq]
  constructor
  · rintro ⟨rfl, rfl, rfl, rfl⟩; exact ⟨rfl, rfl, rfl, rfl⟩
  · rintro ⟨rfl, rfl, rfl, rfl⟩; exact ⟨rfl, rfl, rfl, rfl⟩

/-- A save writes (creates or replaces) exactly when the path holds nothing, or holds the regular
file the tab recorded (`Stamp.matches`). -/
theorem decide_writes_iff (r : Recorded) (f : Found) :
    (SaveStep.decide r f).writes = true ↔
      f = .absent ∨ ∃ s id, r = .file s ∧ f = .file id ∧ s.matches id = true := by
  cases r with
  | absent => cases f <;> simp [SaveStep.decide, SaveStep.writes]
  | file s =>
    cases f with
    | absent => simp [SaveStep.decide, SaveStep.writes]
    | other id => simp [SaveStep.decide, SaveStep.writes]
    | file id => by_cases h : s.matches id = true <;> simp [SaveStep.decide, SaveStep.writes, h]

/-- A save creates the file only where it found nothing. -/
theorem decide_create_iff (r : Recorded) (f : Found) :
    SaveStep.decide r f = .create ↔ f = .absent := by
  cases r with
  | absent => cases f <;> simp [SaveStep.decide]
  | file s =>
    cases f with
    | absent => simp [SaveStep.decide]
    | other id => simp [SaveStep.decide]
    | file id => by_cases h : s.matches id = true <;> simp [SaveStep.decide, h]

/-- A replacement replaces the file the look found, and that file is the one the tab recorded. -/
theorem decide_replace {r : Recorded} {f : Found} {id : FileId}
    (h : SaveStep.decide r f = .replace id) :
    f = .file id ∧ ∃ s, r = .file s ∧ s.matches id = true := by
  cases r with
  | absent => cases f <;> simp [SaveStep.decide] at h
  | file s =>
    cases f with
    | absent => simp [SaveStep.decide] at h
    | other id => simp [SaveStep.decide] at h
    | file id' =>
      by_cases hm : s.matches id' = true
      · simp only [SaveStep.decide, hm, ↓reduceIte, SaveStep.replace.injEq] at h
        subst h
        exact ⟨rfl, s, rfl, hm⟩
      · simp [SaveStep.decide, hm] at h

/-- A regular file found where the tab recorded none (a file that appeared at a missing path, a
Save As target that is taken) is a conflict: it is not written. -/
theorem decide_absent_file (id : FileId) : SaveStep.decide .absent (.file id) = .conflict := rfl

/-- Something that is not a regular file is never written. -/
theorem decide_other (r : Recorded) (id : FileId) : SaveStep.decide r (.other id) = .refuse := by
  cases r <;> rfl

/-- The answer to a conflict records the file it found (`Recorded.ofFound`): a save then replaces
that file when it is still there, and is a conflict again when another file is there. -/
theorem decide_ofFound (id id' : FileId) :
    SaveStep.decide (Recorded.ofFound (.file id)) (.file id') =
      if id' = id then .replace id else .conflict := by
  by_cases h : id' = id
  · subst h
    simp [Recorded.ofFound, SaveStep.decide, (stamp_matches id' id').2 rfl]
  · have hm : id.stamp.matches id' = false := by
      cases hc : id.stamp.matches id' with
      | false => rfl
      | true => exact absurd ((stamp_matches id id').1 hc) h
    simp [Recorded.ofFound, SaveStep.decide, hm, h]

/-- The disk check (`RunDisk.decide`) keeps a text tab that has a file quiet about a regular file
`id` at its path only when the tab recorded that file, or the tab has unsaved changes and its
notice for this change was already said (`diskNoticed`). -/
theorem disk_keep_file (d : Ideil.UI.EditorDoc) (id : FileId)
    (h : Ideil.UI.RunDisk.decide d (.file id) = .keep) :
    (d.kind != .text) = true ∨ d.isUntitled = true ∨ d.doc.loadError.isSome = true ∨
      (∃ s, d.doc.recorded = .file s ∧ s.matches id = true) ∨
      (d.doc.dirty = true ∧ d.diskNoticed = some id.mtime) := by
  unfold Ideil.UI.RunDisk.decide at h
  split at h
  · rename_i hc
    simp only [Bool.or_eq_true] at hc
    rcases hc with (hc | hc) | hc
    · exact Or.inl hc
    · exact Or.inr (Or.inl hc)
    · exact Or.inr (Or.inr (Or.inl hc))
  · right; right; right
    have tail : d.doc.dirty = true → (if (d.diskNoticed == some id.mtime) = true then
        Ideil.UI.DiskAction.keep else .notice) = .keep →
        d.doc.dirty = true ∧ d.diskNoticed = some id.mtime := by
      intro hd hk
      by_cases hn : (d.diskNoticed == some id.mtime) = true
      · exact ⟨hd, by simpa using hn⟩
      · simp [hn] at hk
    revert h
    cases hr : d.doc.recorded with
    | absent =>
      intro h
      simp only [Bool.false_eq_true, ↓reduceIte] at h
      by_cases hd : d.doc.dirty = true
      · simp only [hd, ↓reduceIte] at h
        exact Or.inr (tail hd h)
      · simp [hd] at h
    | file s =>
      intro h
      simp only [Bool.false_eq_true, ↓reduceIte] at h
      by_cases hm : s.matches id = true
      · exact Or.inl ⟨s, rfl, hm⟩
      · simp only [hm, Bool.false_eq_true, ↓reduceIte] at h
        by_cases hd : d.doc.dirty = true
        · simp only [hd, ↓reduceIte] at h
          exact Or.inr (tail hd h)
        · simp [hd] at h

/-- The hypotheses of `decide_replace` can be met: the recorded file, found unchanged. -/
example : SaveStep.decide (.file { mtime := (5, 0), node := some (1, 2, 3) })
    (.file { dev := 1, ino := 2, size := 3, mtime := (5, 0) }) =
      .replace { dev := 1, ino := 2, size := 3, mtime := (5, 0) } := by decide

/-- The hypothesis of `disk_keep_file` can be met: a clean tab that recorded the file found. -/
example : Ideil.UI.RunDisk.decide
    { doc := { path := "/w/a.lean", existed := true, mtime := some (5, 0) } }
    (.file { dev := 1, ino := 2, size := 3, mtime := (5, 0) }) = .keep := by rfl

end IdeilProofs.Core.SaveCheck
