/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.IO
import Ideil.UI.BlueprintFresh

/-!
# Whose rules a served site's marks follow

When IDEiL serves a blueprint site (a written blueprint the project built, or a site generated
from code), it reads the site's own record of its generator: the Project Stats page
(`Project-Stats/index.html` below the site's root), whose `data-bp-schema-version` says whether
the generator is the one whose "proved" rests on the two-checker replay
(`Ideil.UI.SiteMarks.ofStatsPage`). The page is read with the bounded reader; one that is missing,
too large or unreadable is no record.
-/

namespace Ideil.Project.SiteMarks

/-- The Project Stats page of the site served from `dir`. -/
def statsPage (dir : System.FilePath) : System.FilePath := dir / "Project-Stats" / "index.html"

/-- The most bytes of the Project Stats page read (a larger page is no record). -/
def pageMax : Nat := 16 * 1024 * 1024

/-- What the site served from `dir` says of its marks (`Ideil.UI.SiteMarks`). -/
def read (dir : System.FilePath) : IO Ideil.UI.SiteMarks := do
  let unread : Ideil.UI.SiteMarks := .unknown "its Project Stats page could not be read"
  match ← (try Ideil.Rt.IO.readUser (statsPage dir) pageMax catch _ => pure (.refused .dir)) with
  | .absent => return Ideil.UI.SiteMarks.ofStatsPage none
  | .refused _ => return unread
  | .ok b _ =>
    match String.fromUTF8? b with
    | some html => return Ideil.UI.SiteMarks.ofStatsPage (some html)
    | none => return unread

/-- Whether the Project Stats page of the site served from `dir` says that sources differ from
the build its kernel replay checked (`Ideil.UI.SiteMarks.sourcesChanged`); a page that is missing,
too large or unreadable says nothing of it. -/
def sourcesChanged (dir : System.FilePath) : IO Bool := do
  match ← (try Ideil.Rt.IO.readUser (statsPage dir) pageMax catch _ => pure (.refused .dir)) with
  | .ok b _ => return (String.fromUTF8? b).any Ideil.UI.SiteMarks.sourcesChanged
  | _ => return false

end Ideil.Project.SiteMarks
