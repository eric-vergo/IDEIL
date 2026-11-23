/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# May a save write?

The pure decision every write of a user's file goes through (`Ideil.Rt.IO.writeChecked`, called by
`Document.save`): given what the tab recorded of its file at load or its last save (`Recorded`)
and what is at the path now (`Found`), `SaveStep.decide` says whether the save creates the file,
replaces the file it knows, asks first, or refuses.

* Nothing at the path: the file is **created**, exclusively (anything that appears in the
  meantime makes the create fail: a regular file is a conflict the save asks about, anything else
  is refused).
* The file the tab recorded (`Stamp.matches`: the same modification time and, when recorded, the
  same device, inode and size): it is **replaced**, and the replacement is checked again against
  the identity found here when the new text takes its name.
* Any other regular file (one that appeared at a path the tab knew as empty, or one changed since
  the tab read it): a **conflict**, which the editor turns into a question.
* Anything that is not a regular file (a folder, a device, a dangling or looping link): the save
  is **refused**.

So a file the tab has not seen is never written over without a question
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
  /-- The modification time: seconds and nanoseconds since the epoch. -/
  mtime : Nat × Nat
  deriving BEq, DecidableEq, Repr, Inhabited

/-- What one look at a path found (`Ideil.Rt.IO.observe`). -/
inductive Found where
  /-- Nothing is at the path. -/
  | absent
  /-- A regular file (a symbolic link to one counts as the file). -/
  | file (id : FileId)
  /-- Something that is not a regular file: a folder, a device, a socket, a dangling or looping
  symbolic link, a path that cannot be looked at; `id` names it as far as the system tells. -/
  | other (id : FileId)
  deriving BEq, DecidableEq, Repr, Inhabited

/-- What a tab recorded of its file: the modification time, and the device, inode and size when
they are known (a tab restored from a recovery copy knows the time only). -/
structure Stamp where
  /-- The modification time `(seconds, nanoseconds)`. -/
  mtime : Nat × Nat
  /-- `(device, inode, size)`, when recorded. -/
  node : Option (Nat × Nat × Nat) := none
  deriving BEq, DecidableEq, Repr, Inhabited

/-- The stamp of identity `id`, with everything recorded. -/
def FileId.stamp (id : FileId) : Stamp :=
  { mtime := id.mtime, node := some (id.dev, id.ino, id.size) }

/-- Whether the file `id` is the one stamp `s` recorded: the same modification time and, when the
stamp knows them, the same device, inode and size. -/
def Stamp.matches (s : Stamp) (id : FileId) : Bool :=
  s.mtime == id.mtime && s.node.all (· == (id.dev, id.ino, id.size))

/-- What a tab recorded of the disk at its path at load or its last save. -/
inductive Recorded where
  /-- No file was there (a tab opened on a missing path, a Save As target that was free, a file
  the tab saw go). -/
  | absent
  /-- The file of stamp `s`. -/
  | file (s : Stamp)
  deriving BEq, DecidableEq, Repr, Inhabited

/-- What a save does at the path. -/
inductive SaveStep where
  /-- Create the file; the create fails when anything is at the name by then. -/
  | create
  /-- Replace the file `id`; the replacement takes the name only while `id` is still there. -/
  | replace (id : FileId)
  /-- A regular file the tab does not know is there: nothing is written; the user is asked. -/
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

/-- Whether the step writes anything. -/
def writes : SaveStep → Bool
  | .create | .replace _ => true
  | .conflict | .refuse => false

end SaveStep

/-- What an answer of Overwrite (or Replace) to a conflict records: the file found when the
question was asked. A save after the answer replaces exactly that file, and asks again when it
changed once more. -/
def Recorded.ofFound : Found → Recorded
  | .file id => .file id.stamp
  | _ => .absent

end Ideil.Core
