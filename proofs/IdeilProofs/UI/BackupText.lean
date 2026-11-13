/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.BackupText

/-!
# Reading recovery copies back

Properties of `Ideil.UI.Backup.decode`, which reads a recovery copy from the disk: a copy is
untrusted input (damaged by a crash, edited or planted), and whatever its bytes, a copy that is
read back satisfies `Backup.valid`: a file copy names an absolute, normalised path without control
characters, an untitled one a single tab name, the root is empty or such a path, the group is 0 or
1, and the text is at most `maxTextBytes` bytes.

## Main statements

* `IdeilProofs.UI.BackupText.decode_valid`: every copy `decode` accepts is `valid`.
-/

namespace IdeilProofs.UI.BackupText

open Ideil.UI

/-- A string decoded from bytes has as many bytes. -/
private theorem size_of_fromUTF8 (b : ByteArray) (s : String) (h : String.fromUTF8? b = some s) :
    s.utf8ByteSize = b.size := by
  unfold String.fromUTF8? at h
  split at h
  · simp only [Option.some.injEq] at h; subst h; rfl
  · simp at h

/-- Whatever the bytes, a copy that `decode` accepts is `valid`: the restore never sees a
relative or unnormalised path, a path with a control character, a third editor group or an
oversized text. -/
theorem decode_valid (raw : ByteArray) (b : Backup) (h : Backup.decode raw = .ok b) :
    b.valid = true := by
  unfold Backup.decode at h
  simp only [bind, Except.bind, pure, Except.pure, throw, throwThe, MonadExceptOf.throw] at h
  repeat' split at h
  all_goals try (simp at h; done)
  all_goals
    simp only [Except.ok.injEq] at h
    subst h
    have hs := size_of_fromUTF8 _ _ ‹String.fromUTF8? (raw.extract (_ + 2) raw.size) = some _›
    simp only [bne_iff_ne, ne_eq, Decidable.not_not] at *
    simp_all [Backup.valid]

/-- A file copy for the evaluated check below. -/
private def sample : Backup :=
  { kind := .file, path := "/Users/me/proj/A.lean", root := "/Users/me/proj", time := 1794593781,
    mtime := some (1794000000, 5), group := 1, index := 2, line := 10, col := 4,
    text := "theorem t : True := trivial\n" }

-- The hypothesis can be met: a copy as IDEiL writes it is read back unchanged (evaluated).
#guard match Backup.ofText sample.encode with
  | .ok b => b == sample
  | .error _ => false

end IdeilProofs.UI.BackupText
