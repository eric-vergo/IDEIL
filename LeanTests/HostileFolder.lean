/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.CodeSiteStatements
import Ideil.Project.Ilean
import Ideil.Project.Tree
import LeanTests.Support.TempDir
import LeanTests.Support.Events
import LeanTests.Support.Check

/-!
# What a folder IDEiL did not write can make it read

A downloaded folder is hostile input: its links may point anywhere. These readers never leave the
folder, whatever its links say:

1. The symbol index of Go to Symbol (`Ideil.Project.Ilean.packages`, `packageModules`): a
   `.lake/packages/<name>` or a `.lake/build/lib/lean` that links out of the folder is left out, so
   no `.ilean` file outside the folder is read.
2. Quick Open's ignore rules (`Ideil.Project.Tree.quickOpenRules`): a `.gitignore` that links out
   of the folder is not followed.

3. The TeX files of a leanblueprint folder (`Ideil.Project.CodeSiteStatements.texFilesRead`): a
   link out of the blueprint folder and an `\input` of a path outside it are not read. The same
   call with the test build's one-gate-open switch set to `tex` reads them: the check that says
   "nothing outside was read" can fail, which the GUI flow cannot show for this gate (the reducer
   asks for no macros in a restricted folder).

The end-to-end check of a hostile project in restricted mode (nothing runs, nothing outside the
folder is read, on every path that builds, elaborates, generates, serves or reads) is the GUI flow
`tests/gui/app-flows.sh hostile`.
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
  -- a blueprint whose TeX files reach outside: by a link, and by an absolute `\input`
  let bp := proj / "blueprint"
  IO.FS.createDirAll (bp / "src" / "macros")
  IO.FS.writeFile (out / "secret.tex") "\\newcommand{\\Secret}{s}\n"
  IO.FS.writeFile (bp / "src" / "web.tex")
    s!"\\input\{macros/common}\n\\input\{{out / "secret"}}\n"
  link (out / "secret.tex") (bp / "src" / "macros" / "common.tex")
  let b : LatexBlueprint :=
    { root := proj, dir := bp, srcDir := bp / "src", marker := bp / "src" / "web.tex" }
  let outside (fs : Array (String × String)) : Bool :=
    fs.any fun (p, t) => (p.splitOn "secret.tex").length > 1 || (t.splitOn "Secret").length > 1
  let closed ← CodeSiteStatements.texFilesRead b
  check "hostile folder: a blueprint's TeX files outside its folder are not read"
    (!outside closed && closed.size == 1) s!"{closed.map (·.1)}"
  -- the same with the gate open (the test build's switch): the detector above fires
  let old ← Ideil.Rt.TestHooks.table.get
  let read (h : Ideil.Rt.TestHooks.Hook) : IO (Option String) :=
    if h == .trustHole then pure (some "tex") else
      match old with
      | some t => t.read h
      | none => pure none
  Ideil.Rt.TestHooks.table.set (some { read, names := (old.map (·.names)).getD #[] })
  let opened ← try CodeSiteStatements.texFilesRead b finally Ideil.Rt.TestHooks.table.set old
  check "hostile folder: with the tex gate open the same check sees the outside file read"
    (outside opened) s!"{opened.map (·.1)}"
  -- the blueprint gate (the site generator, the extraction, blueprint builds): refused for a
  -- restricted folder; with that gate open (the test build's switch) the same question is allowed
  let closedBp ← Ideil.Project.Trust.lets .restricted .blueprint
  check "hostile folder: a restricted folder's blueprint builds are refused" (!closedBp) ""
  let readBp (h : Ideil.Rt.TestHooks.Hook) : IO (Option String) :=
    if h == .trustHole then pure (some "blueprint") else
      match old with
      | some t => t.read h
      | none => pure none
  Ideil.Rt.TestHooks.table.set (some { read := readBp, names := (old.map (·.names)).getD #[] })
  let openedBp ← try Ideil.Project.Trust.lets .restricted .blueprint
    finally Ideil.Rt.TestHooks.table.set old
  check "hostile folder: with the blueprint gate open the same check sees the build allowed"
    openedBp ""

end LeanTests.HostileFolder
