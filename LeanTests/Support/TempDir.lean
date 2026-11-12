/-
Copyright (c) 2026 Eric Vergo. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo
-/
import Ideil.Rt.IO

/-! Round 6 B4: temporary directories that are removed even when the test throws. Before, 26
`createTempDir`s were cleaned up by a `removeDirAll` at the end of the `run` (skipped by an
exception) and five were never removed. Removal errors are ignored: a cleanup must not turn a pass
into a crash or hide the exception that ended the body. -/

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

end LeanTests.Support
