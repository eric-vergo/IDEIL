/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
-/
import Ideil.Core.Buffer
import Ideil.Core.Separators
import Ideil.Core.SaveCheck

/-!
# Documents

What IDEiL knows about the file of a buffer, and the pure conversions between file text and buffer
text. `Ideil.Project.Document` loads and saves files (`Document.load`, `Document.save`).

When IDEiL loads a file, it removes one final `\n` and records it in `finalNewline`. Thus, a file of
N lines, each with a newline at its end, shows N lines. A save adds the newline again. See
`docs/design/editor-buffer.md`.

`decodeLayout` records each physical line end in `separators`. The exact encoder `fileText`
checks the boundary count. The uniform encoder `encode` also supplies the LF projection for Lean.

The uniform text is a function of three parts of a document: the lines of its buffer, its final
newline and its end-of-line sequence (`encode`). The record keeps each part as it was at the load or
the last save: the lines in the editor's state (`EditorDoc.savedLines`), `savedFinalNewline` and
`savedCrlf` here. A document has no change to save only when all three parts are those of its file
and Lean reads the file as the text of the buffer (`unsaved`). Thus the text that a save writes is
the text that was loaded or saved, and the text that the engine gets is the text that Lean reads
from the file.

The record carries these rules:

* One end-of-line sequence per document, as VS Code has (`crlf`): `\r\n` (CRLF) or `\n` (LF). A load
  takes the sequence that most line ends of the file use (`detectCrlf`; a lone `\r` counts with
  CRLF, and a file without a line end is LF), and changes every line end (`\r\n`, `\n` and a lone
  `\r`) to `\n` in the buffer (`toLf`). A save writes each line end as that sequence (`encode`).
  Thus a file with mixed line ends is saved with one sequence, and a lone `\r` becomes a line end.
  The user changes the sequence with Change End of Line Sequence. A load never writes the file.
* Lean reads a file with `String.crlfToLf`: `\r\n` is a line end, and a `\r` that no `\n` follows
  is not. `leanDiffers` is true when Lean reads the file as a different text than the text of the
  buffer: after a load of a file that has such a `\r` (`decode`), and after a save of a CRLF
  document one of whose lines ends in `\r` (`encodeDiffers`). Such a document has a change to save
  (`unsaved`). Thus the buffer of a document that has no change to save is the text that Lean reads
  from its file.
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
  /-- The final newline of the file at load or at the last save (`finalNewline` then). A document
  whose `finalNewline` differs from it has a change to save, as a changed line does. -/
  savedFinalNewline : Bool := true
  /-- True if the file existed when it was loaded. -/
  existed : Bool := false
  /-- True if the buffer has changes that are not saved. -/
  dirty : Bool := false
  /-- True if new line ends use `\r\n` (CRLF), false for `\n` (LF). A load takes the
  sequence that most line ends of the file use (`detectCrlf`); a new file has LF. -/
  crlf : Bool := false
  /-- Physical line ends in file order. A new buffer uses the insertion preference. -/
  separators : Option Separators := none
  /-- The physical line ends at load or at the last successful save. -/
  savedSeparators : Option Separators := none
  /-- The end-of-line sequence of the file at load or at the last save (`crlf` then). A document
  whose `crlf` differs from it has a change to save, as a changed line is. -/
  savedCrlf : Bool := false
  /-- True if Lean reads the file, as it was at load or at the last save, as a different text than
  the text of the buffer then (`Decoded.leanDiffers`, `encodeDiffers`). A document with this mark
  has a change to save (`unsaved`). -/
  leanDiffers : Bool := false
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

/-- True if the end-of-line sequence of a text with the line ends `c` is `\r\n`. This is the rule
of VS Code: CRLF when `\r\n` and lone `\r` together are more than half of the line ends, LF
otherwise, and LF when the text has no line end (a new or empty file, and a file of one line). -/
def EolCounts.majorityCrlf (c : EolCounts) : Bool :=
  2 * (c.crlf + c.cr) > c.lf + c.crlf + c.cr

/-- True if the end-of-line sequence of `text` is `\r\n` (`EolCounts.majorityCrlf` of its line
ends). -/
def detectCrlf (text : String) : Bool := (eolCounts text).majorityCrlf

/-- `toLf text` when `c` is `eolCounts text`. The value is `text` itself when it has no `\r`, and
`text.crlfToLf` (the text that Lean reads) when each `\r` is before a `\n`. With a lone `\r`, it is
`text.crlfToLf` with each `\r` that stays changed to `\n`. -/
def toLfWith (c : EolCounts) (text : String) : String :=
  if c.crlf + c.cr == 0 then text
  else if c.cr == 0 then text.crlfToLf
  else text.crlfToLf.map fun ch => if ch == '\r' then '\n' else ch

/-- File text as the buffer sees it: each `\r\n` and each lone `\r` becomes `\n`. A text without
`\r` is given back as it is. -/
def toLf (text : String) : String := toLfWith (eolCounts text) text

/-- A file text as a document holds it (`decode`). -/
structure Decoded where
  /-- The lines of the text (`toLf`, `parse`). -/
  buf : Buffer
  /-- True if the text ends in a line end. -/
  finalNewline : Bool
  /-- True if the end-of-line sequence of the text is `\r\n` (`detectCrlf`). -/
  crlf : Bool
  /-- True if the text has a `\r` that no `\n` follows. Lean does not read such a `\r` as a line
  end, and `buf` has a line end there. When this is false, the text of `buf` with its final newline
  is `String.crlfToLf` of the file text, which is the text that Lean reads. -/
  leanDiffers : Bool
  /-- One physical line end per boundary, including the optional final one. -/
  separators : Separators := .uniform .lf 0

/-- Reads all line ends. With `hideFinal` false the last boundary leaves a visible empty line.
The two layouts give the same file text. -/
def decodeLayout (text : String) (hideFinal : Bool) : Decoded :=
  let s := LineScan.read text
  let finalNewline := hideFinal && !s.lines.isEmpty && s.tail.isEmpty
  let lines := if finalNewline then s.lines else s.lines.push s.tail
  let c := eolCounts text
  { buf := { lines }, finalNewline, crlf := c.majorityCrlf, leanDiffers := c.cr != 0,
    separators := s.ends }

/-- Reads a file with its last line end recorded separately from its visible lines. -/
def decode (text : String) : Decoded := decodeLayout text true

/-- The end-of-line sequence that a tab with the sequence `current` takes from a copy of its text
(a recovery copy): that of `text` (`detectCrlf`) when it has a line end, and `current` if not. -/
def copyCrlf (text : String) (current : Bool) : Bool :=
  let c := eolCounts text
  if c == {} then current else c.majorityCrlf

/-- A copy of a file text (a recovery copy) as the lines and the final newline of a tab whose final
newline is `finalNewline`. The final newline of the tab stays when the text allows it, so the copy
is all in the lines, which an edit changes and Undo gives back:

* a tab without a final newline takes each line end of the text as a line end of its buffer, the
  last one too (a text that ends in a line end gives a last line that is empty);
* a tab with a final newline takes the text as a load does (`parse`) when the text ends in a line
  end;
* only a text that does not end in a line end, in a tab with a final newline, changes the final
  newline (to `false`).

In each case, `encode` of the value with `\n` line ends is `toLf text`. -/
def decodeInto (text : String) (finalNewline : Bool) : Buffer × Bool :=
  let t := toLf text
  if finalNewline then parse t else (Buffer.ofString t, false)

/-- The lines of a file text as Lean and git count them: `\n` and `\r\n` end a line, and a `\r`
that no `\n` follows stays in its line (`String.crlfToLf`, `parse`). They are the lines of the
buffer of a document of this text that has no change to save. -/
def leanLines (text : String) : Array String := (parse text.crlfToLf).1.lines

/-- The document of a file at `path` that holds the text `x`. The end-of-line sequence of `x` is
that of the file. The document has a change to save when Lean reads the file as a different text
(`Decoded.leanDiffers`). -/
def Decoded.doc (x : Decoded) (path : System.FilePath) (displayName : String) : Document :=
  { path, displayName, finalNewline := x.finalNewline, savedFinalNewline := x.finalNewline,
    existed := true, crlf := x.crlf, savedCrlf := x.crlf, leanDiffers := x.leanDiffers,
    separators := some x.separators, savedSeparators := some x.separators,
    dirty := x.leanDiffers }

/-- The file text of buffer `b` with its final newline and end-of-line sequence: the lines of `b`
with the sequence between them (`\r\n` when `crlf`, and `\n` if not), and the sequence at the end
with `finalNewline`. This is the one function that makes the text of a file from a buffer: a save,
a recovery copy and the text for the crash handler use it, and the engine gets
`encode b finalNewline false`. With `crlf` false it is the inverse of `parse`. `decode` of the text
gives back the lines of `b` when they hold no `\r`. The work is one pass over the lines. -/
def encode (b : Buffer) (finalNewline crlf : Bool) : String :=
  let eol := if crlf then "\r\n" else "\n"
  let s := eol.intercalate b.lines.toList
  if finalNewline then s ++ eol else s

/-- The exact file text. An inconsistent boundary count gives no payload. A document without
an explicit sequence uses the uniform convention. -/
def fileText (d : Document) (b : Buffer) : Option String :=
  if b.lines.isEmpty then none
  else match d.separators with
    | none => some (encode b d.finalNewline d.crlf)
    | some es =>
      if es.size = b.lines.size - 1 + d.finalNewline.toNat then
        some (Separators.render "" b.lines.toList es.values.toList)
      else none

/-- True if Lean reads `encode b finalNewline crlf` as a different text than
`encode b finalNewline false`, the text with `\n` line ends that the engine gets. That is a CRLF
text in which a line that has a line end after it ends in `\r`: Lean reads the `\r\r\n` there as
`\r` and a line end. -/
def encodeDiffers (b : Buffer) (finalNewline crlf : Bool) : Bool :=
  crlf && b.lines.size.any fun i _ =>
    (finalNewline || i + 1 < b.lines.size) && b.lines[i].endsWith "\r"

/-- True if `d` has a change to save, when `linesDiffer` says if its lines differ from the saved
lines. The other changes are a final newline that is not that of the file (`savedFinalNewline`), an
end-of-line sequence that is not that of the file (`savedCrlf`), and a file that Lean reads as a
different text (`leanDiffers`). The lines, the final newline and the sequence make the text of the
file (`encode`): when the value is false, that text is the text that was loaded or saved. -/
def unsaved (d : Document) (linesDiffer : Bool) : Bool :=
  linesDiffer || d.finalNewline != d.savedFinalNewline || d.crlf != d.savedCrlf || d.leanDiffers

/-- `d` after a save wrote `encode b d.finalNewline d.crlf` to its file. The final newline and the
end-of-line sequence of the file are those of `d`. The document has no change to save, unless Lean
reads the written text differently (`encodeDiffers`). -/
def saved (d : Document) (b : Buffer) : Document :=
  let differs := encodeDiffers b d.finalNewline d.crlf
  { d with existed := true, savedFinalNewline := d.finalNewline, savedCrlf := d.crlf,
           leanDiffers := differs, dirty := differs }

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
