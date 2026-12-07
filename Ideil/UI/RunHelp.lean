/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunWebTab
import Ideil.UI.Welcome
import Ideil.Core.Version

/-!
# The Help menu: the manual, the key reference, About

**Help: Documentation** (`helpDocs`) asks for the server of the manual (`AppJob.serveDocs`). The
shell finds the built site with `Project.Docs.locate`, and serves it with `Project.Serve` under the
key `docs`, so it runs next to a served blueprint.

* The answer (`AppMsg.docsServed`) opens the site in a web tab (IDEiL uses that tab again when one
  already shows it).
* The terminal shows the site in the standalone viewer (`AppJob.viewerOpen`), or otherwise in the
  browser, as Blueprint: Open does.
* When a web tab shows the manual (`docsTab?`), the command brings that tab forward on the page that
  it shows.
* The Documentation item of the activity bar (`PxSide.Item.docs`) runs the same command.

**Help: Proved Properties** (`helpProved`) opens the first page of the manual's Proved Properties
chapter directly (`RunHelp.provedPage`), with no other page of the manual on the way. A release
writes every page of that chapter from the verdict of its sealed build; the other pages are
documentation. In a release, the chapter opens at its own origin (`SiteState.chapterUrl?`,
`Serve.startChapter`, `ProvedChapter.release`), which answers only those pages, and the web tab
marks them (`State.chapterShown`). In every other build there is no such origin: the chapter opens
on the manual's server as an ordinary page, with no mark.

With the bundled books (`Project.Docs.sites`), the root of the server lists the manual (`manual/`)
and each book (`reference/`).

* Help: Documentation opens the manual itself (`RunHelp.manualPage`). Its front page has links to
  the books and to that listing.
* The **Open** of a bundled book in the Library shows its page (`helpDocsAt`).
* `helpManualAt` opens a page of the manual itself. For example, the "More in the viewer's guide"
  link of a generated site (`lean:help/marks`, `RunWebJump`) opens the guide page on what the marks
  mean (`RunHelp.marksPage`).

**Help: Key Reference** is the key reference (`Command.help`, alias `helpKeys`, the palette entry of
F1). `RunCore` runs it.

**Help: About IDEiL** (`helpAbout`) shows the product line and the version. On macOS, the About item
of the Help menu is the native About panel instead (`IdeilGui.Menu.ofTree`).
-/

namespace Ideil.UI

namespace RunHelp

/-- The title of the web tab for the manual. -/
def docsTitle : String := "IDEiL Documentation"

/-- The page of the manual below the URL of the documentation, when books are served with it. Then
the listing is the root. When IDEiL serves the manual alone, the manual is at the root. -/
def manualPage : String := "manual/"

/-- The first page of the Proved Properties chapter, below the root of the manual. A release writes
every page of that chapter from the verdict of its sealed build (`scripts/proved-pages.py`), and
the server gives them the strict policy (`Serve.Site.strict`). -/
def provedPage : String := "Proved-Properties/"

/-- The value of `SiteState.docsPage` that asks for the chapter's first page at the chapter's own
origin once the server answers (`State.helpProved`). -/
def chapterAsk : String := "chapter:"

/-- The guide page "What IDEiL's Marks Mean and Do Not Mean", below the root of the manual. -/
def marksPage : String := "User-Guide/What-IDEiL___s-Marks-Mean-and-Do-Not-Mean/"

/-- The start of a `SiteState.docsPage` that names a page of the manual itself. This works wherever
the manual is served: at the root, or under `manualPage` next to the books. -/
def inManual : String := "manual:"

/-- The path below the URL of the documentation of the page `page`, for the books served with the
manual. A page of the manual (`inManual`) is below `manualPage` when there are books. -/
def resolvePage (page : String) (books : List String) : String :=
  if page.startsWith inManual then
    (if books.isEmpty then "" else manualPage) ++ (page.drop inManual.length).toString
  else page

/-- The help topics to which a page can link (`lean:help/<topic>`), each with its page of the
manual. -/
def topicPage? : String → Option String
  | "marks" => some marksPage
  | _ => none

/-- The message of Help: About IDEiL. -/
def aboutMsg : String :=
  s!"{Welcome.productLine} · version {Ideil.version} · Help: Documentation opens the manual"

end RunHelp

namespace State

/-- The web tab that shows the manual (its `site` is the URL of the served manual), if one is open.
-/
def docsTab? (s : State) : Option WebTab := do
  let u ← s.site.docsUrl?
  s.webTabs.find? (·.site == u)

/-- Help: Documentation and the Documentation item of the activity bar (see the module doc). -/
def helpDocs (s : State) : State × Array Cmd :=
  match s.docsTab? with
  | some w => s.activateWebTab w.id none
  | none => (s.withMessage "Opening the IDEiL documentation…", #[.io .serveDocs])

/-- The page `page` of the documentation, a path below its URL (`reference/`, a bundled book). When
the documentation tab is open, it loads the page. Otherwise, IDEiL asks for the server, and shows
the page when the server answers (`SiteState.docsPage`). -/
def helpDocsAt (s : State) (page : String) : State × Array Cmd :=
  match s.docsTab?, s.site.docsUrl? with
  | some w, some u => s.activateWebTab w.id (some (u ++ page))
  | _, _ =>
    ({ s with site := { s.site with docsPage := page } }.withMessage
      "Opening the IDEiL documentation…", #[.io .serveDocs])

/-- The page `sub` of the manual, a path below the root of the manual (such as `RunHelp.marksPage`).
When the documentation tab is open, it loads the page. Otherwise, IDEiL asks for the server, and
shows the page when the server answers. -/
def helpManualAt (s : State) (sub : String) : State × Array Cmd :=
  match s.docsTab?, s.site.docsUrl? with
  | some w, some u =>
    let page := RunHelp.resolvePage (RunHelp.inManual ++ sub) s.site.docsBooks
    s.activateWebTab w.id (some (u ++ page))
  | _, _ =>
    ({ s with site := { s.site with docsPage := RunHelp.inManual ++ sub } }.withMessage
      "Opening the IDEiL documentation…", #[.io .serveDocs])

/-- The URL of the chapter's first page at the chapter's own origin `c`, with the books `books`. -/
def chapterFirst (c : String) (books : List String) : String :=
  c ++ RunHelp.resolvePage (RunHelp.inManual ++ RunHelp.provedPage) books

/-- Help: Proved Properties: the chapter's first page at its own origin (`SiteState.chapterUrl?`).
When the documentation tab is open, it loads the page there. Otherwise, IDEiL asks for the server,
and shows the page when the server answers (`RunHelp.chapterAsk`). -/
def helpProved (s : State) : State × Array Cmd :=
  match s.docsTab?, s.site.chapterUrl? with
  | some w, some c => s.activateWebTab w.id (some (chapterFirst c s.site.docsBooks))
  | _, _ =>
    ({ s with site := { s.site with docsPage := RunHelp.chapterAsk } }.withMessage
      "Opening the IDEiL documentation…", #[.io .serveDocs])

/-- `AppMsg.docsServed`: opens the manual at `url`, or tells why there is none. The page is one of
these:

* the chapter's first page at the chapter's own origin `chapter`, when Help: Proved Properties
  asked for it (`RunHelp.chapterAsk`);
* `SiteState.docsPage` below `url`, when a page was asked for;
* otherwise the manual itself: `RunHelp.manualPage` when `books`, the bundled books, are served with
  it, and otherwise the root. -/
def docsServedMsg (s : State) (url? : Option String) (err : String) (books : List String := [])
    (chapter : String := "") (pages : List String := []) : State × Array Cmd :=
  let ask := s.site.docsPage
  let page := if ask.isEmpty && !books.isEmpty then RunHelp.manualPage
    else RunHelp.resolvePage ask books
  let s := { s with site := { s.site with docsPage := "" } }
  match url? with
  | none => s.say err
  | some u =>
    let ch : Option String := if chapter.isEmpty then none else some chapter
    let s := { s with site := { s.site with docsUrl? := some u, docsBooks := books } }
    let s := { s with site := { s.site with chapterUrl? := ch,
                                            chapterPages := if ch.isSome then pages else [] } }
    -- without the chapter's own origin, the chapter's first page on the manual's (no mark)
    let v := if ask != RunHelp.chapterAsk then u ++ page
      else if chapter.isEmpty then chapterFirst u books
      else chapterFirst chapter books
    if s.isGui then s.openWebTab v RunHelp.docsTitle (reuse := (·.url.startsWith u)) (site := u)
    else (s.withMessage s!"Opening the documentation viewer: {s.siteShown v [u]}",
      #[.io (.viewerOpen v)])

end State

namespace RunHelp

/-- The commands of the Help menu. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c with
  | .helpDocs => some s.helpDocs
  | .helpProved => some s.helpProved
  | .helpAbout => some (s.say aboutMsg)
  | _ => none

end RunHelp

end Ideil.UI
