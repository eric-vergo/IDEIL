/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Document
import Ideil.Rt.CheckedWrite

/-!
# Documents on disk: load and save

`Document.load` and `Document.save` read and write the file behind a buffer through `Ideil.Rt.IO`,
with the rules of `Ideil.Core.Document` (final newline, CRLF, the identity of the file recorded at
load that refuses to overwrite a file changed on disk or one that appeared at a path the tab knew
as empty, the load error that refuses to save at all). Every save writes through
`Ideil.Rt.IO.writeChecked`. The names stay
in the `Ideil.Core.Document` namespace, so `d.save b` works on a document; the module is a
project service because it does IO, which the pure layers below it must not.
-/

namespace Ideil.Core

namespace Document

/-- The modification time of `path` as `(seconds, nanoseconds)`, `none` when it does not exist. -/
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
empty buffer with `loadError`. The file is read by `Ideil.Rt.IO.readUser`, so no path stalls the
caller: a directory, a FIFO, a device, a socket, a symbolic link loop or a file over
`Ideil.Rt.IO.userFileMax` bytes is answered at once with its reason as the load error. -/
def load (path : System.FilePath) : IO (Document × Buffer) := do
  let displayName := relativeName (← IO.currentDir) path
  match ← Ideil.Rt.IO.readUser path with
  | .absent => return ({ path, displayName }, {})
  | .refused r =>
    let loadError := some (match r with | .dir => "is a directory" | r => r.text)
    return ({ path, displayName, existed := true, loadError }, {})
  | .ok bytes st =>
    try
      let raw ← Ideil.Rt.IO.decodeUtf8 path.toString bytes
      let crlf := detectCrlf raw
      let (b, nl) := parse (toLf crlf raw)
      let d : Document := { path, displayName, finalNewline := nl, existed := true, crlf }
      return (d.withFile (Ideil.Rt.IO.Stat.fileId st), b)
    catch e =>
      let loadError := some (← loadErrorText path e)
      return ({ path, displayName, existed := true, loadError }, {})

/-- The outcome of `save` when it did not throw. -/
inductive SaveResult where
  /-- Written; `d` is the document with the identity of the file written, no longer dirty. -/
  | saved (d : Document)
  /-- Nothing was written: the path holds a file the document did not record (`found`): one
  changed since it was loaded or last saved, or one that appeared where there was none. -/
  | changedOnDisk (found : Found)

/-- Whether `p` can name a file to write: not empty, not a special tab's pseudo-name
(`<Welcome>`, `<Color Theme>`: `<…>`) and not a web tab's `web:<n>`. -/
def isFilePath (p : System.FilePath) : Bool :=
  let s := p.toString
  let n := (p.fileName.getD s)
  !s.isEmpty && !(n.startsWith "<" && n.endsWith ">") && !s.startsWith "web:"

/-- Write the buffer through `Ideil.Rt.IO.writeChecked`, against `recorded` (by default what
`d` recorded at load / last save, `Document.recorded`; an answer of Overwrite passes the file the
conflict found, `Recorded.ofFound`): the file is created when nothing is at the path and replaced
when the recorded file is there; any other file there is `changedOnDisk`, and nothing is written.
Throws, writing nothing, for a path that is not a file's (`isFilePath`: a special tab is never
written to disk under its pseudo-name), for a document that failed to load, and for a path that
holds no regular file (a folder, a dangling link) or one that may not be written. -/
def save (d : Document) (b : Buffer) (recorded : Recorded := d.recorded) : IO SaveResult := do
  unless isFilePath d.path do
    throw (IO.userError s!"{d.displayName} is not a file; nothing was written")
  if let some e := d.loadError then
    throw (IO.userError s!"{d.displayName} was not loaded ({e}); not overwriting it")
  let bytes := (fromLf d.crlf (serialize b d.finalNewline)).toUTF8
  match ← Ideil.Rt.IO.writeChecked d.path bytes recorded with
  | .written id => return .saved ({ d with existed := true, dirty := false }.withFile id)
  | .conflict found => return .changedOnDisk found
  | .refused why => throw (IO.userError s!"{d.displayName} {why}; nothing was written")

end Document

end Ideil.Core
