/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Ilean
import Ideil.Project.Tree
import LeanTests.Support

/-!
# What a folder IDEiL did not write can make it read

A downloaded folder is hostile input: its links may point anywhere. These readers never leave the
folder, whatever its links say:

1. The symbol index of Go to Symbol (`Ideil.Project.Ilean.packages`, `packageModules`): a
   `.lake/packages/<name>` or a `.lake/build/lib/lean` that links out of the folder is left out, so
   no `.ilean` file outside the folder is read.
2. Quick Open's ignore rules (`Ideil.Project.Tree.quickOpenRules`): a `.gitignore` that links out
   of the folder is not followed.

The end-to-end check of a hostile project in restricted mode (nothing runs, nothing outside the
folder is read, on every path that builds, elaborates, generates, serves or reads) is the GUI flow
`tests/gui/t1b.sh hostile`.
-/

namespace LeanTests.HostileFolder

open Ideil.Project
open LeanTests.Support (Check withRtTempDir)

/-- `ln -s target link`. -/
def link (target link : System.FilePath) : IO Unit :=
  discard <| Ideil.Rt.IO.runUngated
    { cmd := "/bin/ln", args := #["-s", target.toString, link.toString] }

/-- The checks of the module. -/
def run (check : Check) : IO Unit := withRtTempDir fun tmp => do
  let proj := tmp / "proj"
  let out := tmp / "outside"
  -- an outside package with a built module, and a package of the folder's own
  IO.FS.createDirAll (out / "pkg" / ".lake" / "build" / "lib" / "lean")
  IO.FS.writeFile (out / "pkg" / ".lake" / "build" / "lib" / "lean" / "Evil.ilean") "{}"
  IO.FS.createDirAll (out / "lib")
  IO.FS.writeFile (out / "lib" / "Far.ilean") "{}"
  IO.FS.createDirAll (proj / ".lake" / "packages" / "own" / ".lake" / "build" / "lib" / "lean")
  IO.FS.writeFile (proj / ".lake" / "packages" / "own" / ".lake" / "build" / "lib" / "lean" /
    "Own.ilean") "{}"
  link (out / "pkg") (proj / ".lake" / "packages" / "evil")
  IO.FS.createDirAll (proj / ".lake" / "build" / "lib")
  link (out / "lib") (proj / ".lake" / "build" / "lib" / "lean")
  let ps ← Ilean.packages proj
  check "hostile folder: a package that links out of the folder is not indexed"
    (ps.map (·.1) == #["", "own"]) s!"{ps.map (·.1)}"
  let own ← Ilean.packageModules "" proj
  check "hostile folder: a library folder that links out of the folder is not indexed"
    own.isEmpty s!"{own.size}"
  let mods ← Ilean.packageModules "own" (proj / ".lake" / "packages" / "own")
  check "hostile folder: the folder's own package is indexed" (mods.size == 1) s!"{mods.size}"
  -- a `.gitignore` that links to a file outside
  IO.FS.writeFile (out / "rules") "*.lean\n"
  link (out / "rules") (proj / ".gitignore")
  let rules ← Tree.quickOpenRules proj
  check "hostile folder: a .gitignore that links out of the folder is not read"
    (rules.size == Ignore.defaults.size) s!"{rules.size} {Ignore.defaults.size}"
  -- the same rules in a regular file are read
  IO.FS.removeFile (proj / ".gitignore")
  IO.FS.writeFile (proj / ".gitignore") "*.lean\n"
  let rules ← Tree.quickOpenRules proj
  check "hostile folder: the folder's own .gitignore is read"
    (rules.size > Ignore.defaults.size) s!"{rules.size}"

end LeanTests.HostileFolder
