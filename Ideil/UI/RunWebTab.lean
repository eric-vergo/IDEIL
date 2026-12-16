/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunCore
import Ideil.UI.RunSplit
import Ideil.UI.WebPolicy

/-!
# Web tabs

A web page in a tab of the editor (`DocKind.web w`, read-only, path `web:<id>`). In the GUI, a
native `WKWebView` covers the page rectangle of the tab (`c/ideil_gui_webview.m`). The reducer only
keeps the data, and the shell (`IdeilGui.WebSync`) tells the native side what changed on each frame.

* `State.webTabs` holds each live web tab, docked (a tab in an editor group) or `detached` (its own
  window). `setWebTab` refreshes the `DocKind.web` copy of the doc. IDEiL never uses an id again.
* The page rectangle is the editor area of the tab less its first row. That row is the toolbar
  `◀ ▶ ⟳ │ url … │ Lean │ Open in Browser │ ⧉ Detach` (`toolbar`). On IDEiL's own sites, it is
  the slim row `◀ ▶ ⟳ … Lean` (`State.webSlim`: no address, no breadcrumbs). Then Open in Browser
  and Detach are in the View menu, the palette and the menu of the tab.
* `draws` lists the rectangles of the active web tab of each visible group (`Screen.webs`). It lists
  none when an overlay (quick pick, menu, dialog, the key reference) is open, so the native views
  never cover it.
* A close of the tab (by any path) removes it from `webTabs` (`pruneWebTabs`, an update hook), and
  the shell closes the view.
* Detach (`webDetach`, the `⧉ Detach` of the toolbar) removes the doc, and marks it `detached`. The
  shell moves the same view into a window, and the page state stays. Dock (`webDock`, the `Dock`
  button of the window) puts a doc back in the focused group.
* A load that the reducer asks for (`loadWebTab`) increments `loadSeq`. `done` events keep `url` on
  the shown page, and `title` events (`title <url>\t<title>`) keep the tab name when they name its
  page.
* The terminal has no web tab. There, `openWebTab` opens the browser (`Cmd.openUrl`).
* A link to another site (`open` event: the native delegate canceled it, see
  `c/ideil_gui_webview5.m`) opens in the system browser (with `IDEIL_WEB_EXTERNAL=tab`, in the tab).
  This occurs only after a press in the page, and at most `WebGate.openLimit` at a time. `WebGate`
  records the press from the `focus` event of a press in the page, or from the `press` of a scripted
  run.
* The address of the toolbar is the location of the page (`locationOf`). This is its path on the
  IDEiL site on which the tab opened (`WebTab.site`), or otherwise the whole URL. The tab keeps the
  real URL.
* `hist` events keep `canBack` and `canForward` (◀ and ▶ are dim without history). The buttons of
  the toolbar are named targets `web:back` and others (`PxWeb.targets`).

Jumps (`lean:` links, the `Lean` button) and Reveal in Blueprint are in `RunWebJump`.

## References

* `docs/design/site-server.md`: the embedded web view.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace RunWebTab

/-- The pseudo path of web tab `id`. -/
def pathOf (id : Nat) : System.FilePath := ⟨s!"web:{id}"⟩

/-- The location that the toolbar shows for tab `w`. This is the path of its page on an IDEiL site
(the site on which it opened, or the served blueprint `site`). Otherwise, it is the whole address
(`WebLocation.shown`). -/
def locationOf (w : WebTab) (site? : Option String := none) : String :=
  WebLocation.shown w.url (w.site :: site?.toList)

/-- The tab name: the page title, or otherwise its location (`locationOf`, an address without its
scheme), at most 40 characters. -/
def labelOf (w : WebTab) : String :=
  let loc := locationOf w
  let t := if w.title.trimAscii.isEmpty then
      (match loc.splitOn "://" with | [_, r] => r | _ => loc) else w.title.trimAscii.toString
  if t.length > 40 then (t.take 39).toString ++ "…" else t

/-- A web tab toolbar button. -/
inductive Action
  /-- `◀`: back in the page history. -/
  | back
  /-- `▶`: forward in the page history. -/
  | forward
  /-- `⟳`: reload the page. -/
  | reload
  /-- `Lean`: jump to the Lean declaration of the page (`RunWebJump`). -/
  | lean
  /-- `Open in Browser`: the URL of the page in the system browser. -/
  | browser
  /-- `⧉ Detach`: move the tab into its own window. -/
  | detach
deriving Repr, BEq, Inhabited

/-- The buttons of the toolbar in a row `w` cells wide: (column offset, label, action).

* The three history buttons are on the left.
* `Lean`, `Open in Browser` and `⧉ Detach` are right-aligned.
* With `slim` (IDEiL's own sites, `State.webSlim`), only `Lean` is there. Open in Browser and
  Detach are in the View menu, the palette and the menu of the tab. -/
def toolbar (w : Nat) (slim : Bool := false) : Array (Nat × String × Action) := Id.run do
  let mut out : Array (Nat × String × Action) :=
    #[(1, "◀", .back), (4, "▶", .forward), (7, "⟳", .reload)]
  let right : List (String × Action) := if slim then [("Lean", .lean)] else
    [("Lean", .lean), ("Open in Browser", .browser), ("⧉ Detach", .detach)]
  let total := right.foldl (fun n (l, _) => n + listWidth l.toList + 3) 0
  if w < 12 + total then return out
  let mut x := w - total
  for (l, a) in right do
    x := x + 2
    out := out.push (x, l, a)
    x := x + listWidth l.toList + 1
  return out

/-- Where the URL goes on the toolbar: (column offset, width). There is no URL on the slim row. -/
def urlSpan (w : Nat) (slim : Bool := false) : Nat × Nat :=
  if slim then (0, 0) else
  let rightStart := ((toolbar w).filter (·.1 > 8)).foldl (fun m (x, _, _) => min m x) w
  (11, rightStart - min rightStart 13)

/-- Where the frame line of the slim row goes (`State.siteNote?`): (column offset, width), between
the history buttons and `Lean`. -/
def noteSpan (w : Nat) : Nat × Nat :=
  let rightStart := ((toolbar w true).filter (·.1 > 8)).foldl (fun m (x, _, _) => min m x) w
  (11, rightStart - min rightStart 13)

/-- The editor area of a web tab: gutter and text. -/
def area (l : Layout) : Rect := ⟨l.gutter.x, l.text.y, l.gutter.w + l.text.w, l.text.h⟩

/-- The page under the toolbar. -/
def pageRect (l : Layout) : Rect :=
  let a := area l
  if a.h < 2 then ⟨a.x, a.y, a.w, 0⟩ else ⟨a.x, a.y + 1, a.w, a.h - 1⟩

/-- The cells that a toolbar button takes. The history buttons take two (their drawn width in
pixels, `PxWeb`). The labels take their own width. -/
def buttonW (label : String) (a : Action) : Nat :=
  match a with
  | .back | .forward | .reload => 2
  | _ => listWidth label.toList

/-- The toolbar button under a cell (with `slim`, the buttons of the slim row). -/
def buttonAt (l : Layout) (col row : Nat) (slim : Bool := false) : Option Action :=
  let a := area l
  if row != a.y || col < a.x || a.h == 0 then none else
  ((toolbar a.w slim).find? fun (bx, label, act) => a.x + bx ≤ col && col < a.x + bx +
    buttonW label act).map (·.2.2)

/-- The refusal of an address that IDEiL does not open outside a page (`WebScheme.outsideOk`). The
refusal is for Open in Browser on it, or for the link of a page to it. -/
def notOutsideMsg (url : String) : String :=
  let sch := WebScheme.schemeOf url
  s!"Not opened: {if sch.isEmpty then "this" else "a " ++ sch ++ ":"} address (only http, \
    https and mailto addresses are opened outside IDEiL)"

/-- The refusal of the navigation of a page to an address that does not load in a tab
(`WebScheme.navOk`). The tab shows its page again. -/
def navRefusedMsg (url : String) : String :=
  let sch := WebScheme.schemeOf url
  s!"The page tried to load {if sch.isEmpty then "an" else "a " ++ sch ++ ":"} address in the \
    tab; only http and https pages load there"

/-- True if a load of `arg` that the native side reported as committed or finished is one that a tab
showing `url` may not show: an address that does not load in a tab (`WebScheme.navOk`) on another
page. The tab then loads its page again (`State.webTabMsg`). -/
def refusedLoad (arg url : String) : Bool :=
  !arg.isEmpty && !WebScheme.navOk arg url && WebTab.pageOf arg != WebTab.pageOf url

/-- The state of the terminal editor's viewer window (`IdeilGui.Entry.viewerMain`) between two of
its events: the press gate, the page shown and the page a navigation goes to (`""`: none). -/
structure ViewerState where
  /-- The press gate of its page (`WebGate`). -/
  gate : WebGate := {}
  /-- The page shown: the address it opened with, then each load's end that it took. -/
  page : String
  /-- The page that a navigation goes to, until its load ends (`""`: none). -/
  navTo : String := ""
deriving Inhabited

/-- What the viewer window does for one event `kind\tid\targ` of its web view at time `now`: its
next state, the line it prints for the terminal editor (`jump`, `closed`), the page it loads again
(`none`: none) and whether its window closed. A press in the page (`focus`) arms the gate; a
`lean:` link goes out only after one (`WebGate.admit`), with the page shown and the page a
navigation goes to. The viewer refuses what a web tab refuses (`State.webTabMsg`): a navigation of
the page's own (`nav`), the commit of a load (`commit`) or its end (`done`) to an address that does
not load in a tab (`WebScheme.navOk`, `refusedLoad`) loads its page again, and that address never
becomes its page. -/
def viewerStep (st : ViewerState) (line : String) (now : Nat) :
    ViewerState × Option String × Option String × Bool :=
  let (k, arg) := match line.splitOn "\t" with
    | k :: _ :: rest => (k, "\t".intercalate rest)
    | ws => (ws.headD "", "")
  match k with
  | "focus" => ({ st with gate := st.gate.press now }, none, none, false)
  | "nav" =>
    if !WebScheme.navOk arg st.page && WebTab.pageOf arg != WebTab.pageOf st.page then
      ({ st with navTo := "" }, none, some st.page, false)
    else if WebTab.pageOf arg != WebTab.pageOf st.page then
      ({ st with navTo := arg }, none, none, false)
    else (st, none, none, false)
  | "commit" =>
    if refusedLoad arg st.page then ({ st with navTo := "" }, none, some st.page, false)
    else (st, none, none, false)
  | "done" =>
    if refusedLoad arg st.page then ({ st with navTo := "" }, none, some st.page, false)
    else ({ st with page := arg, navTo := "" }, none, none, false)
  | "jump" =>
    if WebGate.pageLink arg then
      let (v, g) := st.gate.admit .jump now
      ({ st with gate := g },
        if v == .allow then some s!"jump\t1\t{arg}\t{st.page}\t{st.navTo}" else none, none, false)
    else (st, some line, none, false)
  | "closed" => (st, some line, none, true)
  | _ => (st, none, none, false)

/-- The document of a new web tab. -/
def docOf (w : WebTab) : EditorDoc :=
  { doc := { path := pathOf w.id, displayName := labelOf w, existed := true },
    readOnly := true, kind := .web w, gitHunks := some #[], lang := .text }

end RunWebTab

namespace State

/-- The live web tab `id`. -/
def webTab? (s : State) (id : Nat) : Option WebTab := s.webTabs.find? (·.id == id)

/-- The location shown for web tab `w` (`RunWebTab.locationOf`, with the served blueprint known). -/
def webLocation (s : State) (w : WebTab) : String := RunWebTab.locationOf w s.site.url?

/-- Address `url` as a status message shows it, as the toolbar does (`WebLocation.shown`). A page of
one of IDEiL's own sites shows by its path in the site. These sites are `sites`, the served
blueprint and the sites of the web tabs. Any other address shows whole. -/
def siteShown (s : State) (url : String) (sites : List String := []) : String :=
  WebLocation.shown url (sites ++ s.site.url?.toList ++ s.webTabs.toList.map (·.site))

/-- Where page `url` comes from (`WebSource.of`). This uses the base of the documentation server and
the bundled books that it serves. It also uses the server of the blueprint (or of the generated
site), when they run. -/
def webSource (s : State) (url : String) : WebSource :=
  WebSource.of url s.site.docsUrl? s.site.docsBooks s.site.url?.toList

/-- The pages from which a link of tab `w` can come now: the shown page, and the page to which a
navigation in progress goes. -/
def webPages (w : WebTab) : List String := w.url :: (if w.navTo.isEmpty then [] else [w.navTo])

/-- Tells if a `lean:` or `ideil:` link `url` from pages `pages` can act (`WebSource.allows`, for
each of them). The value `none` means yes. Otherwise, it is the message that tells why IDEiL ignored
the link. -/
def webLinkRefusal? (s : State) (pages : List String) (url : String) : Option String :=
  let scratch := url.toLower.startsWith Scratch.linkPrefix
  if pages.all fun p => (s.webSource p).allows scratch then none
  else if scratch then
    some "Only the books that come with IDEiL can put code into the Scratchpad: this page's link \
      was ignored"
  else
    some "Only IDEiL's own pages (its manual and books, a blueprint site) can open files: this \
      page's link was ignored"

/-- The web tab of the active tab (live copy). -/
def curWeb? (s : State) : Option WebTab := s.cur.kind.web?.bind fun w =>
    (s.webTab? w.id).orElse fun _ => some w

/-- Stores `w` (by id) in `webTabs` and in the `DocKind.web` of its tab (with the name refreshed).
-/
def setWebTab (s : State) (w : WebTab) : State :=
  let tabs := if s.webTabs.any (·.id == w.id) then
    s.webTabs.map fun x => if x.id == w.id then w else x
    else s.webTabs.push w
  ({ s with webTabs := tabs }.mapAllDocs fun d =>
    match d.kind with
    | .web x =>
      if x.id == w.id then
        { d with kind := .web w, doc := { d.doc with displayName := RunWebTab.labelOf w } } else d
    | _ => d)

/-- The index of web tab `id` in the focused group. -/
def webDocIdx? (s : State) (id : Nat) : Option Nat := s.docs.findIdx? fun d =>
    (d.kind.web?.map (·.id)) == some id

/-- Shows web tab `id` (its group focused, or its window brought to the front), and loads `url?`
when it is different. -/
def activateWebTab (s : State) (id : Nat) (url? : Option String) : State × Array Cmd :=
  let s := match url?, s.webTab? id with
    | some u, some w =>
      if u == w.url then s
      else s.setWebTab { w with url := u, loadSeq := w.loadSeq + 1, loading := true, navTo := "" }
    | _, _ => s
  match s.webTab? id with
  | none => (s, #[])
  | some w =>
    if w.detached then (s, #[.io (.webTabGo id "front")]) else
    let (s, c0) := s.toGroupWith fun d => (d.kind.web?.map (·.id)) == some id
    match s.webDocIdx? id with
    | some i => let (s, c) := s.switchTab i; ({ s with focus := .editor }, c0 ++ c)
    | none => (s, c0)

/-- Opens `url` in a new web tab titled `title` (in the other group when `side`). If a live tab
satisfies `reuse`, IDEiL activates it instead (and it loads `url` when it shows another page).
`site` is the base of the IDEiL site on which `url` is (its pages show their path, `WebTab.site`).
The terminal opens the browser. -/
def openWebTab (s : State) (url title : String) (side : Bool := false)
    (reuse : WebTab → Bool := fun _ => false) (site : String := "") : State × Array Cmd :=
  if !s.isGui then
    (s.withMessage s!"Opening {s.siteShown url [site]} in the browser", #[.openUrl url]) else
  match s.webTabs.find? reuse with
  | some w =>
    let s := if site.isEmpty then s else s.setWebTab { w with site }
    s.activateWebTab w.id (some url)
  | none =>
    let w : WebTab := { id := s.webNext, url, title, site }
    let s := { s with webTabs := s.webTabs.push w, webNext := s.webNext + 1,
                      message := s!"Opening {s.siteShown url [site]}" }
    let d := RunWebTab.docOf w
    if side && (s.isSplit || s.splitRefused?.isNone) then s.openInOtherGroup d
    else (s.openDoc d, #[.docSwitched])

/-- Loads `url` in web tab `id`. -/
def loadWebTab (s : State) (id : Nat) (url : String) : State :=
  match s.webTab? id with
  | some w => s.setWebTab { w with url, loadSeq := w.loadSeq + 1, loading := true, navTo := "" }
  | none => s

/-- Moves web tab `id` (a tab of the focused group) into its own window. -/
def detachWebTab (s : State) (id : Nat) : State × Array Cmd :=
  match s.webTab? id, s.webDocIdx? id with
  | some w, some i =>
    let (s, c) := s.closeTabNow i
    ({ s.setWebTab { w with detached := true } with message :=
                              s!"{RunWebTab.labelOf w} moved to its own window \
                                (Dock brings it back)" }, c)
  | _, _ => s.say "No web tab to move to a window"

/-- Puts the detached web tab `id` back in a tab of the focused group. -/
def dockWebTab (s : State) (id : Nat) : State × Array Cmd :=
  match s.webTab? id with
  | some w =>
    if !w.detached then (s, #[]) else
    let w := { w with detached := false }
    let s := s.setWebTab w
    ({ s.openDoc (RunWebTab.docOf w) with message := s!"{RunWebTab.labelOf w} docked" },
      #[.docSwitched])
  | none => (s, #[])

/-- Update hook: web tabs whose tab is gone (closed by any path) leave `webTabs`, and the shell then
closes their views. A web tab with no entry (a tab that was opened again) gets one back. -/
def pruneWebTabs (s : State) : State :=
  let docs := s.allDocs.filterMap (·.kind.web?)
  if s.webTabs.isEmpty && docs.isEmpty then s else
  let keep := s.webTabs.filter fun w => w.detached || docs.any (·.id == w.id)
  let added := docs.filter fun w => !keep.any (·.id == w.id)
  if keep.size == s.webTabs.size && added.isEmpty then s
  else
    { s with webTabs := keep ++ added,
             webNext := max s.webNext (1 + (added.map (·.id)).foldl max 0) }

/-- A click in the page of web tab `id`: its group and tab become the focused ones. -/
def focusWebTab (s : State) (id : Nat) : State × Array Cmd :=
  match s.webTab? id with
  | some w => if w.detached then (s, #[]) else
    let (s, c0) := s.toGroupWith fun d => (d.kind.web?.map (·.id)) == some id
    match s.webDocIdx? id with
    | some i => let (s, c) := s.switchTab i; ({ s with focus := .editor, overlay := none }, c0 ++ c)
    | none => (s, c0)
  | none => (s, #[])

/-- A toolbar action on web tab `w` (`lean` belongs to `RunWebJump`). -/
def webAction (s : State) (w : WebTab) : RunWebTab.Action → State × Array Cmd
  | .back => (s, #[.io (.webTabGo w.id "back")])
  | .forward => (s, #[.io (.webTabGo w.id "forward")])
  -- after a failed load the view holds the error page: load the URL again
  | .reload =>
    if w.failed then (s.loadWebTab w.id w.url, #[]) else (s, #[.io (.webTabGo w.id "reload")])
  | .browser =>
    if WebScheme.outsideOk w.url then
      (s.withMessage s!"Opening {s.siteShown w.url [w.site]} in the browser", #[.openUrl w.url])
    else s.say (RunWebTab.notOutsideMsg w.url)
  | .detach => s.detachWebTab w.id
  | .lean => (s, #[])

/-- An address `arg` that a page of web tab `w` asked to open outside its own navigation. This is a
link, a script or a redirect to another site, a new window, or a `mailto:` link.

* IDEiL acts only after a press in the page, and at most `WebGate.openLimit` times in a period
  (`WebGate.admit`).
* Then `WebScheme.verdict` decides between the tab, the system (the browser, the mail application)
  and a refusal with a message. -/
def webAskOutside (s : State) (w : WebTab) (arg : String) : State × Array Cmd :=
  match w.gate.admit .openExternal s.nowMs with
  | (.allow, g) =>
    let s := s.setWebTab { w with gate := g }
    match WebScheme.verdict arg w.url with
    | .inTab => (s.loadWebTab w.id arg, #[])
    | .refuse => s.say (RunWebTab.notOutsideMsg arg)
    | .outside =>
      if s.web.externalInTab && WebScheme.isHttp arg then (s.loadWebTab w.id arg, #[])
      else (s.withMessage s!"Opening {arg} in the browser", #[.openUrl arg])
  | (.tooMany, g) =>
    ({ s.setWebTab { w with gate := g } with
        message := "This page opened too many links in a short time; the last one was ignored" },
      #[])
  | (.noPress, g) => (s.setWebTab { w with gate := g }, #[])

/-- The `AppMsg.webEvent kind id arg` of a web tab (`id > 0`), except `jump` (`RunWebJump`). -/
def webTabMsg (s : State) (kind : String) (id : Nat) (arg : String) : State × Array Cmd :=
  match kind, s.webTab? id with
  -- the error page after a failed load (`about:blank`) keeps the URL and the title
  | "done", some w =>
    if w.failed && arg == "about:blank" then (s, #[]) else
    -- WebKit answers a URL it refuses (a restricted port such as 9) with an empty page, no failure
    if arg == "about:blank" && w.url != "about:blank" && !w.url.isEmpty then
      ({ s.setWebTab { w with failed := true } with
          message := s!"Cannot load {s.siteShown w.url [w.site]}: WebKit refused it or got no \
            page (⟳ tries again)" },
            #[]) else
    -- the end of a load that the tab may not show: a navigation of the page's own whose `nav`
    -- report the event queue dropped when it was full. The tab shows its page again, as `nav`
    -- does, and the address does not become the tab's.
    if RunWebTab.refusedLoad arg w.url then
      ({ s.loadWebTab w.id w.url with message := RunWebTab.navRefusedMsg arg }, #[]) else
    -- the loaded page answers the message that announced it (stale message rough edge)
    let s := if s.message.startsWith "Opening http" || s.message.startsWith "Opening file:" ||
        s.message == s!"Opening {s.siteShown w.url [w.site]}" ||
        (w.failed && s.message.startsWith "Cannot load ") then s.clearMessage else s
    (s.setWebTab { w with url := arg, failed := false, loading := false, navTo := "" }, #[])
  -- the commit of a load (its first content arrived), checked as its end is: a page the tab may
  -- not show is refused before the rest of it loads
  | "commit", some w =>
    if RunWebTab.refusedLoad arg w.url then
      ({ s.loadWebTab w.id w.url with message := RunWebTab.navRefusedMsg arg }, #[]) else (s, #[])
  -- `title <url>\t<title>`: the title of the page at `url`, read after its load's end. It becomes
  -- the tab's only for the tab's own page and not while the tab loads it (`loading`): a refused
  -- page's title can come while the tab loads its own page again, or after that load ended
  | "title", some w =>
    match arg.splitOn "\t" with
    | u :: t :: rest =>
      let t := "\t".intercalate (t :: rest)
      if t.trimAscii.isEmpty || w.failed || w.loading || WebTab.pageOf u != WebTab.pageOf w.url then
        (s, #[]) else (s.setWebTab { w with title := t }, #[])
    | _ => (s, #[])
  -- back / forward history after a load; a link to another site
  | "hist", some w =>
    (s.setWebTab
      { w with canBack := arg.startsWith "1", canForward := (arg.drop 1).startsWith "1" }, #[])
  -- an address the page asked for outside its own navigation (a link, a script or a redirect to
  -- another site; a new window): a redirect of IDEiL's own load of a page on the web (no press in
  -- the page since) is followed in the tab; otherwise only after a press in the page, at most
  -- `WebGate.openLimit` a while
  | "open", some w =>
    if w.loading && !w.gate.recent s.nowMs && WebScheme.isHttp arg && WebScheme.isHttp w.url &&
        s.webSource w.url == .elsewhere then
      (s.loadWebTab w.id arg, #[]) else
    s.webAskOutside w arg
  -- a lean: navigation WebKit does not mark as the user's (the native side's refusal)
  | "blocked", some w => (s.setWebTab { w with gate := w.gate.blocked }, #[])
  -- a press in the page: the native view's (with the focus) or a scripted run's click step
  | "press", some w => (s.setWebTab { w with gate := w.gate.press s.nowMs }, #[])
  -- a navigation of the page's own: an address that does not load in a tab is refused (the tab's
  -- page again); another page is remembered until its load ends (`WebTab.navTo`)
  -- a `mailto:` address arrives here too (a link, or one with a target, both in the main frame):
  -- the tab shows its page again and the address is asked for as a link elsewhere is
  | "nav", some w =>
    if !WebScheme.navOk arg w.url && WebTab.pageOf arg != WebTab.pageOf w.url then
      let s' := s.loadWebTab w.id w.url
      if WebScheme.outsideOk arg then
        match s'.webTab? w.id with
        | some w' => s'.webAskOutside w' arg
        | none => (s', #[])
      else ({ s' with message := RunWebTab.navRefusedMsg arg }, #[])
    else if WebTab.pageOf arg != WebTab.pageOf w.url then (s.setWebTab { w with navTo := arg }, #[])
    else (s, #[])
  | "fail", some w =>
    let (u, why) := match arg.splitOn "\t" with
      | u :: r => (if u.isEmpty then w.url else u, "\t".intercalate r)
      | [] => (w.url, "")
    -- the failure of a navigation the tab refused (above) shows the tab's page again; a
    -- `mailto:` address was already handled there and keeps its message
    if !WebScheme.navOk u w.url && WebTab.pageOf u != WebTab.pageOf w.url then
      if WebScheme.outsideOk u then (s, #[]) else
      ({ s.loadWebTab w.id w.url with message := RunWebTab.navRefusedMsg u }, #[]) else
    let why := if why.isEmpty then "" else s!": {why}"
    ({ s.setWebTab { w with url := u, failed := true, loading := false, navTo := "" } with
        message :=
                              s!"Cannot load {s.siteShown u [w.site]}{why} (⟳ tries again)" }, #[])
  | "fail", none => s.say s!"Web view: could not load {arg}"
  | "focus", some w => (s.setWebTab { w with gate := w.gate.press s.nowMs }).focusWebTab id
  | "dock", _ => s.dockWebTab id
  | "closed", some w =>  -- its window closed: the tab is gone
    ({ s with webTabs := s.webTabs.filter (·.id != w.id),
              message := s!"Closed {RunWebTab.labelOf w}" }, #[])
  | _, _ => (s, #[])

/-- The native page of the active web tab in the GUI, when it is shown (no overlay, a normal mode).
-/
def webDrawsGroup (s : State) (l : Layout) : Array WebDraw :=
  -- with pixel chrome a pixel overlay (quick pick, menu, dialog) does not hide the page: the
  -- native view gets a hole under it (`PxChrome.overlayRects`)
  let ovHides := s.overlay.isSome && s.pxGeom.isNone
  if !s.isGui || l.tooSmall || ovHides || s.mode != .normal then #[] else
  match s.curWeb? with
  | some w =>
    let r := RunWebTab.pageRect l
    if w.detached || r.w == 0 || r.h == 0 then
      #[] else #[{ id := w.id, url := w.url, x := r.x, y := r.y, w := r.w, h := r.h }]
  | none => #[]

end State

namespace RunWebTab

/-- The cells of a web tab: the toolbar row, then the page area. The page area is blank in the
colors of the editor, and the native view of the GUI covers it. When an overlay hides the native
view, the URL is shown dim. -/
def draw (scr : Screen) (s : State) (l : Layout) : Screen := Id.run do
  let th := s.theme
  let a := area l
  let some w := s.curWeb? | return scr
  if a.w == 0 || a.h == 0 then return scr
  let mut scr := scr
  for r in [0:a.h] do scr := scr.fill (a.y + r) a.x a.w { ch := ' ', style := th.editor }
  let bar : Style := { th.tabBar with bg := th.tabInactiveBg }
  scr := scr.fill a.y a.x a.w { ch := ' ', style := bar }
  for (bx, label, act) in toolbar a.w (s.webSlim w) do
    -- ◀ / ▶ dim without history
    let off := (act == .back && !w.canBack) || (act == .forward && !w.canForward)
    scr := scr.putStr a.y (a.x + bx) label
      (if off then { bar with fg := th.dim.fg } else { bar with fg := th.accent.fg, bold := true })
  -- the slim row's frame line: a blueprint site whose marks IDEiL has not checked
  if s.webSlim w then
    if let some note := s.siteNote? w then
      let (nx, nw) := noteSpan a.w
      let warn : Style := { bar with fg := (th.diag .warning).fg }
      let full := "⚠ " ++ note
      let text := if Ideil.Term.listWidth full.toList ≤ nw then full else "⚠ " ++ siteNoteShort
      if nw > 4 then scr := scr.putStr a.y (a.x + nx) text warn nw
  let (ux, uw) := urlSpan a.w (s.webSlim w)
  if uw > 2 then
    scr := scr.putStr a.y (a.x + ux - 2) "│" { bar with fg := th.borderLine } 1
    -- a failed load shows in the toolbar: `⚠ Cannot load` before the URL, in the
    -- error colour
    if w.failed then
      let pre := "⚠ Cannot load  "
      scr := scr.putStr a.y (a.x + ux) pre { bar with fg := (th.diag .error).fg, bold := true } uw
      let pw := min uw (Ideil.Term.listWidth pre.toList)
      scr := scr.putStr a.y (a.x + ux + pw) (s.webLocation w)
        { bar with fg := (th.diag .error).fg } (uw - pw)
    else
      scr := scr.putStr a.y (a.x + ux) (s.webLocation w) { bar with fg := th.dim.fg } uw
  if a.h > 2 then
    let msg := if w.detached then "This page is in its own window" else s.webLocation w
    scr := scr.putStr (a.y + 2) (a.x + 2) msg { th.dim with bg := th.editor.bg } (a.w - min a.w 4)
  return scr

/-- The web tab commands (the actions of the toolbar, Detach, Open in Browser, Dock), or `none` for
the other commands. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c, s with
  | .webDetach, s => some (match s.curWeb? with
    | some w => s.detachWebTab w.id
    | none => s.say "The active tab is not a web page")
  | .webOpenBrowser, s => some (match s.curWeb? with
    | some w => s.webAction w .browser
    | none => s.say "The active tab is not a web page")
  | .webDock, s => some (match (s.webTabs.filter (·.detached)).back? with
    | some w => s.dockWebTab w.id
    | none => s.say "No web page is in its own window")
  | _, _ => none

end RunWebTab

end Ideil.UI
