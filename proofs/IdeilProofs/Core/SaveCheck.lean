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

/-- A save writes (creates or replaces) exactly when the path holds nothing, or holds the regular
file the tab recorded (`Stamp.matches`). -/
theorem decide_writes_iff (r : Recorded) (f : Found) :
    (SaveStep.decide r f).writes = true ↔
      f = .absent ∨ ∃ s id, r = .file s ∧ f = .file id ∧ s.matches id = true := by
  sorry

/-- A save creates the file only where it found nothing. -/
theorem decide_create_iff (r : Recorded) (f : Found) :
    SaveStep.decide r f = .create ↔ f = .absent := by
  sorry

/-- A replacement replaces the file the look found, and that file is the one the tab recorded. -/
theorem decide_replace {r : Recorded} {f : Found} {id : FileId}
    (h : SaveStep.decide r f = .replace id) :
    f = .file id ∧ ∃ s, r = .file s ∧ s.matches id = true := by
  sorry

/-- A regular file found where the tab recorded none (a file that appeared at a missing path, a
Save As target that is taken) is a conflict: it is not written. -/
theorem decide_absent_file (id : FileId) : SaveStep.decide .absent (.file id) = .conflict := by
  sorry

/-- Something that is not a regular file is never written. -/
theorem decide_other (r : Recorded) (id : FileId) : SaveStep.decide r (.other id) = .refuse := by
  sorry

/-- The answer to a conflict records the file it found (`Recorded.ofFound`): a save then replaces
that file when it is still there, and is a conflict again when another file is there. -/
theorem decide_ofFound (id id' : FileId) :
    SaveStep.decide (Recorded.ofFound (.file id)) (.file id') =
      if id' = id then .replace id else .conflict := by
  sorry

/-- The disk check (`RunDisk.decide`) keeps a text tab that has a file quiet about a regular file
`id` at its path only when the tab recorded that file, or the tab has unsaved changes and its
notice for this change was already said (`diskNoticed`). -/
theorem disk_keep_file (d : Ideil.UI.EditorDoc) (id : FileId)
    (h : Ideil.UI.RunDisk.decide d (.file id) = .keep) :
    d.kind ≠ .text ∨ d.isUntitled = true ∨ d.doc.loadError.isSome = true ∨
      (∃ s, d.doc.recorded = .file s ∧ s.matches id = true) ∨
      (d.doc.dirty = true ∧ d.diskNoticed = some id.mtime) := by
  sorry

/-- The hypotheses of `decide_replace` can be met: the recorded file, found unchanged. -/
example : SaveStep.decide (.file { mtime := (5, 0), node := some (1, 2, 3) })
    (.file { dev := 1, ino := 2, size := 3, mtime := (5, 0) }) =
      .replace { dev := 1, ino := 2, size := 3, mtime := (5, 0) } := by decide

/-- The hypothesis of `disk_keep_file` can be met: a clean tab that recorded the file found. -/
example : Ideil.UI.RunDisk.decide
    { doc := { path := "/w/a.lean", existed := true, mtime := some (5, 0) } }
    (.file { dev := 1, ino := 2, size := 3, mtime := (5, 0) }) = .keep := by decide

end IdeilProofs.Core.SaveCheck
