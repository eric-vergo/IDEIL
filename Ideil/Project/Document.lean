/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Document
import Ideil.Rt.IO

/-!
# Documents on disk: load and save

`Document.load` and `Document.save` read and write the file behind a buffer through `Ideil.Rt.IO`,
with the rules of `Ideil.Core.Document` (final newline, CRLF, the modification time that refuses
to overwrite a file changed on disk, the load error that refuses to save at all). The names stay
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
      return ({ path, displayName, finalNewline := nl, existed := true, crlf,
                mtime := some (st.mtimeSec, st.mtimeNsec) }, b)
    catch e =>
      let loadError := some (← loadErrorText path e)
      return ({ path, displayName, existed := true, loadError }, {})

/-- The outcome of `save` when it did not throw. -/
inductive SaveResult where
  /-- Written; `d` is the document with its new modification time, no longer dirty. -/
  | saved (d : Document)
  /-- The file was modified on disk since it was loaded or last saved. -/
  | changedOnDisk

/-- Whether `p` can name a file to write: not empty, not a special tab's pseudo-name
(`<Welcome>`, `<Color Theme>`: `<…>`) and not a web tab's `web:<n>`. -/
def isFilePath (p : System.FilePath) : Bool :=
  let s := p.toString
  let n := (p.fileName.getD s)
  !s.isEmpty && !(n.startsWith "<" && n.endsWith ">") && !s.startsWith "web:"

/-- Write the buffer; creates the file if needed. Unless `force`, refuses when
the file's mtime differs from the one recorded at load / last save. Throws for a path that is
not a file's (`isFilePath`): whatever the caller, a special tab is never written to disk under
its pseudo-name. -/
def save (d : Document) (b : Buffer) (force : Bool := false) : IO SaveResult := do
  unless isFilePath d.path do
    throw (IO.userError s!"{d.displayName} is not a file; nothing was written")
  if let some e := d.loadError then
    throw (IO.userError s!"{d.displayName} was not loaded ({e}); not overwriting it")
  if !force && d.existed then
    let now ← mtimeOf d.path
    if now.isSome && now != d.mtime then return .changedOnDisk
  Ideil.Rt.IO.writeFile d.path (fromLf d.crlf (serialize b d.finalNewline))
  return .saved { d with existed := true, dirty := false, mtime := ← mtimeOf d.path }

end Document

end Ideil.Core
