/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Can a save write?

This module holds the pure decision that each write of a user file goes through
(`Ideil.Rt.IO.writeChecked`, which `Document.savePending` and `Document.saveImage` call). The inputs
are what is at the path now (`Found`), and what the tab recorded of its file (`Recorded`). The tab
records this at load and at each save. `SaveStep.decide` tells if the save creates the file,
replaces the file that it knows, asks first, or refuses.

* Nothing at the path: the save **creates** the file, exclusively. If something comes into the path
  before then, the create fails. A regular file is then a conflict that the save asks about, and all
  other things are refused.
* The file that the tab recorded: the save **replaces** it. (`Stamp.matches` requires the same
  modification time and, when recorded, the same device, inode and size.) When the new text takes
  its name, the save checks the replacement again against the identity found here.
* A different regular file: this is a **conflict**, which the editor changes into a question. The
  file came into a path that the tab knew as empty, or it changed after the tab read it.
* All that is not a regular file (a folder, a device, a dangling or looping link): the save is
  **refused**.

Thus, a save never writes over a file that the tab did not see, without a question
(`IdeilProofs.Core.SaveCheck`).
-/

namespace Ideil.Core

/-- A file's identity as `stat` reports it: the device and inode that name it, its size in bytes
and its modification time `(seconds, nanoseconds)`. Two looks that give equal identities saw the
same file with, as far as the system tells, the same contents. -/
structure FileId where
  /-- The device the file is on. -/
  dev : Nat
  /-- The inode that names the file on that device. -/
  ino : Nat
  /-- The size in bytes. -/
  size : Nat
  /-- The modification time: seconds and nanoseconds after the epoch. -/
  mtime : Nat × Nat
  deriving BEq, DecidableEq, Repr, Inhabited

/-- What one look at a path found (`Ideil.Rt.IO.observe`). -/
inductive Found where
  /-- Nothing is at the path. -/
  | absent
  /-- A regular file (a symbolic link to one counts as the file). -/
  | file (id : FileId)
  /-- Something that is not a regular file. Examples are a folder, a device, a socket, a dangling or
  looping symbolic link, or a path that IDEiL cannot examine. `id` names it as far as the system
  tells. -/
  | other (id : FileId)
  deriving BEq, DecidableEq, Repr, Inhabited

/-- What a tab recorded of its file. It holds the modification time, and the device, inode and size
when they are known. (A tab restored from a recovery copy knows only the time.) -/
structure Stamp where
  /-- The modification time `(seconds, nanoseconds)`. -/
  mtime : Nat × Nat
  /-- `(device, inode, size)`, when recorded. -/
  node : Option (Nat × Nat × Nat) := none
  deriving BEq, DecidableEq, Repr, Inhabited

/-- The stamp of identity `id`, with everything recorded. -/
def FileId.stamp (id : FileId) : Stamp :=
  { mtime := id.mtime, node := some (id.dev, id.ino, id.size) }

/-- True if the file `id` is the file that stamp `s` recorded. The test requires the same
modification time and, when the stamp knows them, the same device, inode and size. -/
def Stamp.matches (s : Stamp) (id : FileId) : Bool :=
  s.mtime == id.mtime && s.node.all (· == (id.dev, id.ino, id.size))

/-- What a tab recorded of the disk at its path at load or its last save. -/
inductive Recorded where
  /-- No file was there. An example is a tab opened on a path with no file. Other examples are a
  Save As target that was free and a file that the tab saw go away. -/
  | absent
  /-- The file of stamp `s`. -/
  | file (s : Stamp)
  deriving BEq, DecidableEq, Repr, Inhabited

/-- What a save does at the path. -/
inductive SaveStep where
  /-- Creates the file. The create fails when something is at the name by then. -/
  | create
  /-- Replaces the file `id`. The replacement takes the name only if `id` is still there. -/
  | replace (id : FileId)
  /-- A regular file that the tab does not know is there. The save writes nothing and asks the user.
  -/
  | conflict
  /-- Not a regular file: nothing is written. -/
  | refuse
  deriving BEq, DecidableEq, Repr, Inhabited

namespace SaveStep

/-- The step of a save whose tab recorded `r` and that found `f` at the path (module doc). -/
def decide : Recorded → Found → SaveStep
  | _, .absent => .create
  | _, .other _ => .refuse
  | .absent, .file _ => .conflict
  | .file s, .file id => if s.matches id then .replace id else .conflict

/-- True if the step writes something. -/
def writes : SaveStep → Bool
  | .create | .replace _ => true
  | .conflict | .refuse => false

end SaveStep

/-- What an answer of Overwrite (or Replace) to a conflict records: the file found when the question
was asked. A save after the answer replaces exactly that file. It asks again if that file changed
again. -/
def Recorded.ofFound : Found → Recorded
  | .file id => .file id.stamp
  | _ => .absent

end Ideil.Core
