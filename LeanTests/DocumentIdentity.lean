/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Engines
import LeanTests.Support.Check
import LeanTests.Support.Permits
import LeanTests.Support.TempDir

/-!
# A document has one identity

Run from `LeanTests/Engine.lean`'s `main` (`ideil-engine-test`, alone with `--document-identity`).
A file has one physical path (`Ideil.Rt.IO.physicalPath`) and one URI, whatever spelling of the path
names it (`paths`).
-/

namespace LeanTests.DocumentIdentity

open Ideil.Engine Ideil.Project
open LeanTests.Support (Check permit withTempDir)

/-! ## Files -/

/-- Makes the symbolic link `link` that leads to `target`, in place of a link that is there. -/
def linkTo (target : String) (link : System.FilePath) : IO Unit := do
  let r ← IO.Process.output { cmd := "ln", args := #["-sfn", target, link.toString] }
  unless r.exitCode == 0 do throw (IO.userError s!"ln -s {target} {link}: {r.stderr}")

/-- A lakefile with the libraries `libs`: the name of each, and its `autoImplicit`. -/
def lakefile (libs : Array (String × Bool)) : String :=
  libs.foldl (init := "name = \"identity\"\n") fun s (lib, auto) =>
    s ++ s!"\n[[lean_lib]]\nname = \"{lib}\"\nleanOptions = \{ autoImplicit = {auto} }\n"

/-- A project at `root` with the libraries `libs` (`lakefile`) and the files `files`: the name and
the text of each. -/
def project (root : System.FilePath) (libs : Array (String × Bool))
    (files : Array (String × String) := #[]) : IO Unit := do
  IO.FS.createDirAll root
  IO.FS.writeFile (root / "lakefile.toml") (lakefile libs)
  IO.FS.writeFile (root / "lean-toolchain") s!"{ideilToolchain}\n"
  for (n, t) in files do IO.FS.writeFile (root / n) t

/-! ## Engines -/

/-- The two engines, created as the editor and the engine program create them. -/
def kinds : Array (String × (System.FilePath → IO (Engine × ProjectInfo))) := #[
  ("embedded", fun f => do createEmbedded (← permit .engine) f),
  ("supervised", fun f => do createSupervised (← permit .engine) f (interp := false))]

/-- `act` with a new engine for `file` that Lake is asked for afresh: the answers kept for the
project are dropped first, as the editor drops them for a restart. -/
def withEngine {α : Type} (make : System.FilePath → IO (Engine × ProjectInfo))
    (file : System.FilePath) (act : Engine → ProjectInfo → IO α) : IO α := do
  if let some ws ← engineWorkspace? file then invalidate ws.root
  let (eng, info) ← make file
  try act eng info finally eng.shutdown

/-- The messages of `eng` once it is idle. It throws when the engine is not idle within 120 s, so no
check reads the messages of an elaboration that did not end. -/
def settled (eng : Engine) : IO (Array String) := do
  unless ← eng.waitIdle 120000 do throw (IO.userError "the engine was not idle within 120 s")
  return (← eng.diagnostics).map (·.message.trimAscii.toString)

/-- Whether some message contains `s`. -/
def mentions (ms : Array String) (s : String) : Bool := ms.any fun m => (m.splitOn s).length > 1

/-! ## Paths -/

/-- The physical path and the URI. -/
def paths (check : Check) : IO Unit := withTempDir fun tmp => do
  let tmp ← IO.FS.realPath tmp
  IO.FS.createDirAll (tmp / "tool" / "sub")
  IO.FS.writeFile (tmp / "tool" / "Doc.lean") ""
  linkTo "tool" (tmp / "linked")
  linkTo "tool/sub" (tmp / "inner")
  linkTo "Doc.lean" (tmp / "tool" / "Alias.lean")
  linkTo "nowhere" (tmp / "dangling")
  let same (what : String) (f : System.FilePath → IO System.FilePath)
      (cases : Array (String × String)) : IO Unit := do
    for (given, want) in cases do
      let got ← f s!"{tmp}{given}"
      check s!"{what}: {given}" (got == (s!"{tmp}{want}" : System.FilePath)) s!"{got}"
  same "physical path" Ideil.Rt.IO.physicalPath #[
    ("/tool/Doc.lean", "/tool/Doc.lean"), ("/tool/./Doc.lean", "/tool/Doc.lean"),
    ("/tool/sub/../Doc.lean", "/tool/Doc.lean"), ("//linked//Doc.lean", "/tool/Doc.lean"),
    ("/inner/../Doc.lean", "/tool/Doc.lean"), ("/linked/Alias.lean", "/tool/Doc.lean"),
    ("/linked/New.lean", "/tool/New.lean"), ("/inner/a/b/New.lean", "/tool/sub/a/b/New.lean"),
    ("/dangling", "/dangling")]
  let nul : System.FilePath := s!"{tmp}/tool/Doc.lean\u0000x"
  check "physical path: one that holds a NUL is not cut there"
    ((← Ideil.Rt.IO.physicalPath nul) == nul) ""
  check "physical path: a path below the root that is not there"
    ((← Ideil.Rt.IO.physicalPath "/no-such-folder/A.lean") == "/no-such-folder/A.lean") ""
  let cwd ← IO.currentDir
  check "physical path: a relative path is taken from the current folder"
    ((← Ideil.Rt.IO.physicalPath "lean-toolchain") == (← IO.FS.realPath (cwd / "lean-toolchain")))
    ""
  -- a file's address does not change when its first save makes it
  let new := tmp / "linked" / "New.lean"
  let before ← pathToUri new
  IO.FS.writeFile new ""
  let after ← pathToUri new
  check "document address: a new file in a linked folder keeps it when its first save makes it"
    (before == after && after == System.Uri.pathToUri (tmp / "tool" / "New.lean"))
    s!"{before} {after}"

/-- Every check. -/
def run (check : Check) : IO Unit := paths check

end LeanTests.DocumentIdentity
