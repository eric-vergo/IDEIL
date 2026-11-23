/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer
import Ideil.Core.SaveCheck

/-!
# Documents

What IDEiL knows about the file behind a buffer, and the pure conversions between file text and
buffer text. Loading and saving are `Ideil.Project.Document` (`Document.load`, `Document.save`).

Loading strips one final `\n` (remembered in `finalNewline`) so a file of
N newline-terminated lines shows N lines. Saving adds it back.
See `docs/design/editor-buffer.md`.

The rules the record carries:
* CRLF files (`crlf`): `\r\n` is a line ending on load, and every `\n` is written
  back as `\r\n` on save.
* `mtime` and `node` are what was seen of the file at load / last save (`recorded`): its
  modification time, device, inode and size, or no file at all (`mtime` none). `save` writes
  only when the path holds that file, or nothing (`Ideil.Core.SaveStep.decide`); a file found in
  its place is a conflict the editor asks about.
* A file that cannot be read (not UTF-8, a directory, no permission) opens as an
  empty buffer with `loadError` set; saving it is refused.
* An existing empty file stays empty on save.
-/

namespace Ideil.Core

/-- What IDEiL knows about the file behind a buffer: its path, line-ending and final-newline
conventions, modification time and load error. -/
structure Document where
  /-- The file's path. -/
  path : System.FilePath
  /-- Name shown in the status bar (path relative to the cwd when inside it). -/
  displayName : String := path.toString
  /-- Whether the file ends in `\n` (new files default to `true`). -/
  finalNewline : Bool := true
  /-- Whether the file existed when loaded. -/
  existed : Bool := false
  /-- Whether the buffer has unsaved changes. -/
  dirty : Bool := false
  /-- Line endings are `\r\n` (decided by the first line ending of the file). -/
  crlf : Bool := false
  /-- Modification time at load / last save (`none`: no file was there, or the tab saw it go). -/
  mtime : Option (Nat × Nat) := none  -- (seconds, nanoseconds) from `Ideil.Rt.IO.stat`
  /-- `(device, inode, size)` of the file at load / last save, when known (`recorded`). -/
  node : Option (Nat × Nat × Nat) := none
  /-- Why the file could not be loaded; such a document is never saved. -/
  loadError : Option String := none
deriving Inhabited

namespace Document

/-- Split file text into buffer + whether it ended with a newline. An empty file
has no final newline (so it stays empty on save). -/
def parse (text : String) : Buffer × Bool :=
  if text.endsWith "\n" then
    let b := Buffer.ofString text
    (Buffer.ofLines b.lines.pop, true)
  else
    (Buffer.ofString text, false)

/-- Inverse of `parse`. -/
def serialize (b : Buffer) (finalNewline : Bool) : String :=
  let s := b.toString
  if finalNewline then s ++ "\n" else s

/-- Whether the first line ending of `text` is `\r\n` (only the bytes up to it are read). -/
def detectCrlf (text : String) : Bool := Id.run do
  let byte (i : Nat) : UInt8 :=
    if h : (⟨i⟩ : String.Pos.Raw) < text.rawEndPos then text.getUTF8Byte ⟨i⟩ h else 0
  for i in [0:text.utf8ByteSize] do
    if byte i == 10 then return i > 0 && byte (i - 1) == 13
  return false

/-- File text as the buffer sees it (`\r\n` → `\n` when `crlf`). -/
def toLf (crlf : Bool) (text : String) : String :=
  if crlf then text.replace "\r\n" "\n" else text

/-- Buffer text as the file has it (`\n` → `\r\n` when `crlf`); the inverse of `toLf`. -/
def fromLf (crlf : Bool) (text : String) : String :=
  if crlf then text.replace "\n" "\r\n" else text

/-- What the document recorded of its file (`Recorded`): the file of its modification time (and
device, inode and size when known), or no file when no time is recorded. -/
def recorded (d : Document) : Recorded :=
  match d.mtime with
  | some t => .file { mtime := t, node := d.node }
  | none => .absent

/-- `d` recording `r` as its file (`recorded`). -/
def withRecorded (d : Document) (r : Recorded) : Document :=
  match r with
  | .file s => { d with mtime := some s.mtime, node := s.node }
  | .absent => { d with mtime := none, node := none }

/-- `d` recording the file `id`. -/
def withFile (d : Document) (id : FileId) : Document := d.withRecorded (.file id.stamp)

/-- `path` relative to `cwd` if it lies inside it, else unchanged. -/
def relativeName (cwd path : System.FilePath) : String :=
  let pre := cwd.toString ++ "/"
  let p := path.toString
  if p.startsWith pre then String.ofList (p.toList.drop pre.length) else p

end Document

end Ideil.Core
