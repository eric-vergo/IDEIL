/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Document
import Ideil.Rt.CheckedWrite

/-!
# Documents on disk: load and save

`Document.load` and `Document.save` read and write the file behind a buffer through `Ideil.Rt.IO`.
They use the rules of `Ideil.Core.Document`:

* the final newline and the end-of-line sequence (one per document, `Document.decode`);
* the identity of the file recorded at load. It refuses to overwrite a file that changed on disk. It
  also refuses to overwrite a file that came into view at a path that the tab knew as empty;
* the load error, which refuses each save.

Each save writes through `Ideil.Rt.IO.writeChecked`. The names stay in the `Ideil.Core.Document`
namespace, so `d.save b` works on a document. The module is a project service because it does IO,
which the pure layers below it must not do.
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

/-- Loads `path` (`Document.decode`, `Decoded.doc`). A file that Lean reads as a different text
than the buffer (`Document.leanDiffers`) opens with a change to save. A missing file gives an empty
buffer. A file that cannot be read gives an empty
buffer with `loadError`. `Ideil.Rt.IO.readUser` reads the file, so no path stalls the caller.
These get an immediate answer, with the reason as the load error: a directory, a FIFO, a device,
a socket, a symbolic link loop. A file over `Ideil.Rt.IO.userFileMax` bytes also gets one. -/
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
      let x := decode raw
      return ((x.doc path displayName).withFile (Ideil.Rt.IO.Stat.fileId st), x.buf)
    catch e =>
      let loadError := some (← loadErrorText path e)
      return ({ path, displayName, existed := true, loadError }, {})

/-- The outcome of `save` when it did not throw. -/
inductive SaveResult where
  /-- Written. `d` is the document with the identity of the file written (`Document.saved`). It is
  not dirty, unless Lean reads the written text differently (`Document.encodeDiffers`). -/
  | saved (d : Document)
  /-- Nothing was written. The path holds a file that the document did not record (`found`). The
  file changed after it was loaded or last saved, or it came into view where there was none. -/
  | changedOnDisk (found : Found)

/-- True if `p` can name a file to write. Such a path is not empty, and it is not the `web:<n>` of a
web tab. It is also not the pseudo-name of a special tab (`<Welcome>`, `<Color Theme>`: `<…>`). -/
def isFilePath (p : System.FilePath) : Bool :=
  let s := p.toString
  let n := (p.fileName.getD s)
  !s.isEmpty && !(n.startsWith "<" && n.endsWith ">") && !s.startsWith "web:"

/-- Writes the buffer through `Ideil.Rt.IO.writeChecked`, against `recorded`. By default, `recorded`
is what `d` recorded at the load or the last save (`Document.recorded`). An answer of Overwrite
gives the file that the conflict found (`Recorded.ofFound`). These rules apply:

* when nothing is at the path, the file is created (with `create := false`, it is
  `changedOnDisk .absent` instead, and nothing is written);
* when the recorded file is there, it is replaced;
* any other file there is `changedOnDisk`, and nothing is written.

It throws, and writes nothing, in these cases:

* a path that is not the path of a file (`isFilePath`: a special tab is never written to disk
  under its pseudo-name);
* a document that failed to load;
* a path that holds no regular file (a folder, a dangling link), or a file that `writeChecked`
  refuses to write. -/
def save (d : Document) (b : Buffer) (recorded : Recorded := d.recorded) (create : Bool := true) :
    IO SaveResult := do
  unless isFilePath d.path do
    throw (IO.userError s!"{d.displayName} is not a file; nothing was written")
  if let some e := d.loadError then
    throw (IO.userError s!"{d.displayName} was not loaded ({e}); not overwriting it")
  let bytes := (encode b d.finalNewline d.crlf).toUTF8
  match ← Ideil.Rt.IO.writeChecked d.path bytes recorded create with
  | .written id =>
    return .saved ((d.saved b).withFile id)
  | .conflict found => return .changedOnDisk found
  | .refused why => throw (IO.userError s!"{d.displayName} {why}; nothing was written")

end Document

end Ideil.Core
