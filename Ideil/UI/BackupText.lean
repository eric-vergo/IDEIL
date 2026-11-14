/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.KeyValue
import Ideil.Core.Path

/-!
# Recovery copy text

A recovery copy (`Ideil.Project.Recovery`) is one unsaved buffer: a header that says what the
buffer was and where it stood, a blank line, then the buffer's text exactly as a save would write
it. The header is `key = value` lines after a fixed first line:

```
IDEiL recovery copy 1
kind = file
path = /Users/me/proj/A.lean
root = /Users/me/proj
time = 1794593781
mtime = 1794000000 123456789
tab = 0 2
cursor = 10 4
bytes = 1234

<1234 bytes of text>
```

* `kind`: `file` (a tab of a file, `path` its absolute path), `untitled` (a File ▸ New File tab
  never saved, `path` its tab name, `untitled-2.lean`) or `scratch` (the scratchpad's input line,
  no `path`).
* `root`: the workspace root the buffer was open in (absolute; empty: no folder). A start, or an
  Open Folder, restores the copies of its root.
* `time`: when the copy was written, in seconds since 1970 (the notice's "from when").
* `mtime`: the file's modification time when its tab last loaded or saved it (`none`: there was
  no file), so a file changed on disk since is noticed.
* `tab`: the editor group (0 left, 1 right) and the tab's index in it; `cursor`: line and column.
* `bytes`: the text's length in bytes.

**Reading a copy back.** A copy is untrusted input: it may be damaged by a crash of the machine,
or edited or planted by hand. `decode` refuses, with one reason, a copy that does not start with
the first line, whose header is longer than `maxHeaderBytes` or not UTF-8, that has an unknown
`kind`, a key twice, a number that is not one, a path that is not absolute and normalised or that
holds a control character, a root that is neither empty nor such a path, a text of another length
than `bytes` or longer than `maxTextBytes`, or a text that is not UTF-8. Unknown keys are skipped,
so a later IDEiL may add some. Both directions are pure; `decode (encode b) = .ok b` for every `b`
that `valid` accepts and whose numbers `fits` (at most `maxDigits` digits each); `encode` of a copy
with a longer number gives a text `decode` refuses (the fuzz target `recovery-copy` checks both).
The shell reads every copy back after writing it (`Recovery.writeChecked`), so a copy that would be
refused is never counted as kept.
-/

namespace Ideil.UI

/-- What a recovery copy holds. -/
inductive BackupKind where
  /-- A file's tab. -/
  | file
  /-- A File ▸ New File tab that was never saved. -/
  | untitled
  /-- The scratchpad's input line. -/
  | scratch
deriving Repr, BEq, Inhabited

/-- A recovery copy: the buffer's text and where it stood. -/
structure Backup where
  /-- What the copy holds. -/
  kind : BackupKind
  /-- A file's absolute path, an untitled tab's name, `""` for the scratchpad. -/
  path : String := ""
  /-- The workspace root the buffer was open in (`""`: none). -/
  root : String := ""
  /-- When the copy was written, in seconds since 1970. -/
  time : Nat := 0
  /-- The file's modification time when its tab last loaded or saved it (`none`: no file). -/
  mtime : Option (Nat × Nat) := none
  /-- The editor group (0 left, 1 right). -/
  group : Nat := 0
  /-- The tab's index in its group. -/
  index : Nat := 0
  /-- The cursor's line (0-based). -/
  line : Nat := 0
  /-- The cursor's codepoint column (0-based). -/
  col : Nat := 0
  /-- The text, as a save writes it. -/
  text : String := ""
deriving Repr, BEq, Inhabited

namespace Backup

/-- The first line of every copy. -/
def magic : String := "IDEiL recovery copy 1"

/-- The longest header read (bytes, the blank line included). -/
def maxHeaderBytes : Nat := 16384

/-- The longest text a copy holds (bytes); a larger buffer gets no copy. -/
def maxTextBytes : Nat := 128 * 1024 * 1024

/-- The longest path or root (bytes). -/
def maxPathBytes : Nat := 4096

/-- The longest number in a header (digits). -/
def maxDigits : Nat := 20

/-- `kind`'s word in the header. -/
def kindName : BackupKind → String
  | .file => "file" | .untitled => "untitled" | .scratch => "scratch"

/-- The kind a header names (`kindName`'s inverse). -/
def kindOf? : String → Option BackupKind
  | "file" => some .file | "untitled" => some .untitled | "scratch" => some .scratch
  | _ => none

/-- A character a header value may not hold: C0, DEL, C1, the line and paragraph separators. -/
def badChar (c : Char) : Bool :=
  c.toNat < 0x20 || (0x7f ≤ c.toNat && c.toNat < 0xa0) || c.toNat == 0x2028 || c.toNat == 0x2029

/-- An absolute, normalised path of at most `maxPathBytes` bytes without `badChar`s or blanks at
its ends. -/
def goodAbsPath (p : String) : Bool :=
  p.startsWith "/" && p.trimAscii.toString == p && p.utf8ByteSize ≤ maxPathBytes &&
    !p.any badChar &&
    (Ideil.Core.Path.normPath p).toString == p

/-- Why `p` is not a `goodAbsPath`, as a message says it (`""` when it is one). -/
def pathTrouble (p : String) : String :=
  if !p.startsWith "/" then "its path is not absolute"
  else if p.trimAscii.toString != p then "its path begins or ends with a blank"
  else if p.utf8ByteSize > maxPathBytes then s!"its path is longer than {maxPathBytes} bytes"
  else if p.any badChar then "its path holds a control character"
  else if (Ideil.Core.Path.normPath p).toString != p then "its path is not normalised"
  else ""

/-- An untitled tab's name: one path component of at most 255 bytes without `badChar`s or blanks
at its ends, not `.` or `..`. -/
def goodTabName (n : String) : Bool :=
  !n.isEmpty && n.trimAscii.toString == n && n.utf8ByteSize ≤ 255 && !n.any badChar &&
    !n.any (· == '/') && n != "." &&
    n != ".."

/-- Whether `b` can be written and read back: its path fits its kind, its root is empty or a
good absolute path, the group is 0 or 1 and the text at most `maxTextBytes` bytes. -/
def valid (b : Backup) : Bool :=
  let pathOk := match b.kind with
    | .file => goodAbsPath b.path
    | .untitled => goodTabName b.path
    | .scratch => b.path.isEmpty
  pathOk && (b.root.isEmpty || goodAbsPath b.root) && b.group ≤ 1 &&
    b.text.utf8ByteSize ≤ maxTextBytes

/-- Whether every number of `b` (the time, the modification time, the tab and the cursor) has at
most `maxDigits` digits, the longest a header number is read with (`num?`). -/
def fits (b : Backup) : Bool :=
  let ok (n : Nat) := n < 10 ^ maxDigits
  ok b.time && ok b.index && ok b.line && ok b.col &&
    (b.mtime.all fun (s, n) => ok s && ok n)

/-- The header's lines (`magic` first), without the blank line. -/
def headerLines (b : Backup) : Array String :=
  #[magic, s!"kind = {kindName b.kind}"] ++
  (if b.path.isEmpty then #[] else #[s!"path = {b.path}"]) ++
  #[s!"root = {b.root}", s!"time = {b.time}",
    s!"mtime = {(b.mtime.map fun (s, n) => s!"{s} {n}").getD "none"}",
    s!"tab = {b.group} {b.index}", s!"cursor = {b.line} {b.col}"]

/-- The header with the `bytes` line for a text of `n` bytes, and the blank line after it. -/
def headerFor (b : Backup) (n : Nat) : String :=
  "\n".intercalate (b.headerLines.push s!"bytes = {n}").toList ++ "\n\n"

/-- The copy's whole text: `headerFor` and the text. -/
def encode (b : Backup) : String := b.headerFor b.text.utf8ByteSize ++ b.text

/-- A header number: at most `maxDigits` ASCII digits. -/
def num? (s : String) : Option Nat :=
  if s.isEmpty || s.length > maxDigits || !s.all Char.isDigit then none else s.toNat?

/-- Two header numbers separated by one space. -/
def pair? (s : String) : Option (Nat × Nat) :=
  match s.splitOn " " with
  | [a, b] => do return (← num? a, ← num? b)
  | _ => none

/-- The index of the first `\n\n` in `b` before `lim`, if any (the end of the header). -/
def headerEnd? (b : ByteArray) (lim : Nat) : Option Nat := Id.run do
  let n := min lim b.size
  for i in [0:n] do
    if i + 1 < b.size && b[i]! == 10 && b[i + 1]! == 10 then return some i
  return none

/-- What the header's keys set, before the text is read. -/
structure Head where
  /-- `kind`. -/
  kind : Option BackupKind := none
  /-- `path`. -/
  path : Option String := none
  /-- `root`. -/
  root : Option String := none
  /-- `time`. -/
  time : Option Nat := none
  /-- `mtime` (`some none`: the word `none`). -/
  mtime : Option (Option (Nat × Nat)) := none
  /-- `tab`. -/
  tab : Option (Nat × Nat) := none
  /-- `cursor`. -/
  cursor : Option (Nat × Nat) := none
  /-- `bytes`. -/
  bytes : Option Nat := none

/-- Read one header line into `h`; `.error` for a line that is not `key = value`, a key seen
twice or a bad value. -/
def readLine (h : Head) (l : String) : Except String Head := do
  let some (k, v) := Ideil.Core.KeyValue.splitKV? l | throw s!"a header line without `=`"
  let once {α} (o : Option α) (x? : Option α) (set : α → Head) : Except String Head :=
    if o.isSome then throw s!"`{k}` twice"
    else match x? with
      | some x => pure (set x)
      | none => throw s!"a bad `{k}`"
  match k with
  | "kind" => once h.kind (kindOf? v) fun x => { h with kind := some x }
  | "path" => once h.path (some v) fun x => { h with path := some x }
  | "root" => once h.root (some v) fun x => { h with root := some x }
  | "time" => once h.time (num? v) fun x => { h with time := some x }
  | "mtime" =>
    once h.mtime (if v == "none" then some none else (pair? v).map some)
      fun x => { h with mtime := some x }
  | "tab" => once h.tab (pair? v) fun x => { h with tab := some x }
  | "cursor" => once h.cursor (pair? v) fun x => { h with cursor := some x }
  | "bytes" => once h.bytes (num? v) fun x => { h with bytes := some x }
  | _ => return h  -- a key of a later IDEiL

/-- The copy in the bytes `raw` (module doc), or why it is refused. -/
def decode (raw : ByteArray) : Except String Backup := do
  if raw.size > maxHeaderBytes + maxTextBytes then throw "larger than a recovery copy can be"
  let some e := headerEnd? raw maxHeaderBytes | throw "no header"
  let some head := String.fromUTF8? (raw.extract 0 e) | throw "a header that is not UTF-8"
  let ls := (head.splitOn "\n").toArray
  if ls[0]? != some magic then throw "not a recovery copy (the first line)"
  let h ← (ls.extract 1 ls.size).foldlM readLine {}
  let some kind := h.kind | throw "no `kind`"
  let some n := h.bytes | throw "no `bytes`"
  let body := raw.extract (e + 2) raw.size
  if body.size != n then throw s!"{body.size} bytes of text, the header says {n}"
  if n > maxTextBytes then throw "a text larger than a recovery copy can be"
  let some text := String.fromUTF8? body | throw "a text that is not UTF-8"
  let (group, index) := h.tab.getD (0, 0)
  let (line, col) := h.cursor.getD (0, 0)
  let b : Backup := { kind, path := h.path.getD "", root := h.root.getD "", time := h.time.getD 0,
                      mtime := h.mtime.getD none, group, index, line, col, text }
  match kind with
  | .file => unless goodAbsPath b.path do throw "a `path` that is not an absolute path"
  | .untitled => unless goodTabName b.path do throw "a `path` that is not a tab name"
  | .scratch => unless b.path.isEmpty do throw "a `path` for the scratchpad"
  unless b.root.isEmpty || goodAbsPath b.root do throw "a `root` that is not an absolute path"
  unless group ≤ 1 do throw "a bad `tab`"
  return b

/-- The workspace root a copy's header names (`""`: none), read from the copy's first bytes `raw`
(at least its header and blank line, at most `maxHeaderBytes` of them are looked at), or why the
header is refused, as `decode` would refuse it: no blank line within the limit, not UTF-8, not the
first line, a bad line. A start reads only this much of a copy of another workspace. -/
def headerRoot (raw : ByteArray) : Except String String := do
  let some e := headerEnd? raw maxHeaderBytes | throw "no header"
  let some head := String.fromUTF8? (raw.extract 0 e) | throw "a header that is not UTF-8"
  let ls := (head.splitOn "\n").toArray
  if ls[0]? != some magic then throw "not a recovery copy (the first line)"
  let h ← (ls.extract 1 ls.size).foldlM readLine {}
  return h.root.getD ""

/-- `decode` of a string's bytes. -/
def ofText (t : String) : Except String Backup := decode t.toUTF8

end Backup

/-- A copy to restore (`State.applyBackups`), with what the shell found on disk for it. -/
structure RestoreItem where
  /-- The copy. -/
  backup : Backup
  /-- Where the copy is kept. -/
  copy : String
  /-- A file copy's file as it is on disk now (`none`: gone, or not readable as text). -/
  disk : Option String := none
  /-- That file's modification time now (`none`: gone). -/
  diskMtime : Option (Nat × Nat) := none
  /-- When the copy was written, as the notice says it (`14:32`, `12 Nov 14:32`). -/
  stamp : String := ""
  /-- The copy is in the per-user temporary folder (a restart of the machine empties it). -/
  temp : Bool := false
deriving Repr, BEq, Inhabited

end Ideil.UI
