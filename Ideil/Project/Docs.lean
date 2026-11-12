/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.IO

/-!
# Where the IDEiL manual is

The manual (the `manual/` Lake package, a Verso Manual site) is built into
`manual/_out/html-multi` and copied into the app bundle as `Contents/Resources/docs/html-multi`
(`scripts/bundle-app.sh`). Help: Documentation serves that directory in process
(`Ideil.Project.Serve`, key `Serve.docsKey`) and opens it in a web tab.

`locate` finds it, in this order:

1. `IDEIL_DOCS`: `off` turns the manual off (`none`), any other value is the site directory;
2. next to the running executable in a bundle (`IDEiL.app/Contents/MacOS/IDEiL` →
   `Contents/Resources/docs/html-multi`);
3. in the source tree, for a binary run from `.lake/build/bin` (`manual/_out/html-multi`).

A directory counts only when it holds an `index.html`.
-/

namespace Ideil.Project.Docs

open Ideil.Rt.IO

/-- Why `locate` found nothing, for the message the user sees. -/
inductive Missing where
  /-- `IDEIL_DOCS=off`. -/
  | off
  /-- `IDEIL_DOCS` names a directory without an `index.html`. -/
  | badEnv (dir : String)
  /-- Neither the bundle nor the source tree has a built manual. -/
  | notBuilt
deriving Repr, BEq, Inhabited

/-- The text of a `Missing` reason. -/
def Missing.message : Missing → String
  | .off => "The documentation is turned off (IDEIL_DOCS=off)"
  | .badEnv d => s!"No documentation at IDEIL_DOCS={d} (no index.html there)"
  | .notBuilt =>
    "The documentation is not built: run scripts/docs-build.sh (the app bundle ships it)"

/-- The candidate site directories next to an executable at `exe`: the bundle's resources, then
the source tree's build output. -/
def candidates (exe : System.FilePath) : List System.FilePath :=
  let dir := exe.parent.getD "."
  [dir / ".." / "Resources" / "docs" / "html-multi",
   dir / ".." / ".." / ".." / "manual" / "_out" / "html-multi"]

/-- Whether `dir` holds a site (an `index.html`). -/
def isSite (dir : System.FilePath) : IO Bool := fileExists (dir / "index.html")

/-- The manual's site directory, or why there is none (see the module doc). -/
def locate : IO (Except Missing System.FilePath) := do
  if let some v ← getEnv "IDEIL_DOCS" then
    if v == "off" then return .error .off
    return if ← isSite v then .ok v else .error (.badEnv v)
  let exe ← try IO.appPath catch _ => pure "."
  for c in candidates exe do
    if ← isSite c then return .ok c
  return .error .notBuilt

end Ideil.Project.Docs
