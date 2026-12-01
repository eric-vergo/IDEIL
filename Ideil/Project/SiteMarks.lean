/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.IO
import Ideil.UI.BlueprintFresh

/-!
# Whose rules a served site's marks follow

IDEiL serves a blueprint site: a written blueprint that the project built, or a site generated
from code. Then it reads the record of its generator that the site keeps. This is the Project Stats
page (`Project-Stats/index.html` below the root of the site). Its `data-bp-schema-version` tells if
the generator is the one whose "proved" rests on the two-checker replay
(`Ideil.UI.SiteMarks.ofStatsPage`). IDEiL reads the page with the bounded reader. A page that is
missing, too large or cannot be read is no record.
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

/-- True if a page of the site served from `dir` says that sources are different from the checked
build. The page is the Project Stats page, and the build is the one that its kernel replay checked
(`Ideil.UI.SiteMarks.sourcesChanged`). A page that is missing, too large or cannot be read says
nothing about it. -/
def sourcesChanged (dir : System.FilePath) : IO Bool := do
  match ← (try Ideil.Rt.IO.readUser (statsPage dir) pageMax catch _ => pure (.refused .dir)) with
  | .ok b _ => return (String.fromUTF8? b).any Ideil.UI.SiteMarks.sourcesChanged
  | _ => return false

end Ideil.Project.SiteMarks
