/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), GPT-6.3 Astra (OpenAI)
-/
import Ideil.UI.App.Files
import Ideil.UI.RunBackup
import LeanTests.Support.TempDir

/-!
# Recovery of exact editor text
-/

namespace LeanTests.PhysicalCopies

open Ideil.Core Ideil.UI

/-- Read mixed bytes, paste a literal newline and write the pending recovery copy. Read the
copy back through the project reader and restore both its bytes and its editor view. -/
def roundTrip : IO Bool := Support.withTempDir fun dir => do
  let path := dir / "sample.lean"
  let original := "a\rb\r\nc"
  IO.FS.writeBinFile path original.toUTF8
  let opened ← readEditorDoc path
  let s := (State.ofDoc opened).withUids
  let endPos := s.buf.moveDocEnd
  let edited := ((s.setBuf endPos).plainKey (.paste "\n")).1
  let copy := dir / "recovery"
  writeRecoveryLater copy edited.cur { kind := .file, path := path.toString }
  waitRecoveryWrites
  let .ok (some backup) ← Ideil.Project.Recovery.readCopy copy | return false
  if backup.text != original ++ "\n" || backup.view != some (false, true) then return false
  let other := Document.decode "other\n"
  let d : EditorDoc := { buf := other.buf, doc := other.doc path "sample.lean" }
  let base := State.ofDoc (d.readText "other\n")
  let restored := (base.appMsg (.recoveryImage path backup)).1
  let undone := restored.doUndo.1
  return restored.buf.lines == #["a", "b", "c", ""] && restored.doc.crlf &&
    !restored.doc.finalNewline && restored.doc.dirty && docDiskText restored.cur == backup.text &&
    !undone.doc.dirty && docDiskText undone.cur == "other\n" &&
    (← IO.FS.readBinFile path) == original.toUTF8

/-- A copy without view metadata still decodes. Duplicate flags and an impossible hidden
newline fail before a copy can replace an editor buffer. -/
def header (_ : Unit) : Bool := Id.run do
  let old : Backup := { kind := .file, path := "/a", text := "abc" }
  let .ok back := Backup.ofText old.encode | return false
  let invalid := { old with view := some (true, true) }
  let repeated := old.encode.replace "bytes =" "view = 0 0\nview = 0 1\nbytes ="
  return back == old && (Backup.ofText invalid.encode).toOption.isNone &&
    (Backup.ofText repeated).toOption.isNone

end LeanTests.PhysicalCopies
