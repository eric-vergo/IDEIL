/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer

/-!
# Documents

What IDEiL knows about the file behind a buffer, and the pure conversions between file text and
buffer text. Loading and saving are `Ideil.Project.Document` (`Document.load`, `Document.save`).

Loading strips one final `\n` (remembered in `finalNewline`) so a file of
N newline-terminated lines shows N lines. Saving adds it back.
See `docs/decisions/WP-01-final-newline.md`.

The rules the record carries:
* CRLF files (`crlf`): `\r\n` is a line ending on load, and every `\n` is written
  back as `\r\n` on save.
* `mtime` is the modification time seen at load / last save; `save` refuses to
  overwrite a file whose mtime changed since then unless `force`.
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
  /-- Modification time at load / last save (`none`: file did not exist). -/
  mtime : Option (Nat × Nat) := none  -- (seconds, nanoseconds) from `Ideil.Rt.IO.mtime?`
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

/-- `path` relative to `cwd` if it lies inside it, else unchanged. -/
def relativeName (cwd path : System.FilePath) : String :=
  let pre := cwd.toString ++ "/"
  let p := path.toString
  if p.startsWith pre then String.ofList (p.toList.drop pre.length) else p

end Document

end Ideil.Core
