/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunWebTab
import Ideil.UI.RunHelp
import Ideil.UI.RunNav
import Ideil.UI.RunBlueprint
import Ideil.UI.RunWeb
import Ideil.UI.Chrome
import Ideil.Core.Path
import Ideil.Core.Url
import Ideil.UI.RunScratch
import Ideil.UI.TrustPrompt
import Ideil.UI.Search
import Ideil.UI.WebPolicy

/-!
# Web tab jumps, the blueprint in a web tab, Reveal in Blueprint

**Jumps** (`webJump`):

* A `lean:decl/<Name>` link (percent-decoded) asks `AppJob.findDecl`, and goes there.
* `lean:source/<path>:<line>:<col>` asks `AppJob.findSource`. The path is relative to the module:
  under the root, in a package directory next to it, or in `.lake/packages/*`.
* A bare `lean:Name` is a `decl`.
* For any other URL, IDEiL says that it is not a Lean link.

With two editor groups and the web tab focused, the file opens in the other group. The link of a
page acts only immediately after a press in that page (`WebGate.admit`, `webTabEvent`).

**Open in Scratchpad** (`lean:scratch/<code>`, percent-encoded, at most `Scratch.linkMaxBytes`): the
code goes into the input of the Scratchpad, with its newlines. The Scratchpad gets the focus.
Nothing runs until Enter. Enter runs it after the last command of the active Lean file. With two
groups and the web tab focused, this is the file of the other group, as for a jump. The code blocks
of the bundled books carry these links (`Ideil.Project.BookLinks`).

**The `Lean` of the toolbar** (`webLean`, and also the strip button of the detached window): the
declarations that the page documents. IDEiL reads them from the built page (`AppJob.pageDecls`, the
`data-lean-decls` anchors, asked for when a site page loads).

* IDEiL uses the node that the fragment of the URL names (a Reveal, a graph link), or otherwise each
  node of the page.
* One declaration gives a jump, and more than one give a pick.
* A page without declarations (the graph, the index, a page outside the site) dims the button
  (tooltip: no Lean declaration on this page).

The links come from the verso-blueprint fork (`docs/design/blueprint.md`). Each page gets
`<html data-lean-links>` from the native side, so that they are shown.

**Blueprint: Open** (`openSite`): the built site in a web tab, served by the in-process server
(`AppJob.serveSite`, `Project.Serve`). There is one server for each process, and IDEiL uses it
again.

* If there is no site yet, IDEiL first builds it. The open waits in `State.site.pending?`.
  `siteKick` (an update hook) sends the serve request after the build ended and the site exists.
* The terminal shows the site in the standalone viewer (`AppJob.viewerOpen`, `ideil-gui --viewer`),
  or otherwise in the browser.

**Workspace trust**: IDEiL serves and shows no site for a folder in restricted mode.

* `openSite` and `buildAndServe` open the trust prompt instead (`State.trustSiteRefused`), and keep
  the open for after **Trust**. Blueprint: Open and its variants, Reveal, Ready to Prove and the
  viewer of the terminal all go through `openSite`.
* The shell also refuses `AppJob.serveSite`. Its answer, the refusal, leads to the same prompt.
* The own manual of IDEiL is served in any mode (`RunHelp`).

**Reveal in Blueprint** (`reveal`): the declaration at the cursor → `AppJob.findNode` → the page and
anchor of the node in the blueprint tab. The declaration is the innermost outline declaration with
its namespaces, otherwise the identifier there. `AppJob.findNode` uses the `data-lean-decls`
anchors, otherwise the manifest. IDEiL uses the tab again, and it loads the node.

**Blueprint: Ready to Prove** (`openReady`, the command `blueprintWorkQueue`):
`AppJob.findReadyPage` looks for the "Ready to Prove" page of the fork (`{blueprint_work_queue}`) in
the built site.

* If it finds the page, the site opens there (as Reveal does). Otherwise, a message says that the
  site has none.
* If the site is not built yet, a message names Blueprint: Build.

The events of the viewer (terminal): `viewer-jump` jumps, and each event asks for the next line.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace RunWebJump

/-- A jump URL. -/
inductive Jump where
  /-- `lean:decl/<Name>` (or `lean:<Name>`): the declaration `name`. -/
  | decl (name : String)
  /-- `lean:source/<path>:<line>:<col>`: a module-relative source position. -/
  | source (path : String) (line col : Nat)
  /-- `ideil:source/<path>:<line>:<col>`: a file of the own source of IDEiL (the API reference of
  the manual), opened read-only (`Project.OwnSource`). -/
  | ownSource (path : String) (line col : Nat)
  /-- `lean:scratch/<code>`: puts `code` into the input of the Scratchpad (it does not run). -/
  | scratch (code : String)
  /-- `lean:help/<topic>`: the page of the manual on `topic` (the link of a generated site to what
  its marks mean, `RunHelp.topicPage?`). -/
  | help (topic : String)
deriving Repr, BEq, Inhabited

/-- Percent-decodes (UTF-8). The text stays unchanged when it is malformed. -/
def pctDecode (s : String) : String := Id.run do
  let hex (c : Char) : Option Nat :=
    if '0' ≤ c && c ≤ '9' then
      some (c.toNat - 48) else if 'a' ≤ c && c ≤ 'f' then some (c.toNat - 87)
    else if 'A' ≤ c && c ≤ 'F' then some (c.toNat - 55) else none
  let cs := s.toList.toArray
  let mut out : ByteArray := .empty
  let mut i := 0
  while i < cs.size do
    match (if cs[i]! ==
      '%' then
      (cs[i+1]?.bind hex).bind fun a => (cs[i+2]?.bind hex).map (a * 16 + ·) else none) with
    | some b => out := out.push b.toUInt8; i := i + 3
    | none => out := out ++ (String.singleton cs[i]!).toUTF8; i := i + 1
  return (String.fromUTF8? out).getD s

/-- `<path>:<line>:<col>` (percent-decoded), as the source links write it. The column can be a range
`c-d`. -/
def sourcePos? (s : String) : Option (String × Nat × Nat) :=
  match (pctDecode s).splitOn ":" |>.reverse with
  | c :: l :: p => match l.toNat?, (c.splitOn "-").headD c |>.toNat? with
    | some l, some c => some (":".intercalate p.reverse, l, c)
    | _, _ => none
  | _ => none

/-- Parses these URLs. The value is `none` for any other URL.

* `lean:decl/<Name>`, `lean:source/<path>:<line>:<col>` and `lean:<Name>`;
* `ideil:source/<path>:<line>:<col>`;
* `lean:scratch/<code>`. IDEiL refuses code that is empty, longer than `Scratch.linkMaxBytes`, or
  not percent-encoded UTF-8. -/
def parse? (url : String) : Option Jump :=
  if url.toLower.startsWith "ideil:source/" then
    (sourcePos? (url.drop 13).toString).map fun (p, l, c) => .ownSource p l c
  else
  if url.toLower.startsWith Scratch.linkPrefix then
    match Url.percentDecode (url.drop Scratch.linkPrefix.length).toString with
    | some code =>
      if code.trimAscii.isEmpty || code.utf8ByteSize > Scratch.linkMaxBytes then none
      else some (.scratch code)
    | none => none
  else
  if !url.toLower.startsWith "lean:" then none else
  let rest := (url.drop 5).toString
  let rest := if rest.startsWith "//" then (rest.drop 2).toString else rest
  if rest.startsWith "help/" then
    let t := (rest.drop 5).toString
    if t.isEmpty || !t.all (fun c => c.isAlphanum || c == '-') then none else some (.help t)
  else
  if rest.startsWith "decl/" then
    let n := pctDecode (rest.drop 5).toString
    if n.isEmpty then none else some (.decl n)
  else if rest.startsWith "source/" then
    let parts := (pctDecode (rest.drop 7).toString).splitOn ":"
    match parts.reverse with
    | c :: l :: p => match l.toNat?, (c.splitOn "-").headD c |>.toNat? with
      | some l, some c => some (.source (":".intercalate p.reverse) l c)
      | _, _ => none
    | _ => none
  else
    let n := pctDecode rest |>.trimAscii |>.toString
    if n.isEmpty then none else some (.decl n)

/-- The page file of `url` on the site served at `base`, relative to the directory of the site
(`index.html` for a directory URL). The value is `none` when the URL is not on that site, or has a
`..` part. -/
def sitePage? (base url : String) : Option String :=
  let base := Path.withSlash base
  let pg := ((WebTab.pageOf url).splitOn "?").headD ""
  if !pg.startsWith base then none else
  let rel := pctDecode (pg.drop base.length).toString
  let rel := if rel.isEmpty || rel.endsWith "/" then rel ++ "index.html" else rel
  if rel.startsWith "/" || (rel.splitOn "/").contains ".." then none else some rel

/-- The message after the code of a page went into the Scratchpad. -/
def scratchFilledMsg : String :=
  "The code is in the Scratchpad: press its Run button to run it in the active Lean file"

/-- The answer of `Lean` on a page that documents no declaration. -/
def noDeclMsg : String :=
  "No Lean declaration on this page (a blueprint node with Lean code has its own Lean link)"

/-- The title of the pick of the declarations of a page. -/
def pickTitle : String := "Lean declarations on this page"

/-- The message of Ready to Prove on a site without the page. -/
def noReadyMsg : String :=
  "This blueprint has no Ready to Prove page (sites built with the verso-blueprint fork \
    have one when the blueprint uses {blueprint_work_queue})"

/-- The node URL on site `base` (`http://127.0.0.1:p/`): `page#anchor`, without `index.html`. -/
def nodeUrl (base page anchor : String) : String :=
  let page := if page == "index.html" then
    "" else if page.endsWith "/index.html" then (page.dropEnd 10).toString else page
  let base := Path.withSlash base
  base ++ page ++ (if anchor.isEmpty then "" else "#" ++ anchor)

end RunWebJump

namespace State

/-- The workspace root to which the blueprint belongs: the open folder, or otherwise three levels
above the output directory (`<root>/_out/site/html-multi`). -/
def bpRoot (s : State) : System.FilePath :=
  if !s.tree.root.toString.isEmpty then s.tree.root else
  let out : System.FilePath := s.blueprint.outDir
  ((out.parent.bind (·.parent)).bind (·.parent)).getD out

/-- `AppMsg.declFound`. -/
def declFoundMsg (s : State) (name : String) (loc? : Option (System.FilePath × Nat)) :
    State × Array Cmd :=
  match loc? with
  | some (p, ln) =>
    -- the jump's "Looking for … / Opening …:…" is answered by the file
    let s := if s.message.startsWith "Looking for " ||
      (s.message.startsWith "Opening " && s.message.endsWith "…")
      then s.clearMessage else s
    -- the line is the file's on disk; an open tab with unsaved edits is searched again
    let ln := match s.allDocs.find? (fun d => d.doc.path == p && d.doc.dirty) with
      | some d => ((Search.declLine? d.buf.lines name).map (·.1)).getD ln
      | none => ln
    s.gotoLocation { path := p, selection := (⟨ln, 0⟩, ⟨ln, 0⟩) }
  | none =>
    s.say
      s!"{name} was not found in the project's .lean files \
        (Mathlib? use Go to Definition from a use)"

/-- With two groups and a web tab focused, the other group gets the focus (a jump opens there). -/
def toOtherGroupForJump (s : State) : State × Array Cmd :=
  if s.isSplit && s.cur.kind.isWeb then s.focusGroup (1 - s.activeGroup) else (s, #[])

/-- Jumps to declaration `n` of the project (a `lean:decl/` link, the `Lean` of the toolbar). -/
def jumpToDecl (s : State) (n : String) : State × Array Cmd :=
  let (s, c) := s.toOtherGroupForJump
  (s.withMessage s!"Looking for {n} in the project…", c.push (.io (.findDecl s.bpRoot n)))

/-- A jump to `url` from a web tab (or the viewer). See the module doc. -/
def webJump (s : State) (url : String) : State × Array Cmd :=
  match RunWebJump.parse? url with
  | some (.decl n) => s.jumpToDecl n
  | some (.source p l _) =>
    let (s, c) := s.toOtherGroupForJump
    (s.withMessage s!"Opening {p}:{l}…", c.push (.io (.findSource s.bpRoot p l)))
  | some (.ownSource p l _) =>
    let (s, c) := s.toOtherGroupForJump
    (s.withMessage s!"Opening IDEiL's source {p}:{l}…", c.push (.io (.findOwnSource p l)))
  | some (.scratch code) =>
    -- the focus stays where it is; Run uses the other group's file when a web tab is active
    let (s, c) := s.scratchFillFromPage code
    -- only the missing Lean file is told here: the engine label is the bridge's to update, and
    -- Run says itself why it cannot run
    let ctx := if s.isSplit && s.cur.kind.isWeb then s.swapped else s
    let msg := if ctx.scratchBlocked? (label := false) == some RunScratch.needsLeanTabMsg then
      RunScratch.needsLeanTabMsg else RunWebJump.scratchFilledMsg
    (s.withMessage msg, c)
  | some (.help topic) =>
    match RunHelp.topicPage? topic with
    | some page => s.helpManualAt page
    | none => s.say s!"The manual has no page for: {topic}"
  | none => s.say s!"Not a Lean link: {s.siteShown url}"

/-- `AppMsg.ownSourceFound`: opens the file of the own source of IDEiL read-only at its line, or
tells why there is none. IDEiL keeps `root`, so that the status bar can tell what the tab shows. -/
def ownSourceFoundMsg (s : State) (rel root : String) (loc? : Option (System.FilePath × Nat)) :
    State × Array Cmd :=
  match loc? with
  | some (p, ln) =>
    let s := { s with ownSourceRoot := root }
    let s := if s.message.startsWith "Opening IDEiL's source" then s.clearMessage else s
    s.gotoLocation { path := p, selection := (⟨ln, 0⟩, ⟨ln, 0⟩), readOnly := true }
  | none =>
    if root.isEmpty then
      s.say "IDEiL's source is not available (no Contents/Resources/src, no checkout; IDEIL_SOURCE)"
    else s.say s!"{rel} is not a file of IDEiL's source ({root})"

/-- Asks for the declarations of the page of tab `w`, unless they are known. A page that is not on
the served site documents none. -/
def webDeclsAsk (s : State) (w : WebTab) : State × Array Cmd :=
  let page := WebTab.pageOf w.url
  if w.declsPage == page then (s, #[]) else
  match s.site.url?.bind (RunWebJump.sitePage? · w.url) with
  | some rel =>
    (s.setWebTab { w with decls := #[], declsPage := "" },
      #[.io (.pageDecls w.id ⟨s.site.dir⟩ rel page)])
  | none => (s.setWebTab { w with decls := #[], declsPage := page, declsWanted := false }, #[])

/-- The `Lean` of the toolbar (and the strip button of the detached window) on tab `w`:

* the declaration of the node that the URL names, or otherwise of the nodes of the page (one: the
  jump; more than one: a pick);
* none: a message (the button is then dimmed);
* not known yet: IDEiL asks, and the answer acts. -/
def webLean (s : State) (w : WebTab) : State × Array Cmd :=
  let page := WebTab.pageOf w.url
  if w.declsPage != page then
    match s.site.url?.bind (RunWebJump.sitePage? · w.url) with
    | some rel =>
      ({ s.setWebTab { w with declsPage := "", declsWanted := true } with
          message := "Looking for the page's Lean declarations…" },
            #[.io (.pageDecls w.id ⟨s.site.dir⟩ rel page)])
    | none => s.say RunWebJump.noDeclMsg
  else
  let ns := w.leanTargets
  if ns.isEmpty then s.say RunWebJump.noDeclMsg else
  if h : ns.size = 1 then s.jumpToDecl ns[0] else
  let items := ns.map fun n => ({ label := n, action := .leanDecl s.bpRoot n } : PickItem)
  let q := ({ mode := .symbols, symbols := items, gui := s.isGui,
              titleOverride? := some RunWebJump.pickTitle } : QuickPickState).refresh
  ({ s with overlay := some (.quickPick q) }, #[])

/-- A build of the served site ended. The tabs `ids` forget the page declarations that they read. A
rebuild can change only the manifest of the site, and leave the page itself as it was. IDEiL reads
the node declarations of a graph page from that manifest. The tabs on a page of the site ask again.
-/
def webDeclsRefresh (s : State) (ids : Array Nat) : State × Array Cmd := Id.run do
  let mut s := s
  let mut cs : Array Cmd := #[]
  for id in ids do
    let some w := s.webTab? id | continue
    let w := { w with decls := #[], declsPage := "" }
    s := s.setWebTab w
    let (s', c) := s.webDeclsAsk w
    s := s'
    cs := cs ++ c
  return (s, cs)

/-- `AppMsg.webDecls`: the declarations of the page. They are removed when the tab moved on. -/
def webDeclsMsg (s : State) (id : Nat) (page : String) (ds : Array (String × Array String)) :
    State × Array Cmd :=
  match s.webTab? id with
  | some w =>
    if WebTab.pageOf w.url != page then (s, #[]) else
    let w' := { w with decls := ds, declsPage := page, declsWanted := false }
    let s := s.setWebTab w'
    let s := if s.message == "Looking for the page's Lean declarations…" then s.clearMessage else s
    if w.declsWanted then s.webLean w' else (s, #[])
  | none => (s, #[])

/-- Opens the site at `base` (`page#anchor` for a reveal). This is a web tab (used again when one
shows this site), the viewer of the terminal, or the browser. In the first two, `o.note?` replaces
the message of the open. -/
def openSiteAt (s : State) (base : String) (o : SiteOpen) : State × Array Cmd :=
  let url := match o.reveal? with
    | some (p, a) => RunWebJump.nodeUrl base p a
    | none => base
  let shown := s.siteShown url [base]
  if o.browser then (s.withMessage s!"Opening {shown} in the browser", #[.openUrl url]) else
  let (s, c) :=
    if s.isGui then s.openWebTab url "Blueprint" (reuse := (·.url.startsWith base)) (site := base)
    else (s.withMessage s!"Opening the blueprint viewer: {shown}", #[.io (.viewerOpen url)])
  match o.note? with
  | some n => (s.withMessage n, c)
  | none => (s, c)

/-- Serves the built site (or first builds it), and then opens it. -/
def askSite (s : State) (o : SiteOpen) : State × Array Cmd :=
  let b := s.blueprint
  if b.building then
    ({ s with site := { s.site with pending? := some o },
              message := "Opening the blueprint when the build finishes" }, #[])
  else if b.outExists then
    ({ s with site := { s.site with pending? := some { o with serveAsked := true } },
              message := "Serving the blueprint…" },
     #[.io (.serveSite b.outDir)])
  else
    let (s, cs) := RunBlueprint.startBuild s
    ({ s with site := { s.site with pending? := some o } }, cs)

/-- Blueprint: Open (and Open in Web View, Open in Browser, Reveal). The site is served, or
otherwise first served, or otherwise first built. -/
def openSite (s : State) (o : SiteOpen := {}) : State × Array Cmd :=
  let b := s.blueprint
  if !b.detected && b.outDir.isEmpty then s.say "No Verso blueprint in this workspace" else
  -- workspace trust: no site of a folder in restricted mode is served or shown
  if s.siteRefused then s.trustSiteRefused o else
  let (s, cs) := match s.site.url? with
    | some base =>
      if s.site.dir == b.outDir && b.outExists then s.openSiteAt base o else s.askSite o
    | none => s.askSite o
  -- the site is shown as it is; is it up to date? (`RunBlueprintFresh.bpCheckedMsg`)
  if b.outExists && !b.building && !s.bpAuto.checking then
    ({ s with bpAuto := { s.bpAuto with checking := true } },
      cs.push (.io (.blueprintCheck s.bpRoot .opened)))
  else (s, cs)

/-- `AppMsg.siteServed`. What the record of the site says of its marks (`marks`) is kept with its
URL (`SiteState.marks`), for the frame line of its tabs (`State.siteNote?`). -/
def siteServedMsg (s : State) (dir : System.FilePath) (url? : Option String) (err : String)
    (marks : SiteMarks := .unknown "its record was not read") : State × Array Cmd :=
  match url? with
  | some u =>
    let kept := (s.site.marks.filter (·.1 != u)).take 7
    let s := { s with site := { s.site with dir := dir.toString, url? := some u,
                                            marks := (u, marks) :: kept } }
    match s.site.pending? with
    | some o =>
      if o.serveOnly then
        ({ s with site := { s.site with pending? := none },
                  message := s!"Blueprint served at {s.siteShown u}" }, #[])
      else { s with site := { s.site with pending? := none } }.openSiteAt u o
    | none => s.say s!"Blueprint served at {s.siteShown u}"
  | none =>
    -- refused by workspace trust at the shell: the prompt, the open kept for after it
    if err == Trust.refusal .site then
      s.trustSiteRefused ((s.site.pending?.map fun o => { o with serveAsked := false }).getD {})
    else
    ({ s with site := { s.site with pending? := none },
              message := s!"Could not serve the blueprint: {err}" }, #[])

/-- Update hook: a blueprint open that waits for a build asks for the server after the build ended.
-/
def siteKick (s : State) : State × Array Cmd :=
  match s.site.pending? with
  | none => (s, #[])
  | some o =>
    let b := s.blueprint
    if o.serveAsked || b.building then (s, #[]) else
    if b.outExists then
      ({ s with site := { s.site with pending? := some { o with serveAsked := true } } },
        #[.io (.serveSite b.outDir)])
    else if let some c := b.lastExit? then
      ({ s with site := { s.site with pending? := none },
                message := s!"Blueprint build failed (exit {c}); see the Build panel" }, #[])
    else (s, #[])

/-- The full name of the declaration at the cursor (the innermost declaration of the outline with
its namespaces). Otherwise, this is the identifier there. -/
def declAtCursor (s : State) : String :=
  let enc := Chrome.enclosingSymbols s.cur.symbols s.buf.cur
  let decl? := enc.reverse.find? fun x => x.kind != "namespace" && x.kind != "section"
  match decl? with
  | some d =>
    -- Lean's document symbols give a `section` the namespace kind too; only a line that says
    -- `namespace` adds to the name (else `section Bounded` would give `….Bounded.norm_…`)
    let isNs (x : UISymbol) : Bool := x.kind == "namespace" &&
      !((s.buf.getLine x.range.1.line).trimAscii.toString.startsWith "section" ||
        (s.buf.getLine x.selection.1.line).trimAscii.toString.startsWith "section")
    let ns := (enc.filter isNs).map (·.name)
    let ns := ns.filter fun n => !d.name.startsWith (n ++ ".")
    ".".intercalate (ns.toList ++ [d.name])
  | none => RunDocs.wordAt s s.buf.cur

/-- Blueprint: Reveal in Blueprint. -/
def reveal (s : State) : State × Array Cmd :=
  -- only a Lean file's text has declarations (the Welcome tab's word is none)
  if !(s.cur.kind matches .text) || s.cur.lang != .lean then
    s.say "Reveal in Blueprint needs a Lean declaration: put the cursor on one in a Lean file" else
  let name := s.declAtCursor
  if name.isEmpty then s.say "No declaration at the cursor" else
  if !s.blueprint.outExists then s.say "No built blueprint yet (Blueprint: Build)" else
  (s.withMessage s!"Looking for {name} in the blueprint…",
    #[.io (.findNode s.blueprint.outDir name)])

/-- Blueprint: Build and Serve. This runs `vbp build`, and serves the site in process: at once when
the site exists, or otherwise after the build made it. -/
def buildAndServe (s : State) : State × Array Cmd :=
  if s.siteRefused then s.trustSiteRefused { serveOnly := true } else
  let outDir := s.blueprint.outDir
  let exists_ := s.blueprint.outExists
  let (s, cs) := RunBlueprint.startBuild s
  let s := s.withMessage "Building the blueprint (lake exe vbp build); serving it in process"
  if exists_ then
    ({ s with site := { s.site with pending? := some { serveOnly := true, serveAsked := true } } },
      cs.push (.io (.serveSite outDir)))
  else ({ s with site := { s.site with pending? := some { serveOnly := true } } }, cs)

/-- Blueprint: Stop Server. This stops the in-process server (and a `vbp --serve`, if one runs). -/
def stopSite (s : State) : State × Array Cmd :=
  let legacy : Array Cmd := if s.blueprint.serving then #[.blueprint .stop] else #[]
  if s.site.url?.isNone && legacy.isEmpty then s.say RunBlueprint.noServerMsg else
  ({ s with site := { s.site with url? := none, pending? := none },
            message := "Stopped the blueprint server" },
   (if s.site.url?.isSome then #[Cmd.io .stopSite] else #[]) ++ legacy)

/-- `AppMsg.revealFound`. -/
def revealFoundMsg (s : State) (name : String) (loc? : Option (String × String)) :
    State × Array Cmd :=
  match loc? with
  | some l => s.openSite { reveal? := some l }
  | none => s.say s!"{name} is not in the blueprint (no node names it)"

/-- Blueprint: Ready to Prove (see the module doc). -/
def openReady (s : State) : State × Array Cmd :=
  let b := s.blueprint
  if !b.detected && b.outDir.isEmpty then s.say "No Verso blueprint in this workspace" else
  if !b.outExists then s.say "No built blueprint yet (Blueprint: Build)" else
  (s.withMessage "Looking for the blueprint's Ready to Prove page…",
    #[.io (.findReadyPage b.outDir)])

/-- `AppMsg.readyPageFound`. -/
def readyPageFoundMsg (s : State) (page? : Option String) : State × Array Cmd :=
  match page? with
  | some p => s.openSite { reveal? := some (p, "") }
  | none => s.say RunWebJump.noReadyMsg

/-- A click on the toolbar of a web tab (the page itself belongs to the native view). -/
def webMouse (s : State) (m : Mouse) : Option (State × Array Cmd) :=
  if !s.cur.kind.isWeb || s.overlay.isSome || s.mode != .normal then none else
  match s.curWeb? with
  | none => none
  | some w =>
  let l := layout s
  if !(RunWebTab.area l).contains m.col m.row then none else
  match m.kind with
  | .press =>
    if m.button != .left then none else
    let s := { s with focus := .editor }
    match RunWebTab.buttonAt l m.col m.row (s.webSlim w) with
    | some .lean => some (s.webLean w)  -- the page's declarations
    | some a => some (s.webAction w a)
    | none => some (s, #[])
  | .drag | .release => some (s, #[])
  | _ => none

/-- A jump that the gate let through, from web tab `id` (see `webTabEvent`):

* A `lean:` or `ideil:` link of a page acts only when the pages of the tab can send it
  (`webLinkRefusal?`). Otherwise, the message tells why.
* A jump from the window of a detached page brings the main window to the front. The exception is a
  fill of the Scratchpad, which moves no focus.
* The `Lean` of the strip sends the own URL of the page (the declarations of the page). -/
def webJumpFrom (s : State) (id : Nat) (arg : String) : State × Array Cmd :=
  let w? := s.webTab? id
  let refusal? := if !WebGate.pageLink arg then none else
    match w? with
    | some w => s.webLinkRefusal? (State.webPages w) arg
    | none => s.webLinkRefusal? [""] arg
  match refusal? with
  | some msg => s.say msg
  | none =>
  let (s', c) := match RunWebJump.parse? arg, w? with
    | none, some w => if arg.toLower.startsWith "ideil:" then s.webJump arg else s.webLean w
    | _, _ => s.webJump arg
  let fill := RunWebJump.parse? arg matches some (.scratch _)
  if w?.any (·.detached) && !fill then (s', c.push (.io (.webTabGo id "main"))) else (s', c)

/-- `AppMsg.webEvent kind id arg` for web tabs (`id > 0`) and the viewer of the terminal. -/
def webTabEvent (s : State) (kind : String) (id : Nat) (arg : String) : State × Array Cmd :=
  if kind.startsWith "viewer" then
    let next : Array Cmd := #[.io .viewerNext]
    match kind with
    -- the viewer also shows the manual (Help: Documentation in the terminal): it says which
    | "viewerOpened" =>
      let docs := s.message.startsWith "Opening the documentation viewer"
      let what := if docs then "Documentation" else "Blueprint"
      -- the address as the toolbar would show it: the manual's viewer opens at its site's base
      (s.withMessage s!"{what} viewer open: {s.siteShown arg (if docs then [arg] else [])}", next)
    | "viewerEnded" => ({ s with webTabs := s.webTabs.filter (·.id != 0) }, #[])
    | "viewerOff" => (s.withMessage RunWeb.viewerOffMsg, #[.openUrl arg])
    | "viewer-jump" =>
      -- the viewer sends the link with the page it shows and the page it is going to
      let (url, pages) := match arg.splitOn "\t" with
        | u :: p :: rest => (u, p :: rest.filter (!·.isEmpty))
        | _ => (arg, [""])
      let (s, c) := if WebGate.pageLink url then
          match s.webLinkRefusal? pages url with
          | some m => s.say m
          | none => s.webJump url
        else
          -- its `Lean` button sends the page's own address: the page's declarations, as the
          -- toolbar's `Lean` of a web tab (the viewer's page kept as web tab 0 for the answer)
          let w : WebTab := { ((s.webTab? 0).getD { id := 0, url }) with url, detached := true }
          let s := s.setWebTab w
          s.webLean w
      (s, c ++ next)
    | "viewer-closed" =>
      ({ s.withMessage "Blueprint viewer closed" with webTabs := s.webTabs.filter (·.id != 0) },
        next)
    | _ => (s, next)
  else if kind == "jump" then
    -- a page's link acts only after a press in that page (`WebGate`); a tab that is gone has no
    -- press, so its links do not act
    let page := WebGate.pageLink arg
    let gate? : Option (WebVerdict × WebTab) := if !page then none else
      match s.webTab? id with
      | some w => let (v, g) := w.gate.admit .jump s.nowMs; some (v, { w with gate := g })
      | none => some (.noPress, default)
    match gate? with
    | some (.allow, w) => s.setWebTab w |>.webJumpFrom id arg
    | some (_, w) => (if w.id == 0 then s else s.setWebTab w, #[])
    | none => s.webJumpFrom id arg
  else
    -- a same-page fragment change (`nav`, no load follows) moves the tab's URL; a load (`done`)
    -- asks for the new page's declarations
    let s := match kind, s.webTab? id with
      | "nav", some w =>
        if WebTab.pageOf arg == WebTab.pageOf w.url && arg != w.url then
          s.setWebTab { w with url := arg } else s
      | _, _ => s
    let (s', c) := s.webTabMsg kind id arg
    match kind, s'.webTab? id with
    | "done", some w | "nav", some w => let (s2, c2) := s'.webDeclsAsk w; (s2, c ++ c2)
    | _, _ => (s', c)

end State

namespace RunWebJump

/-- Reveal in Blueprint, Blueprint: Open (and its Web View and Browser forms), Build and Serve, Stop
Server and Ready to Prove. The value is `none` for the other commands. The handler comes before
`RunBlueprint.handle` in `Command.handlers`, so these commands have precedence over the serve, stop
and open of that file. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c, s with
  | .blueprintReveal, s => some s.reveal
  | .blueprintServe, s => some s.buildAndServe
  | .blueprintStop, s => some s.stopSite
  | .blueprintOpen, s => some (s.openSite {})
  | .blueprintOpenWeb, s => some (s.openSite {})
  | .blueprintOpenBrowser, s => some (s.openSite { browser := true })
  | .blueprintWorkQueue, s => some s.openReady
  | _, _ => none

end RunWebJump

end Ideil.UI
