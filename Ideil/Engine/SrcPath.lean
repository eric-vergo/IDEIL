/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean.Util.Path
import Ideil.Rt.Sysroot

/-!
# Module → source file

Go-to-definition uses the `.lean` file of a module. The own `documentUriFromModule?` of Lean
searches `LEAN_SRC_PATH` and `IO.appDir/../src/lean`. For IDEiL, that is its own `bin` directory, so
each toolchain target is lost. Thus, `resolve?` searches roots that IDEiL selects:

1. `LEAN_SRC_PATH` from the environment;
2. the `lake env printenv LEAN_SRC_PATH` of the workspace (`SetupResult.srcPath`);
3. when Lake gave nothing: the workspace root and `.lake/packages/*`;
4. the `src/lean/lake` and `src/lean` of the sysroot.

`roots` puts the roots in that order. `IO.appDir` is never used.
-/

namespace Ideil.Engine.SrcPath

open System

/-- The first root that contains `mod` as a `.lean` file. The function tries each root alone with
`SearchPath.findModuleWithExt`. The function does not give it all the roots at one time. With all
the roots, that function stops at the first root that only has a directory with the name of the
package (`findWithExt`). -/
def resolve? (roots : Array FilePath) (mod : Lean.Name) : IO (Option FilePath) := do
  for r in roots do
    if let some p ← Lean.SearchPath.findModuleWithExt [r] "lean" mod then return some p
  return none

/-- Entries of a `:`-separated path variable, empty ones dropped. -/
def splitPath (s : String) : Array FilePath :=
  ((s.trimAscii.toString.splitOn SearchPath.separator.toString).filter (!·.isEmpty)).toArray.map
    (·: String → FilePath)

/-- The workspace root and every `ws.root/.lake/packages/*` directory. -/
def workspaceFallback (root : FilePath) : IO (Array FilePath) := do
  let mut out := #[root]
  let pkgs := root / ".lake" / "packages"
  if ← pkgs.isDir then
    let entries ← pkgs.readDir
    for e in entries.qsort (·.fileName < ·.fileName) do
      if ← e.path.isDir then out := out.push e.path
  return out

/-- Project part of the roots: Lake's `LEAN_SRC_PATH` when it printed one (relative
entries are relative to the workspace root), else `workspaceFallback`. -/
def projectRoots (root : FilePath) (lakeSrcPath : Array FilePath) : IO (Array FilePath) := do
  if lakeSrcPath.isEmpty then workspaceFallback root
  else return lakeSrcPath.map fun p => if p.isAbsolute then p else root / p

/-- The full search order: `LEAN_SRC_PATH` from the environment, then `project` (see `projectRoots`,
and `#[]` outside a workspace), then the sources of the sysroot. -/
def roots (project : Array FilePath := #[]) : IO (Array FilePath) := do
  let env := match ← IO.getEnv "LEAN_SRC_PATH" with
    | some s => splitPath s
    | none => #[]
  let sys ← Ideil.Rt.sysroot
  let mut out : Array FilePath := #[]
  for p in env ++ project ++ #[sys / "src" / "lean" / "lake", sys / "src" / "lean"] do
    unless out.contains p do out := out.push p
  return out

end Ideil.Engine.SrcPath
