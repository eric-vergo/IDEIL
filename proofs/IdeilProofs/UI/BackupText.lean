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

/-- Whatever the bytes, a copy that `decode` accepts is `valid`: the restore never sees a
relative or unnormalised path, a path with a control character, a third editor group or an
oversized text. -/
theorem decode_valid (raw : ByteArray) (b : Backup) (h : Backup.decode raw = .ok b) :
    b.valid = true := by
  sorry

end IdeilProofs.UI.BackupText
