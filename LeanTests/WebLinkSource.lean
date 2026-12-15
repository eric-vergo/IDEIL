/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Script
import LeanTests.Support.TempDir
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.ScratchpadPanel
import Ideil.UI.Panel
import Ideil.UI.WebPolicy

/-!
# Where a web page comes from, and what its links and addresses may do

Run from `LeanTests/Gui.lean`'s `main`, through the reducer.

1. **The rules** (`model`): `WebSource.of` on the documentation server's base (a bundled book, the
   manual, the listing), a blueprint's base, a look-alike token, a path that climbs out of a book,
   an internet page and a file; `WebSource.allows`; `WebScheme.verdict` and `WebScheme.navOk` on
   http, https, mailto, `file:`, `data:` and a local application's scheme.
2. **Open in Scratchpad** (`scratch`): a pressed `lean:scratch/` link from `https://example.org/page`
   (or a file, the manual or a blueprint) leaves the input empty and the message says why; from a
   bundled book's page it fills the input without moving the focus, the code shown from its first
   characters with its lines; from a detached tab no window is raised; Enter alone does not run it,
   the Run button does, and so does Enter once it was edited; it gets no recovery copy.
3. **Jumps** (`jumps`): `lean:decl`, `lean:source` and `ideil:source` act from IDEiL's own pages
   (the manual, a blueprint) and are refused, with the reason, from an internet page or a file; a
   page whose navigation to another page is under way counts as both pages.
4. **Addresses** (`addresses`): Open in Browser and a page's link outside open only http, https and
   mailto; a page's navigation to another scheme is refused and the tab shows its page again, also
   when only the commit or the end of its load is reported, and its title is not taken, also when
   it comes after the tab's own page loaded (a title names the page it was read from); a
   redirect of IDEiL's own load of an internet page is followed in the tab; a page of a served site
   cannot leave it without a press; the terminal viewer's links carry their pages and its `Lean`
   button shows no token.
5. **The terminal editor's viewer window** (`viewer`, `RunWebTab.viewerStep`): it refuses what a
   web tab refuses, at a navigation's report, its commit or its load's end, by loading its page
   again, and that address never becomes its page; a page a tab may show is followed; a jump goes
   out only after a press and names the page shown; the close of its window ends it.
-/

namespace LeanTests.WebLinkSource

open Ideil.Core Ideil.Term Ideil.UI LeanTests.Support

/-- The documentation server's base (port, 32 hex characters of token). -/
def docs : String := "http://127.0.0.1:41234/0123456789abcdef0123456789abcdef/"

/-- A blueprint server's base. -/
def bp : String := "http://127.0.0.1:41999/fedcba9876543210fedcba9876543210/"

/-- A page of the bundled Reference. -/
def bookPage : String := docs ++ "reference/Terms/#ex"

/-- The web event `kind` of tab `id`. -/
def ev (kind arg : String) (id : Nat := 1) : Event := .app (.webEvent kind id arg)

/-- A press in tab `id`'s page, as the native view reports it. -/
def pressEv (id : Nat := 1) : Event := ev "focus" "page" id

/-- A book's code: two commands over three lines, the first one long. -/
def code : String :=
  "#eval IO.println \"first command of the page\" -- a long first line the row starts with\n" ++
  "theorem t : True := by\n  trivial"

/-- `lean:scratch/` with `code`. -/
def scratchLink : String := Scratch.linkPrefix ++ Url.percentEncode code

/-- A GUI state on a Lean file with the documentation and a blueprint served, and a web tab on
`url` (tab 1; beside the file when `side`). -/
def withTab (url : String) (side : Bool := false) : State :=
  let s := ScratchpadPanel.gui "def a := 1\n"
  let s := { s with site := { s.site with docsUrl? := some docs, docsBooks := ["reference"],
                                          url? := some bp } }
  let (s, _) := s.openWebTab url "Page" (side := side)
  -- the page loaded: IDEiL's own load is over
  (update (update s (.tick 10_000)).1 (ev "done" url)).1

/-- Whether the commands ask for declaration `n`. -/
def finds (cs : Array Cmd) (n : String) : Bool :=
  hasJob cs fun | .findDecl _ m => m == n | _ => false

/-- Whether the commands open a source position or IDEiL's own source. -/
def opensSource (cs : Array Cmd) : Bool :=
  hasJob cs fun | .findSource .. => true | .findOwnSource .. => true | _ => false

/-- Part 1. -/
def model (check : Check) : IO Unit := do
  let of (u : String) := WebSource.of u (some docs) ["reference"] [bp]
  check "web source: a page of a bundled book served by the documentation server is a book"
    (of bookPage == .book && of (docs ++ "reference/") == .book) ""
  check "web source: the manual and the listing are IDEiL's own, not a book"
    (of (docs ++ "manual/Guide/") == .ownSite && of docs == .ownSite &&
      of (docs ++ "referencex/a") == .ownSite && of (docs ++ "reference") == .ownSite) ""
  check "web source: a path that climbs out of the book is not the book"
    (of (docs ++ "reference/../manual/x") == .ownSite &&
      of (docs ++ "reference/%2e%2E/manual/x") == .ownSite) ""
  check "web source: a blueprint's page is IDEiL's own"
    (of (bp ++ "Chapter-One/") == .ownSite) ""
  check "web source: another token, port or host on 127.0.0.1 is elsewhere"
    (of "http://127.0.0.1:41234/0123456789abcdef0123456789abcdee/reference/a" == .elsewhere &&
      of "http://127.0.0.1:41235/0123456789abcdef0123456789abcdef/reference/a" == .elsewhere &&
      of (docs.dropEnd 1).toString == .ownSite) ""
  check "web source: an internet page, a file and a lean: address are elsewhere"
    (of "https://example.org/page" == .elsewhere && of "file:///tmp/book.html" == .elsewhere &&
      of "lean:decl/X" == .elsewhere) ""
  check "web source: without the documentation served nothing is a book"
    (WebSource.of bookPage none [] [] == .elsewhere) ""
  check "web source: scratch only from a book, jumps from IDEiL's own pages"
    (WebSource.allows .book true && !WebSource.allows .ownSite true &&
      !WebSource.allows .elsewhere true && WebSource.allows .ownSite false &&
      WebSource.allows .book false && !WebSource.allows .elsewhere false) ""
  let pg := "https://example.org/a"
  check "web scheme: http(s) on the page's origin loads in the tab, another goes outside"
    (WebScheme.verdict "https://example.org/b" pg == .inTab &&
      WebScheme.verdict "https://EXAMPLE.org:443/b" pg == .inTab &&
      WebScheme.verdict "http://example.org/b" pg == .outside &&
      WebScheme.verdict "https://other.example/" pg == .outside &&
      WebScheme.verdict "mailto:a@example.org" pg == .outside) ""
  check "web scheme: any other scheme is refused"
    (WebScheme.verdict "file:///etc/hosts" pg == .refuse &&
      WebScheme.verdict "vnc://127.0.0.1:1" pg == .refuse &&
      WebScheme.verdict "data:text/html,x" pg == .refuse &&
      WebScheme.verdict "x-app:open" pg == .refuse && WebScheme.verdict "" pg == .refuse) ""
  check "web scheme: outside IDEiL only http, https and mailto"
    (WebScheme.outsideOk "https://a/" && WebScheme.outsideOk "HTTP://a/" &&
      WebScheme.outsideOk "mailto:x@y" && !WebScheme.outsideOk "file:///Applications/X.app" &&
      !WebScheme.outsideOk "smb://h/s" && !WebScheme.outsideOk "ssh://h") ""
  check "web scheme: a page's own navigation loads http(s), about:, and files from a file"
    (WebScheme.navOk "https://a/x" pg && WebScheme.navOk "about:blank" pg &&
      !WebScheme.navOk "file:///etc/hosts" pg && !WebScheme.navOk "vnc://h" pg &&
      !WebScheme.navOk "data:text/html,x" pg &&
      WebScheme.navOk "file:///tmp/b.html" "file:///tmp/a.html" &&
      !WebScheme.navOk "vnc://h" "file:///tmp/a.html") ""

/-- The screen rows of `s`. -/
def screenRows (s : State) : List String :=
  let scr := render s s.cols s.rows
  (List.range s.rows).map scr.rowText

/-- Part 2. -/
def scratch (check : Check) : IO Unit := do
  -- refused from anywhere but a book
  for (what, url) in [("https://example.org/page", "https://example.org/page"),
      ("a file", "file:///tmp/fx-page.html"), ("the manual", docs ++ "manual/"),
      ("a blueprint", bp ++ "Chapter-One/")] do
    let s := withTab url
    let (r, c) := evs s [pressEv, ev "jump" scratchLink]
    check s!"a pressed scratch link from {what}: the input stays empty and the message says why"
      (r.scratch.input.isEmpty && !r.scratch.fromPage && r.navReq?.isNone &&
        r.message.startsWith "Only the books that come with IDEiL can put code")
      s!"{r.message} {c.size}"
  -- from a book: filled, the focus kept
  let s := withTab bookPage
  let (r, c) := evs s [pressEv, ev "jump" scratchLink]
  check "a pressed scratch link from a book's page fills the input, marked as the page's"
    (r.scratch.input == code && r.scratch.fromPage && r.scratch.cursor == 0 &&
      r.panel.tab == .scratch && r.build.visible) s!"{r.scratch.input}"
  check "the fill moves no focus: the web tab keeps it, no window is raised"
    (r.focus == s.focus && r.cur.kind.isWeb && r.focus != .panel &&
      !hasJob c fun | .webTabGo _ _ => true | _ => false) s!"{repr r.focus}"
  check "the fill runs nothing" (r.navReq?.isNone && r.scratch.pending?.isNone) ""
  let rs := screenRows r
  check "the input row shows the code's first characters"
    (rs.any fun l => (l.splitOn "λ> #eval IO.println \"first command").length == 2) ""
  check "the body shows where the code came from and each of its lines from the first"
    (rs.any (fun l => (l.splitOn ScratchState.pageHead).length == 2) &&
      rs.any (fun l => (l.splitOn "theorem t : True := by").length == 2) &&
      rs.any (fun l => (l.splitOn "  trivial").length == 2)) ""
  check "a code longer than the body says how many lines follow"
    (ScratchState.pageRows "a\nb\nc\nd\ne" 3 ==
      #[(ScratchState.pageHead, false), ("a", false), ("… 4 more lines (→ and End move through \
        the input)", true)]) s!"{repr (ScratchState.pageRows "a\nb\nc\nd\ne" 3)}"
  -- detached: no raise either
  let d := withTab bookPage
  let (d, _) := d.detachWebTab 1
  let (dr, dc) := evs d [pressEv, ev "jump" scratchLink]
  check "a detached book's fill sends no focus change to the main window"
    (dr.scratch.input == code &&
      !hasJob dc fun | .webTabGo _ v => v == "main" | _ => false) s!"{repr dc}"
  -- Enter does not run it; Run does
  let (p, _) := evs { r with focus := .panel } [.key .enter]
  check "Enter alone does not run a page's code; the message says how"
    (p.navReq?.isNone && p.scratch.input == code && p.message == RunScratch.pageEnterMsg)
    p.message
  let sb := withTab bookPage (side := true)
  let (sb, _) := evs sb [pressEv, ev "jump" scratchLink]
  check "beside a Lean file the fill keeps the web tab active"
    (sb.cur.kind.isWeb && sb.scratch.input == code) ""
  let (q, _) := Command.scratchRun.run sb
  check "the Scratchpad's Run runs it, in the Lean file beside the book"
    ((q.navReq?.map (·.kind)) == some (.scratch code) && !q.cur.kind.isWeb &&
      !q.scratch.fromPage) s!"{repr (q.navReq?.map (·.kind))} {q.message}"
  let (e, _) := evs { sb with focus := .panel } [.key .endKey, .key (.char ' ')]
  check "an edit makes it the user's" (!e.scratch.fromPage && e.scratch.input == code ++ " ") ""
  let (e2, _) := evs e [.key .enter]
  check "… and Enter runs it then"
    ((e2.navReq?.map (·.kind)) == some (.scratch (code ++ " ").trimAscii.toString)) e2.message
  let (m, _) := evs { sb with focus := .panel } [.key .right, .key .left]
  check "moving the cursor is not an edit" m.scratch.fromPage ""
  -- no recovery copy
  withTempDir fun tmp => do
    let saved ← Ideil.Project.Recovery.dirOverride.get
    Ideil.Project.Recovery.dirOverride.set (some (tmp / "recover"))
    try
      let page ← wantedCopies r
      let own ← wantedCopies { r with scratch := r.scratch.setInput "#eval 1" }
      check "a page's code gets no recovery copy; the user's input does"
        (!page.any (·.head.kind == .scratch) && own.any (·.head.kind == .scratch)) ""
    finally Ideil.Project.Recovery.dirOverride.set saved

/-- Part 3. -/
def jumps (check : Check) : IO Unit := do
  for (what, url) in [("the manual", docs ++ "manual/API/"), ("a book", bookPage),
      ("a blueprint", bp ++ "Chapter-One/")] do
    let (_, c) := evs (withTab url) [pressEv, ev "jump" "lean:decl/B.alpha"]
    check s!"a lean:decl link from {what} jumps" (finds c "B.alpha") ""
    let (_, c2) := evs (withTab url) [pressEv, ev "jump" "ideil:source/c/ideil_sys.c:1:1"]
    check s!"an ideil:source link from {what} opens IDEiL's source" (opensSource c2) ""
  for (what, url) in [("https://example.org/page", "https://example.org/page"),
      ("a file", "file:///tmp/fx-page.html")] do
    for link in ["lean:decl/B.alpha", "lean:source/B/Alpha.lean:4:0",
        "ideil:source/c/ideil_sys.c:1:1", "lean:B.alpha"] do
      let (r, c) := evs (withTab url) [pressEv, ev "jump" link]
      check s!"{link} from {what} is refused with the reason"
        (!finds c "B.alpha" && !opensSource c &&
          r.message.startsWith "Only IDEiL's own pages") r.message
  -- a navigation under way to an internet page: the link counts as the internet page's
  let s := withTab (bp ++ "Chapter-One/")
  let (r, c) := evs s [ev "nav" "https://example.org/x", pressEv, ev "jump" "lean:decl/B.alpha"]
  check "a link while the tab is going to another page counts as that page's too"
    (!finds c "B.alpha" && r.message.startsWith "Only IDEiL's own pages") r.message
  let (r2, c2) := evs s [ev "nav" "https://example.org/x", ev "done" (bp ++ "Two/"), pressEv,
    ev "jump" "lean:decl/B.alpha"]
  check "… and no longer once the load ended" (finds c2 "B.alpha" && r2.cur.kind.isWeb) ""

/-- Part 4. -/
def addresses (check : Check) : IO Unit := do
  -- Open in Browser
  for (u, ok) in [("https://example.org/a", true), ("file:///Applications/X.app", false),
      ("vnc://127.0.0.1:1", false)] do
    let s := withTab "https://example.org/a"
    let s := s.setWebTab { (s.webTab? 1).get! with url := u }
    let (r, c) := s.webAction (s.webTab? 1).get! .browser
    check s!"Open in Browser on {u}: {if ok then "opened" else "refused with a message"}"
      (if ok then c.contains (.openUrl u)
       else !c.any (fun | .openUrl _ => true | _ => false) && r.message.startsWith "Not opened")
      r.message
  -- a page's link outside
  let s := withTab "https://example.org/a"
  let (_, c) := evs s [pressEv, ev "open" "mailto:a@example.org"]
  check "a pressed mailto link opens outside" (c.contains (.openUrl "mailto:a@example.org")) ""
  -- WebKit reports a pressed `mailto:` link (with or without a target) as the page's own
  -- navigation: the tab shows its page again and the address goes to the system
  let (r, c) := evs s [pressEv, ev "nav" "mailto:a@example.org"]
  check "a pressed mailto link the page navigates to opens outside, the tab keeps its page"
    (c.contains (.openUrl "mailto:a@example.org") &&
      r.message == "Opening mailto:a@example.org in the browser" &&
      (r.webTab? 1).any (fun w => w.url == "https://example.org/a" &&
        w.loadSeq > (s.webTab? 1).get!.loadSeq)) r.message
  let (r, c) := evs s [pressEv, ev "nav" "mailto:a@example.org",
    ev "fail" "mailto:a@example.org\tunsupported URL"]
  check "… and a failure of that load changes nothing"
    (c.contains (.openUrl "mailto:a@example.org") &&
      r.message == "Opening mailto:a@example.org in the browser" &&
      (r.webTab? 1).any (fun w => w.url == "https://example.org/a" && !w.failed)) r.message
  let (r, c) := evs s [ev "nav" "mailto:a@example.org"]
  check "a script's mailto navigation without a press opens nothing; the tab keeps its page"
    (!c.any (fun | .openUrl _ => true | _ => false) &&
      (r.webTab? 1).any (·.url == "https://example.org/a")) r.message
  let (r, c) := evs s [pressEv, ev "nav" "mailto:a@example.org", ev "nav" "mailto:b@example.org"]
  check "one press opens one mailto address"
    (c.contains (.openUrl "mailto:a@example.org") &&
      !c.contains (.openUrl "mailto:b@example.org")) r.message
  let (r, c) := evs s [pressEv, ev "open" "file:///etc/hosts"]
  check "a pressed link to a file is refused with a message"
    (!c.any (fun | .openUrl _ => true | _ => false) && r.message.startsWith "Not opened" &&
      (r.webTab? 1).any (·.url == "https://example.org/a")) r.message
  let (r, c) := evs s [pressEv, ev "open" "https://example.org/b"]
  check "a new window on the page's own origin loads in the tab"
    ((r.webTab? 1).any (·.url == "https://example.org/b") &&
      !c.any (fun | .openUrl _ => true | _ => false)) ""
  let (r, c) := evs s [ev "open" "vnc://127.0.0.1:1"]
  check "without a press nothing happens and nothing is said"
    (c.isEmpty && r.message == s.message) ""
  -- a page's own navigation
  let (r, _) := evs s [ev "nav" "vnc://127.0.0.1:1"]
  let w := (r.webTab? 1).get!
  check "a page's navigation to another scheme is refused: the tab loads its page again"
    (w.url == "https://example.org/a" && w.loadSeq > (s.webTab? 1).get!.loadSeq &&
      r.message.startsWith "The page tried to load a vnc: address") r.message
  let (r, _) := evs s [ev "nav" "vnc://127.0.0.1:1",
    ev "fail" "vnc://127.0.0.1:1\tunsupported URL"]
  check "… and its failure does not become the tab's address"
    ((r.webTab? 1).any fun w => w.url == "https://example.org/a" && !w.failed) ""
  -- the same navigation whose report was dropped (a full event queue): only its load's end comes
  for u in ["data:text/html,<b>x</b>", "file:///tmp/a.html", "blob:https://example.org/1"] do
    let (r, _) := evs s [ev "done" u]
    let w := (r.webTab? 1).get!
    check s!"a refused address whose navigation was not reported ({u}): its load's end loads the \
        tab's page again and does not become its address"
      (w.url == "https://example.org/a" && w.loadSeq > (s.webTab? 1).get!.loadSeq &&
        r.message.startsWith "The page tried to load a ") s!"{w.url} {r.message}"
  -- the native side reports the commit of each main-frame load (its first content), checked as
  -- its end is
  for u in ["data:text/html,<b>x</b>", "file:///tmp/a.html", "blob:https://example.org/1"] do
    let (r, _) := evs s [ev "commit" u]
    let w := (r.webTab? 1).get!
    check s!"a refused address whose navigation was not reported ({u}): its commit loads the \
        tab's page again and does not become its address"
      (w.url == "https://example.org/a" && w.loadSeq > (s.webTab? 1).get!.loadSeq &&
        r.message.startsWith "The page tried to load a ") s!"{w.url} {r.message}"
  let (r, _) := evs s [ev "commit" "https://example.org/b", ev "commit" "about:blank"]
  check "the commit of a page the tab may show, or of an empty page, changes nothing"
    ((r.webTab? 1).any fun w => w.url == "https://example.org/a" &&
      w.loadSeq == (s.webTab? 1).get!.loadSeq) ""
  -- a title names the page it was read from (`title <url>\t<title>`); a refused page's title
  -- comes after its load's end, while the tab loads its own page again, or even after that load
  let t0 := (s.webTab? 1).get!.title
  let (r, _) := evs s [ev "commit" "data:text/html,x", ev "done" "data:text/html,x",
    ev "title" "data:text/html,x\tSign in to your bank"]
  let (r2, _) := evs r [ev "done" "https://example.org/a", ev "title" "https://example.org/a\tOwn page"]
  check "a refused page's title does not become the tab's; the title of its own page then does"
    ((r.webTab? 1).any (·.title == t0) && (r2.webTab? 1).any (·.title == "Own page"))
    s!"{(r.webTab? 1).map (·.title)} {(r2.webTab? 1).map (·.title)}"
  let (r3, _) := evs s [ev "done" "data:text/html,x", ev "done" "https://example.org/a",
    ev "title" "data:text/html,x\tSign in to your bank"]
  let (r4, _) := evs s [ev "title" "Sign in to your bank"]
  check "a refused page's title that comes after the tab's own page loaded, or one that names no \
      page, is not taken"
    ((r3.webTab? 1).any (·.title == t0) && (r4.webTab? 1).any (·.title == t0))
    s!"{(r3.webTab? 1).map (·.title)} {(r4.webTab? 1).map (·.title)}"
  let (r, _) := evs s [ev "done" "https://example.org/b"]
  check "the load's end of a page the tab may show becomes the tab's address"
    ((r.webTab? 1).any (·.url == "https://example.org/b")) ""
  let f := withTab "file:///tmp/a.html"
  let (r, _) := evs f [ev "nav" "file:///tmp/b.html", ev "done" "file:///tmp/b.html"]
  check "a local file the user opened may follow a link to another local file"
    ((r.webTab? 1).any (·.url == "file:///tmp/b.html")) ""
  -- redirects and navigations to another origin
  let (o, _) := (ScratchpadPanel.gui "x\n").openWebTab "http://example.org/" "Web"
  let (o, c) := evs o [ev "open" "https://example.org/"]
  check "a redirect of IDEiL's own load of an internet page is followed in the tab"
    ((o.webTab? 1).any (·.url == "https://example.org/") &&
      !c.any (fun | .openUrl _ => true | _ => false)) ""
  let (o2, c2) := evs (withTab "https://example.org/a") [ev "open" "https://evil.example/"]
  check "once loaded, the page's script cannot take the tab to another site"
    ((o2.webTab? 1).any (·.url == "https://example.org/a") && c2.isEmpty) ""
  let b := (withTab (bp ++ "Chapter-One/"))
  let b := b.setWebTab { (b.webTab? 1).get! with loading := true }
  let (b2, c3) := evs b [ev "open" "https://evil.example/"]
  check "a page of IDEiL's own site never redirects the tab elsewhere"
    ((b2.webTab? 1).any (·.url == bp ++ "Chapter-One/") && c3.isEmpty) ""
  -- the terminal viewer
  let t := { ScratchpadPanel.tui "x\n" with
                    site := { docsUrl? := some docs, docsBooks := ["reference"], url? := some bp } }
  let (_, tc) := evs t [ev "viewer-jump" s!"lean:decl/B.alpha\t{bp}Chapter-One/\t"]
  check "the terminal viewer's link from a blueprint page jumps" (finds tc "B.alpha") ""
  let (tr, tc2) := evs t [ev "viewer-jump" s!"lean:decl/B.alpha\t{bp}Chapter-One/\thttps://x/"]
  check "… not while its page is going to an internet page"
    (!finds tc2 "B.alpha" && tr.message.startsWith "Only IDEiL's own pages") tr.message
  let (tr2, _) := evs t [ev "viewer-jump" s!"{scratchLink}\t{bookPage}\t"]
  check "the terminal viewer's scratch link from a book fills the input"
    (tr2.scratch.input == code && tr2.scratch.fromPage) ""
  let (tr3, tc3) := evs t [ev "viewer-jump" s!"{bp}Graph/"]
  check "the viewer's Lean button asks for the page's declarations, as a web tab's does"
    (hasJob tc3 (fun | .pageDecls 0 _ rel _ => rel == "Graph/index.html" | _ => false)) ""
  let (tr4, _) := evs t [ev "viewer-jump" s!"{docs}manual/"]
  check "… and on a page with none says so, with no token"
    (((tr3.message ++ tr4.message).splitOn "0123456789abcdef").length == 1 &&
      tr4.message == RunWebJump.noDeclMsg) s!"{tr3.message} | {tr4.message}"

/-- Part 5: the terminal editor's viewer window (`RunWebTab.viewerStep`). -/
def viewer (check : Check) : IO Unit := do
  let page := "http://127.0.0.1:8000/bp/Chapter-One/"
  let st0 : RunWebTab.ViewerState := { page }
  let step (st : RunWebTab.ViewerState) (k a : String) :=
    RunWebTab.viewerStep st s!"{k}\t1\t{a}" 10_000
  for u in ["data:text/html,<b>x</b>", "file:///tmp/a.html", "blob:http://127.0.0.1:8000/1",
      "x-app:open"] do
    for k in ["nav", "commit", "done"] do
      let (st, line?, reload?, ends) := step st0 k u
      check s!"viewer: a refused address ({u}) at its {k} loads the page again and does not \
          become its page"
        (reload? == some page && st.page == page && st.navTo.isEmpty && line?.isNone && !ends)
        s!"{reload?} {st.page} {st.navTo}"
  let other := "http://127.0.0.1:8000/bp/Chapter-Two/"
  let (s1, _, r1, _) := step st0 "nav" other
  let (s2, _, r2, _) := step s1 "commit" other
  let (s3, _, r3, _) := step s2 "done" other
  let (_, _, r4, _) := step s3 "commit" "about:blank"
  check "viewer: a page a tab may show, or an empty page, is not refused; its load's end becomes \
      the page"
    (r1.isNone && r2.isNone && r3.isNone && r4.isNone && s1.navTo == other && s3.page == other &&
      s3.navTo.isEmpty) s!"{s3.page}"
  let (sj, _, _, _) := step st0 "nav" "x-app:open"
  let (sj, _, _, _) := step sj "focus" "page"
  let (_, lj, _, _) := step sj "jump" "lean:decl/Nat.add"
  let (_, ln, _, _) := step st0 "jump" "lean:decl/Nat.add"
  check "viewer: after a press, a jump names the page shown and no refused page; without one, \
      nothing goes out"
    (lj == some s!"jump\t1\tlean:decl/Nat.add\t{page}\t" && ln.isNone) s!"{lj}"
  let (_, lc, _, ec) := step st0 "closed" ""
  check "viewer: its window's close goes out and ends it" (lc == some "closed\t1\t" && ec) ""

/-- Every check of this file. -/
def run (check : Check) : IO Unit := do
  model check
  scratch check
  jumps check
  addresses check
  viewer check

end LeanTests.WebLinkSource
