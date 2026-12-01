/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer
import Ideil.Core.SaveCheck

/-!
# Documents

What IDEiL knows about the file of a buffer, and the pure conversions between file text and buffer
text. `Ideil.Project.Document` loads and saves files (`Document.load`, `Document.save`).

When IDEiL loads a file, it removes one final `\n` and records it in `finalNewline`. Thus, a file of
N lines, each with a newline at its end, shows N lines. A save adds the newline again. See
`docs/design/editor-buffer.md`.

The record carries these rules:

* CRLF files (`crlf`): `\r\n` is a line end on load, and a save writes each `\n` as `\r\n`.
* `mtime` and `node` are what IDEiL saw of the file at load or at the last save (`recorded`). That
  is its modification time, device, inode and size, or no file at all (`mtime` none). `save` writes
  only when the path holds that file, or nothing (`Ideil.Core.SaveStep.decide`). If a different file
  is in its place, that is a conflict, and the editor asks about it.
* A file that IDEiL cannot read (not UTF-8, a directory, no permission) opens as an empty buffer
  with `loadError` set. IDEiL refuses to save it.
* A save keeps an empty file that exists empty.
-/

namespace Ideil.Core

/-- What IDEiL knows about the file of a buffer. This is its path, its conventions for line ends and
the final newline, its modification time, and its load error. -/
structure Document where
  /-- The file's path. -/
  path : System.FilePath
  /-- Name shown in the status bar (path relative to the cwd when inside it). -/
  displayName : String := path.toString
  /-- True if the file ends in `\n` (new files have `true` by default). -/
  finalNewline : Bool := true
  /-- True if the file existed when it was loaded. -/
  existed : Bool := false
  /-- True if the buffer has changes that are not saved. -/
  dirty : Bool := false
  /-- True if the line ends are `\r\n` (the first line end of the file decides this). -/
  crlf : Bool := false
  /-- Modification time at load / last save (`none`: no file was there, or the tab saw it go). -/
  mtime : Option (Nat × Nat) := none  -- (seconds, nanoseconds) from `Ideil.Rt.IO.stat`
  /-- `(device, inode, size)` of the file at load / last save, when known (`recorded`). -/
  node : Option (Nat × Nat × Nat) := none
  /-- The reason why IDEiL did not load the file. IDEiL never saves such a document. -/
  loadError : Option String := none
deriving Inhabited

namespace Document

/-- Splits file text into a buffer and a flag that is true if the text ends with a newline. An empty
file has no final newline (thus, it stays empty when it is saved). -/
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

/-- True if the first line end of `text` is `\r\n` (the function reads only the bytes up to it). -/
def detectCrlf (text : String) : Bool := Id.run do
  let byte (i : Nat) : UInt8 :=
    if h : (⟨i⟩ : String.Pos.Raw) < text.rawEndPos then text.getUTF8Byte ⟨i⟩ h else 0
  for i in [0:text.utf8ByteSize] do
    if byte i == 10 then return i > 0 && byte (i - 1) == 13
  return false

/-- File text as the buffer sees it (`\r\n` → `\n` when `crlf`). -/
def toLf (crlf : Bool) (text : String) : String :=
  if crlf then text.replace "\r\n" "\n" else text

/-- Buffer text as the file has it (`\n` → `\r\n` when `crlf`). This is the inverse of `toLf`. -/
def fromLf (crlf : Bool) (text : String) : String :=
  if crlf then text.replace "\n" "\r\n" else text

/-- What the document recorded of its file (`Recorded`). It is the file with its modification time
(and device, inode and size when known). It is no file when no time is recorded. -/
def recorded (d : Document) : Recorded :=
  match d.mtime with
  | some t => .file { mtime := t, node := d.node }
  | none => .absent

/-- `d` with `r` recorded as its file (`recorded`). -/
def withRecorded (d : Document) (r : Recorded) : Document :=
  match r with
  | .file s => { d with mtime := some s.mtime, node := s.node }
  | .absent => { d with mtime := none, node := none }

/-- `d` with the file `id` recorded. -/
def withFile (d : Document) (id : FileId) : Document := d.withRecorded (.file id.stamp)

/-- `path` relative to `cwd` if it lies inside it, else unchanged. -/
def relativeName (cwd path : System.FilePath) : String :=
  let pre := cwd.toString ++ "/"
  let p := path.toString
  if p.startsWith pre then String.ofList (p.toList.drop pre.length) else p

end Document

end Ideil.Core
