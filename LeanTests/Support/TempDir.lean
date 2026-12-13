/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Hex
import Ideil.Rt.IO

/-!
# Temporary directories for tests

Temporary directories that are removed even when the test throws. Removal errors are ignored: a
cleanup must not turn a pass into a crash or hide the exception that ended the body. Every removal
is `Ideil.Rt.IO.removeAll`, which never follows a symbolic link: a link in the folder, or one put at
its path by another process, is removed itself, and what it names stays.
-/

namespace LeanTests.Support

/-- `IO.FS.createTempDir` (the toolchain's, under `$TMPDIR`), passed to `f`, removed afterwards
(`Ideil.Rt.IO.removeAll`). -/
def withTempDir {α : Type} (f : System.FilePath → IO α) : IO α := do
  let dir ← IO.FS.createTempDir
  try f dir finally
    try Ideil.Rt.IO.removeAll dir catch _ => pure ()

/-- The same with `Ideil.Rt.IO.createTempDir` / `removeAll` (IDEiL's runtime). -/
def withRtTempDir {α : Type} (f : System.FilePath → IO α) : IO α := do
  let dir ← Ideil.Rt.IO.createTempDir
  try f dir finally
    try Ideil.Rt.IO.removeAll dir catch _ => pure ()

/-- A directory at a fixed path, passed to `f`, removed afterwards. Whatever is at the path first (a
folder left over from an earlier run, a file, a link that another process put there) is removed
without following a link (`Ideil.Rt.IO.removeAll`). Then the folder is made new; this fails when
something is at the path again, so `f` always gets a real folder made by this call. -/
def withDirAt {α : Type} (dir : System.FilePath) (f : System.FilePath → IO α) : IO α := do
  try Ideil.Rt.IO.removeAll dir catch _ => pure ()
  if let some p := dir.parent then unless p.toString.isEmpty do IO.FS.createDirAll p
  IO.FS.createDir dir
  try f dir finally
    try Ideil.Rt.IO.removeAll dir catch _ => pure ()

/-- 16 random lowercase hex digits (`IO.getRandomBytes`): a part of a scratch name that another run
does not pick, with no clock behind it. -/
def uniqueTag : IO String := do
  let b ← IO.getRandomBytes 8
  return Ideil.Core.Hex.hexLower (b.foldl (fun n x => n * 256 + x.toNat) 0) 16

end LeanTests.Support
