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

* One end-of-line sequence per document, as VS Code has (`crlf`): `\r\n` (CRLF) or `\n` (LF). A load
  takes the sequence that most line ends of the file use (`detectCrlf`; a lone `\r` counts with
  CRLF, and a file without a line end is LF), and changes every line end (`\r\n`, `\n` and a lone
  `\r`) to `\n` in the buffer (`toLf`). A save writes each `\n` as that sequence (`fromLf`). Thus a
  file with mixed line ends is saved with one sequence, and a lone `\r` becomes a line end. The
  user changes the sequence with Change End of Line Sequence. A load never writes the file.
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
  /-- True if the end-of-line sequence is `\r\n` (CRLF), false for `\n` (LF). A load takes the
  sequence that most line ends of the file use (`detectCrlf`); a new file has LF. -/
  crlf : Bool := false
  /-- The end-of-line sequence of the file at load or at the last save (`crlf` then). A document
  whose `crlf` differs from it has a change to save, as a changed line is. -/
  savedCrlf : Bool := false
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

/-- The line ends of a text by kind. -/
structure EolCounts where
  /-- The `\n` that follow no `\r`. -/
  lf : Nat := 0
  /-- The `\r\n` pairs. -/
  crlf : Nat := 0
  /-- The `\r` that no `\n` follows. -/
  cr : Nat := 0
deriving Repr, BEq, Inhabited

/-- The line ends of the UTF-8 bytes `b` by kind, from byte `i` on, with the counts so far
(`lf`, `crlf`, `cr`). -/
@[specialize] def eolCountsFrom (b : ByteArray) (i lf crlf cr : Nat) : EolCounts :=
  if h : i < b.size then
    let x := b[i]
    if x == 10 then eolCountsFrom b (i + 1) (lf + 1) crlf cr
    else if x == 13 then
      if h' : i + 1 < b.size then
        if b[i + 1] == 10 then eolCountsFrom b (i + 2) lf (crlf + 1) cr
        else eolCountsFrom b (i + 1) lf crlf (cr + 1)
      else eolCountsFrom b (i + 1) lf crlf (cr + 1)
    else eolCountsFrom b (i + 1) lf crlf cr
  else { lf, crlf, cr }
termination_by b.size - i

/-- The line ends of `text` by kind. The function reads each byte of the text one time. -/
def eolCounts (text : String) : EolCounts := eolCountsFrom text.toUTF8 0 0 0 0

/-- True if the end-of-line sequence of `text` is `\r\n`. This is the rule of VS Code: CRLF when
`\r\n` and lone `\r` together are more than half of the line ends, LF otherwise, and LF when the
text has no line end (a new or empty file, and a file of one line). -/
def detectCrlf (text : String) : Bool :=
  let c := eolCounts text
  2 * (c.crlf + c.cr) > c.lf + c.crlf + c.cr

/-- File text as the buffer sees it: each `\r\n` and each lone `\r` becomes `\n`. A text without
`\r` is given back as it is. -/
def toLf (text : String) : String :=
  let c := eolCounts text
  if c.crlf + c.cr == 0 then text else (text.replace "\r\n" "\n").replace "\r" "\n"

/-- Buffer text as the file has it (`\n` → `\r\n` when `crlf`). This is the inverse of `toLf` on a
text that has no `\r`. -/
def fromLf (crlf : Bool) (text : String) : String :=
  if crlf then text.replace "\n" "\r\n" else text

/-- File text as a buffer, its final newline (`parse`) and its end-of-line sequence (`crlf`,
`detectCrlf`). -/
def decode (text : String) : Buffer × Bool × Bool :=
  let c := eolCounts text
  let lf := if c.crlf + c.cr == 0 then text else (text.replace "\r\n" "\n").replace "\r" "\n"
  let (b, nl) := parse lf
  (b, nl, 2 * (c.crlf + c.cr) > c.lf + c.crlf + c.cr)

/-- The file text of buffer `b` with its final newline and end-of-line sequence (`serialize`, then
`fromLf`). `decode` of it gives back `b`'s lines when they hold no `\r`. -/
def encode (b : Buffer) (finalNewline crlf : Bool) : String :=
  fromLf crlf (serialize b finalNewline)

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
