import Ideil.Core.Buffer
import Ideil.Rt.IO

/-!
# Documents on disk

Loading strips one final `\n` (remembered in `finalNewline`) so a file of
N newline-terminated lines shows N lines. Saving adds it back.
See `docs/decisions/WP-01-final-newline.md`.

WP-08:
* CRLF files (`crlf`): `\r\n` is a line ending on load, and every `\n` is written
  back as `\r\n` on save (QA1-04).
* `mtime` is the modification time seen at load / last save; `save` refuses to
  overwrite a file whose mtime changed since then unless `force` (QA1-07).
* A file that cannot be read (not UTF-8, a directory, no permission) opens as an
  empty buffer with `loadError` set; saving it is refused (QA1-14).
* An existing empty file stays empty on save (QA1-18).
-/

namespace Ideil.Core

structure Document where
  path : System.FilePath
  /-- Name shown in the status bar (path relative to the cwd when inside it). -/
  displayName : String := path.toString
  /-- Whether the file ends in `\n` (new files default to `true`). -/
  finalNewline : Bool := true
  /-- Whether the file existed when loaded. -/
  existed : Bool := false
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

/-- Whether the first line ending of `text` is `\r\n`. -/
def detectCrlf (text : String) : Bool :=
  match text.splitOn "\n" with
  | first :: _ :: _ => first.endsWith "\r"
  | _ => false

/-- File text as the buffer sees it (`\r\n` → `\n` when `crlf`). -/
def toLf (crlf : Bool) (text : String) : String :=
  if crlf then text.replace "\r\n" "\n" else text

def fromLf (crlf : Bool) (text : String) : String :=
  if crlf then text.replace "\n" "\r\n" else text

/-- `path` relative to `cwd` if it lies inside it, else unchanged. -/
def relativeName (cwd path : System.FilePath) : String :=
  let pre := cwd.toString ++ "/"
  let p := path.toString
  if p.startsWith pre then String.ofList (p.toList.drop pre.length) else p

def mtimeOf (path : System.FilePath) : IO (Option (Nat × Nat)) :=
  Ideil.Rt.IO.mtime? path

/-- One-line reason for a failed read. -/
def loadErrorText (path : System.FilePath) (e : IO.Error) : IO String := do
  if ← Ideil.Rt.IO.isDir path then return "is a directory"
  let s := toString e
  if (s.splitOn "UTF-8").length > 1 || (s.splitOn "UTF8").length > 1 then
    return "not valid UTF-8 text"
  return s

/-- Load `path`; a missing file yields an empty buffer, an unreadable one an
empty buffer with `loadError`. -/
def load (path : System.FilePath) : IO (Document × Buffer) := do
  let displayName := relativeName (← IO.currentDir) path
  if ← Ideil.Rt.IO.fileExists path then
    try
      if ← Ideil.Rt.IO.isDir path then throw (IO.userError "is a directory")
      let raw ← Ideil.Rt.IO.readFile path
      let crlf := detectCrlf raw
      let (b, nl) := parse (toLf crlf raw)
      return ({ path, displayName, finalNewline := nl, existed := true, crlf,
                mtime := ← mtimeOf path }, b)
    catch e =>
      return ({ path, displayName, existed := true, loadError := some (← loadErrorText path e) }, {})
  else
    return ({ path, displayName }, {})

inductive SaveResult where
  | saved (d : Document)
  /-- The file was modified on disk since it was loaded or last saved. -/
  | changedOnDisk

/-- Write the buffer; creates the file if needed. Unless `force`, refuses when
the file's mtime differs from the one recorded at load / last save. -/
def save (d : Document) (b : Buffer) (force : Bool := false) : IO SaveResult := do
  if let some e := d.loadError then
    throw (IO.userError s!"{d.displayName} was not loaded ({e}); not overwriting it")
  if !force && d.existed then
    let now ← mtimeOf d.path
    if now.isSome && now != d.mtime then return .changedOnDisk
  Ideil.Rt.IO.writeFile d.path (fromLf d.crlf (serialize b d.finalNewline))
  return .saved { d with existed := true, dirty := false, mtime := ← mtimeOf d.path }

end Document

end Ideil.Core
