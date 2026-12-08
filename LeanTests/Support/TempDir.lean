/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Hex
import Ideil.Rt.IO

/-!
# Temporary directories for tests

Temporary directories that are removed even when the test throws. Removal errors are ignored: a
cleanup must not turn a pass into a crash or hide the exception that ended the body.
-/

namespace LeanTests.Support

/-- `IO.FS.createTempDir` (the toolchain's, under `$TMPDIR`), passed to `f`, removed afterwards. -/
def withTempDir {α : Type} (f : System.FilePath → IO α) : IO α := do
  let dir ← IO.FS.createTempDir
  try f dir finally
    try IO.FS.removeDirAll dir catch _ => pure ()

/-- The same with `Ideil.Rt.IO.createTempDir` / `removeAll` (IDEiL's runtime). -/
def withRtTempDir {α : Type} (f : System.FilePath → IO α) : IO α := do
  let dir ← Ideil.Rt.IO.createTempDir
  try f dir finally
    try Ideil.Rt.IO.removeAll dir catch _ => pure ()

/-- A directory at a fixed path (created, removed first if left over from an earlier run), passed to
`f`, removed afterwards. -/
def withDirAt {α : Type} (dir : System.FilePath) (f : System.FilePath → IO α) : IO α := do
  if ← dir.pathExists then IO.FS.removeDirAll dir
  IO.FS.createDirAll dir
  try f dir finally
    try IO.FS.removeDirAll dir catch _ => pure ()

/-- 16 random lowercase hex digits (`IO.getRandomBytes`): a part of a scratch name that another run
does not pick, with no clock behind it. -/
def uniqueTag : IO String := do
  let b ← IO.getRandomBytes 8
  return Ideil.Core.Hex.hexLower (b.foldl (fun n x => n * 256 + x.toNat) 0) 16

end LeanTests.Support
