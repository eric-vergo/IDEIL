/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunWebTab
import Ideil.UI.Welcome
import Ideil.Core.Version

/-!
# The Help menu: the manual, the key reference, About

* **Help: Documentation** (`helpDocs`) asks for the manual's server (`AppJob.serveDocs`: the
  shell finds the built site with `Project.Docs.locate` and serves it with `Project.Serve` under
  the key `docs`, so it runs beside a served blueprint). The answer (`AppMsg.docsServed`) opens
  the site in a web tab (reused when one already shows it); the terminal shows it in the
  standalone viewer (`AppJob.viewerOpen`), else the browser, as Blueprint: Open does. While a web
  tab shows the manual (`docsTab?`), the command brings that tab forward on the page it shows. The
  activity bar's Documentation item (`PxSide.Item.docs`) runs the same command. With the bundled
  books (`Project.Docs.sites`) the server's root lists the manual (`manual/`) and each book
  (`reference/`); Help: Documentation opens the manual itself (`RunHelp.manualPage`), whose front
  page links the books and that listing; the Library's **Open** of a bundled book shows its page
  (`helpDocsAt`). A page of the manual itself is opened with `helpManualAt`: a generated site's
  "More in the viewer's guide" link (`lean:help/marks`, `RunWebJump`) opens the guide page on what
  the marks mean (`RunHelp.marksPage`).
* **Help: Key Reference** is the key reference (`Command.help`, alias `helpKeys`; F1's palette
  entry), run by `RunCore`.
* **Help: About IDEiL** (`helpAbout`) shows the product line and the version. On macOS the Help
  menu's About item is the native About panel instead (`IdeilGui.Menu.ofTree`).
-/

namespace Ideil.UI

namespace RunHelp

/-- The web tab's title for the manual. -/
def docsTitle : String := "IDEiL Documentation"

/-- The manual's page below the documentation's URL when books are served with it (the listing
is the root then); the manual alone is served at the root. -/
def manualPage : String := "manual/"

/-- The guide page "What IDEiL's Marks Mean and Do Not Mean", below the manual's root. -/
def marksPage : String := "User-Guide/What-IDEiL___s-Marks-Mean-and-Do-Not-Mean/"

/-- The start of a `SiteState.docsPage` that names a page of the manual itself, wherever the
manual is served (at the root, or under `manualPage` beside the books). -/
def inManual : String := "manual:"

/-- The path below the documentation's URL of the asked-for page `page`, given the books served
with the manual: a page of the manual (`inManual`) is below `manualPage` when there are books. -/
def resolvePage (page : String) (books : List String) : String :=
  if page.startsWith inManual then
    (if books.isEmpty then "" else manualPage) ++ (page.drop inManual.length).toString
  else page

/-- The help topics a page can link to (`lean:help/<topic>`), each with its page of the manual. -/
def topicPage? : String → Option String
  | "marks" => some marksPage
  | _ => none

/-- The message of Help: About IDEiL. -/
def aboutMsg : String :=
  s!"{Welcome.productLine} · version {Ideil.version} · Help: Documentation opens the manual"

end RunHelp

namespace State

/-- The web tab showing the manual (its `site` is the served manual's URL), if one is open. -/
def docsTab? (s : State) : Option WebTab := do
  let u ← s.site.docsUrl?
  s.webTabs.find? (·.site == u)

/-- Help: Documentation and the activity bar's Documentation item (see the module doc). -/
def helpDocs (s : State) : State × Array Cmd :=
  match s.docsTab? with
  | some w => s.activateWebTab w.id none
  | none => (s.withMessage "Opening the IDEiL documentation…", #[.io .serveDocs])

/-- The documentation's page `page` (a path below its URL: `reference/`, a bundled book): the
documentation's tab loads it when one is open, else the server is asked for and the page shown
when it answers (`SiteState.docsPage`). -/
def helpDocsAt (s : State) (page : String) : State × Array Cmd :=
  match s.docsTab?, s.site.docsUrl? with
  | some w, some u => s.activateWebTab w.id (some (u ++ page))
  | _, _ =>
    ({ s with site := { s.site with docsPage := page } }.withMessage
      "Opening the IDEiL documentation…", #[.io .serveDocs])

/-- The page `sub` of the manual (a path below the manual's root, such as
`RunHelp.marksPage`): the documentation's tab loads it when one is open, else the server is asked
for and the page shown when it answers. -/
def helpManualAt (s : State) (sub : String) : State × Array Cmd :=
  match s.docsTab?, s.site.docsUrl? with
  | some w, some u =>
    let page := RunHelp.resolvePage (RunHelp.inManual ++ sub) s.site.docsBooks
    s.activateWebTab w.id (some (u ++ page))
  | _, _ =>
    ({ s with site := { s.site with docsPage := RunHelp.inManual ++ sub } }.withMessage
      "Opening the IDEiL documentation…", #[.io .serveDocs])

/-- `AppMsg.docsServed`: open the manual at `url` (at `SiteState.docsPage` below it when one was
asked for, else the manual itself: `RunHelp.manualPage` when `books`, the bundled books, are
served with it, the root otherwise), or say why there is none. -/
def docsServedMsg (s : State) (url? : Option String) (err : String) (books : List String := []) :
    State × Array Cmd :=
  let page := if s.site.docsPage.isEmpty && !books.isEmpty then RunHelp.manualPage
    else RunHelp.resolvePage s.site.docsPage books
  let s := { s with site := { s.site with docsPage := "" } }
  match url? with
  | none => s.say err
  | some u =>
    let s := { s with site := { s.site with docsUrl? := some u, docsBooks := books } }
    let v := u ++ page
    if s.isGui then s.openWebTab v RunHelp.docsTitle (reuse := (·.url.startsWith u)) (site := u)
    else (s.withMessage s!"Opening the documentation viewer: {s.siteShown v [u]}",
      #[.io (.viewerOpen v)])

end State

namespace RunHelp

/-- The Help menu's commands. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c with
  | .helpDocs => some s.helpDocs
  | .helpAbout => some (s.say aboutMsg)
  | _ => none

end RunHelp

end Ideil.UI
