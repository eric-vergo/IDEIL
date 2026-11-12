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
3. in an `IDEiL.app` beside the executable (the terminal `ideil` that `scripts/bundle-app.sh`
   writes next to the app, `dist/ideil`);
4. in the source tree, for a binary run from `.lake/build/bin` (`manual/_out/html-multi`);
5. in an installed app: `/Applications/IDEiL.app`, then `~/Applications/IDEiL.app`.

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
  /-- No candidate directory (`candidates`) holds a manual. -/
  | notBuilt
deriving Repr, BEq, Inhabited

/-- The text of a `Missing` reason. -/
def Missing.message : Missing → String
  | .off => "The documentation is turned off (IDEIL_DOCS=off)"
  | .badEnv d => s!"No documentation at IDEIL_DOCS={d} (no index.html there)"
  | .notBuilt =>
    "No IDEiL manual found: it comes with IDEiL.app; install the app in /Applications " ++
      "(or next to this program), or set IDEIL_DOCS to its Contents/Resources/docs/html-multi " ++
      "folder"

/-- The manual inside an app bundle at `app`. -/
def inApp (app : System.FilePath) : System.FilePath :=
  app / "Contents" / "Resources" / "docs" / "html-multi"

/-- The candidate site directories for an executable at `exe` and the home directory `home`, in
`locate`'s order: the bundle's resources, an `IDEiL.app` beside the executable, the source tree's
build output, `/Applications/IDEiL.app`, `~/Applications/IDEiL.app` (with a home). -/
def candidates (exe : System.FilePath) (home : Option String := none) : List System.FilePath :=
  let dir := exe.parent.getD "."
  [dir / ".." / "Resources" / "docs" / "html-multi",
   inApp (dir / "IDEiL.app"),
   dir / ".." / ".." / ".." / "manual" / "_out" / "html-multi",
   inApp "/Applications/IDEiL.app"] ++
  (home.toList.map fun h => inApp (System.FilePath.mk h / "Applications" / "IDEiL.app"))

/-- Whether `dir` holds a site (an `index.html`). -/
def isSite (dir : System.FilePath) : IO Bool := fileExists (dir / "index.html")

/-- The manual's site directory, or why there is none (see the module doc). -/
def locate : IO (Except Missing System.FilePath) := do
  if let some v ← getEnv "IDEIL_DOCS" then
    if v == "off" then return .error .off
    return if ← isSite v then .ok v else .error (.badEnv v)
  let exe ← try IO.appPath catch _ => pure "."
  for c in candidates exe (← getEnv "HOME") do
    if ← isSite c then return .ok c
  return .error .notBuilt

end Ideil.Project.Docs
