/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Recovery
import Ideil.Project.Session
import Ideil.Project.Tree
import Ideil.Project.Trust
import Ideil.UI.Launch
import LeanTests.Support.Check
import LeanTests.Support.TempDir

/-!
# The folder argument, however it is spelled

Run from `LeanTests/Gui.lean`'s `main` (`ideil-gui-test`; alone with
`IDEIL_TEST_UNITS=FolderArg.run`). `ideil DIR` and `ideil-gui DIR` take the folder through
`Ideil.UI.Launch.splitArgs` and `Ideil.Project.Tree.rootOfDir`, and everything kept per folder is
keyed on that root: the trust record (`Ideil.Project.Trust.canonical`), the recent projects
(`Ideil.Project.Tree.pushRecent`), the session file (`Ideil.Project.Session.canonical`) and the
recovery copies' workspace (`Ideil.Project.ConfigDir.canonical`, as `initialState` reads them).
Written as shell completion writes a folder (`DIR/`), with a `.` part (`DIR/.`), doubled
separators (`DIR//`) or relative (`./DIR`), the folder must give the same root and the same keys as
`DIR`, for a plain folder and for a Lake workspace.
-/

namespace LeanTests.FolderArg

open LeanTests.Support (Check withTempDir)
open Ideil.Project

/-- What is kept per folder for the folder argument `arg`: the root, the trust record's path, the
recent projects' entry, the session's key and the recovery copies' workspace. `none`: `arg` was
not taken as the folder. -/
def keysOf (arg : String) : IO (Option (List String)) := do
  let (root?, files) ← Ideil.UI.Launch.splitArgs [arg]
  let some d := root? | return none
  unless files.isEmpty do return none
  let root ← Tree.rootOfDir d
  let recent := (Tree.pushRecent #[] root).map (·.toString)
  return some [root.toString, ← Trust.canonical root, ",".intercalate recent.toList,
    ← Session.canonical root.toString, ← ConfigDir.canonical root.toString]

/-- `p` as a path relative to the current folder that starts with `./` (up to `/`, then down). -/
def dotRelative (p : System.FilePath) : IO String := do
  let cwd ← IO.currentDir
  let ups := (cwd.toString.splitOn "/").filter (!·.isEmpty) |>.map fun _ => ".."
  return "./" ++ "/".intercalate ups ++ p.toString

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := withTempDir fun t => do
  let plain := t / "plain"
  let lake := t / "lake"
  IO.FS.createDirAll plain
  IO.FS.createDirAll (lake / "Sub")
  IO.FS.writeFile (lake / "lakefile.toml") "name = \"x\"\n"
  IO.FS.writeFile (lake / "lean-toolchain") "leanprover/lean4:v4.36.0\n"
  for (what, d) in [("a plain folder", plain), ("a Lake workspace", lake)] do
    let base ← keysOf d.toString
    check s!"folder argument: {what} is taken as the folder" base.isSome s!"{base}"
    let rel ← dotRelative d
    let ds := d.toString
    for (label, form) in [("DIR/", ds ++ "/"), ("DIR/.", ds ++ "/."), ("DIR//", ds ++ "//"),
        ("DIR/./", ds ++ "/./"), ("./DIR", rel), ("./DIR/", rel ++ "/")] do
      let k ← keysOf form
      check s!"folder argument: {what} as {label}: the same root, trust record, recent entry, \
        session and recovery workspace" (k.isSome && k == base) s!"{form}: {k} vs {base}"
  -- a folder below a Lake workspace is that workspace, however the folder is spelled
  let sub ← keysOf ((lake / "Sub").toString ++ "/.")
  let top ← keysOf lake.toString
  check "folder argument: a folder inside a Lake workspace, spelled Sub/., is the workspace"
    (sub.isSome && sub == top) s!"{sub} vs {top}"

end LeanTests.FolderArg
