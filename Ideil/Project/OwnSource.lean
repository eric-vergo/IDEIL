/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.BlueprintAnchors

/-!
# IDEiL's own source

The manual's API reference links every module and declaration to its source with an
`ideil:source/<path>:<line>:<col>` link (`<path>` relative to the repository root, such as
`Ideil/Core/Buffer.lean`). Clicked in a web tab, the link opens that file read-only at that line.
This module says where IDEiL's own source is and which files such a link may open.

## Main definitions

* `locate`: the source tree, in this order:
  1. `IDEIL_SOURCE`: `off` turns the links off (`none`), any other value is the directory;
  2. next to the running executable in a bundle (`IDEiL.app/Contents/MacOS/IDEiL` →
     `Contents/Resources/src`, which `scripts/bundle-app.sh` fills, with its `MANIFEST`);
  3. the checkout a binary in `.lake/build/bin` was built from (three levels up).
  A directory counts only when it holds `Ideil.lean` and `lakefile.lean`.
* `relOk`: the paths a link may name: relative, no `..` part, not starting with `~`, no
  backslash or NUL, and a `.lean`, `.c`, `.m` or `.h` file.
* `resolve`: the file of a link: `relOk`, under the source tree once symbolic links are resolved
  (`BlueprintAnchors.within`), and existing; anything else is `none`.

These are the same rules as a blueprint's `lean:source` links (`BlueprintAnchors.resolveSource`)
with a different root: a project's links open files of the project and its packages, this
module's open files of IDEiL's source and nothing else. Both act only on a link the user clicked
(the web view's navigation check, `c/ideil_gui_webview5.m`).
-/

namespace Ideil.Project.OwnSource

open Ideil.Rt.IO

/-- The file types a link into IDEiL's source may open: Lean, C and Objective-C. -/
def extensions : List String := [".lean", ".c", ".m", ".h"]

/-- Whether `rel` is a path a link into IDEiL's source may name (see the module docstring). -/
def relOk (rel : String) : Bool :=
  !rel.isEmpty && !rel.startsWith "/" && !rel.startsWith "~" && !rel.contains '\\' &&
    !rel.contains '\x00' && !(rel.splitOn "/").contains ".." &&
    extensions.any (fun e => rel.endsWith e)

/-- Whether `dir` is an IDEiL source tree (it holds `Ideil.lean` and `lakefile.lean`). -/
def isTree (dir : System.FilePath) : IO Bool := do
  return (← fileExists (dir / "Ideil.lean")) && (← fileExists (dir / "lakefile.lean"))

/-- The candidate source trees next to an executable at `exe`: the bundle's resources, then the
checkout of `.lake/build/bin`. -/
def candidates (exe : System.FilePath) : List System.FilePath :=
  let dir := exe.parent.getD "."
  [dir / ".." / "Resources" / "src", dir / ".." / ".." / ".."]

/-- IDEiL's source tree, or `none` (see the module docstring). -/
def locate : IO (Option System.FilePath) := do
  if let some v ← getEnv "IDEIL_SOURCE" then
    if v == "off" then return none
    return if ← isTree v then some v else none
  let exe ← try IO.appPath catch _ => pure "."
  for c in candidates exe do
    -- the real path: tabs, the status bar and messages show `…/Resources/src/…`, not `MacOS/..`
    if ← isTree c then return some (← ConfigDir.canonical c.toString)
  return none

/-- The file a link's path `rel` opens under the source tree `root`, or `none` (see the module
docstring). -/
def resolve (root : System.FilePath) (rel : String) : IO (Option System.FilePath) := do
  if !relOk rel then return none
  let p := root / rel
  if (← fileExists p) && (← BlueprintAnchors.within root p) then return some p
  return none

end Ideil.Project.OwnSource
