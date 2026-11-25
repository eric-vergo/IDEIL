/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunBlueprintFresh

/-!
# The generated blueprint site in the reducer

A project without a Verso blueprint gets a blueprint site generated from its compiled code
(`Ideil.Project.CodeSite`): **Blueprint: Open** (and Open in Web View / in Browser) opens it,
**Blueprint: Open Site Generated from Code** opens it in any project (one with a Verso blueprint
too; the in-process server then serves the generated site until the blueprint is opened again),
generating it first when there is none; **Blueprint: Build** generates it again from the modules
whose build changed, **Blueprint: Rebuild (force)** from every module; **Reveal in Blueprint**
finds the declaration's node in it. While the site is generated the message line says what the
generator's kernel replay is doing (`AppMsg.codeSiteProgress`), and **Build: Cancel** stops the
generation with its replay (`AppJob.codeSiteCancel`). The handler comes before
`RunWebJump.handle`, and it takes these commands only when the workspace has no Verso blueprint: no
blueprint was detected, or the
shell answered that the detected one is not a Verso blueprint (`AppJob.codeSiteCheck`, sent once
per root while no site of the detected blueprint exists). A LaTeX blueprint (leanblueprint's
`blueprint/` folder, `Ideil.Project.Workspace.latexBlueprint?`) is not a Verso blueprint: its
workspace takes these commands, and they say first that IDEiL does not build it
(`BlueprintState.latexMsg`, `codeSiteSay`), also in the trust prompt of a restricted folder.
**Build and Serve** serves the generated site in process (generated first when there is none).

* **Open**: the shell is asked first (`codeSiteCheck`): a site generated before is served at once
  (`AppJob.serveCodeSite`, the in-process server; `AppMsg.siteServed` opens it as for any site) and,
  when the check found it stale, generated again in the background; with no site the open waits
  for the generation (`AppJob.codeSite`).
* **Freshness**: the site follows the build. When a Lake build ends while the site is shown, the
  shell checks it (`codeSiteKick`), and so does a save of one of the project's Comparator
  challenges (no build of the default targets rebuilds them, and each headline's verdict comes
  from its challenge); out of date →
  the pages get the blueprint banner
  (`RunBlueprintFresh.bannerJs`, also on a page of it that loads while it is generated again) and
  the site is generated again; when that ends the site's tabs reload where they were
  (`RunBlueprintFresh.keepReloadJs`). A check's answer regenerates in the background only while the
  site is shown. A Build or Rebuild (force) during a generation runs once it ends (forced if any of
  them was), also when it failed.
* **Workspace trust**: generating reads the project's environment, which runs its code, and no site
  of a restricted folder is served or shown: in a folder known to be restricted the open waits for
  the trust prompt (`CodeSiteView.afterTrust?`, resumed by `codeSiteAfterTrust` from
  `State.trustGrantedMsg`); with no answer yet the shell's chokepoint refuses the jobs and their
  refusal (`AppMsg.codeSiteDone` with `refused`, `AppMsg.siteServed` with the refusal) leads to the
  same prompt.
-/

namespace Ideil.UI

namespace State

/-- The project the generated site is of: the workspace root. -/
def codeRoot (s : State) : System.FilePath := s.bpRoot

/-- The workspace has no Verso blueprint: none was detected, or the detected folder is not one. -/
def noVersoBlueprint (s : State) : Bool :=
  !s.tree.root.toString.isEmpty &&
    (!s.blueprint.detected ||
      (s.codeSite.root == s.codeRoot.toString && s.codeSite.verso? == some false &&
        !s.blueprint.outExists))

/-- `msg` led by what a LaTeX blueprint is to IDEiL (`BlueprintState.latexMsg`), when the workspace
has one: the Blueprint commands then say why they take the generated site. -/
def codeSiteSay (s : State) (msg : String) : String :=
  if s.blueprint.latex then s!"{BlueprintState.latexMsg}. {msg}" else msg

/-- The generated site is refused by workspace trust: the Lake project is known to be restricted. -/
def codeSiteRefused (s : State) : Bool :=
  match s.trust.lakeLevel? with
  | some t => s.trust.enabled && !allowed t (.io (.codeSite s.codeRoot false))
  | none => false

/-- The first lines of the prompt a refused generated site opens. -/
def codeSiteWhy : Array String :=
  #["IDEiL generates this folder's blueprint site from its build,",
    "which runs the project's code,",
    "only once you trust the folder."]

/-- `s` with the generated site's view for the current root (a new root starts afresh). -/
def codeView (s : State) : CodeSiteView :=
  if s.codeSite.root == s.codeRoot.toString then s.codeSite
  else { root := s.codeRoot.toString, buildSeen := s.codeSite.buildSeen }

/-- `s` with view `v`. -/
def withCode (s : State) (v : CodeSiteView) : State := { s with codeSite := v }

/-- The web tabs that show the generated site. -/
def codeSiteTabs (s : State) : Array WebTab :=
  match s.site.url? with
  | some base =>
    if s.site.dir != s.codeSite.dir || s.codeSite.dir.isEmpty then #[]
    else s.webTabs.filter (·.url.startsWith base)
  | none => #[]

/-- The banner on the generated site's tabs. -/
def codeSiteBanner (s : State) (kind text : String) : Array Cmd :=
  s.codeSiteTabs.map fun w =>
    .io (.webTabEval w.id s!"banner-{kind}" (RunBlueprintFresh.bannerJs kind text))

/-- A refused open: it waits for the folder's trust and the prompt opens (on a workspace with a
LaTeX blueprint, the prompt's first line says that IDEiL does not build it). -/
def codeSiteTrustRefused (s : State) (o : SiteOpen) : State × Array Cmd :=
  let s := s.withCode
    { s.codeView with pending? := none, afterTrust? := some o, generating := false }
  let why := if s.blueprint.latex then BlueprintState.latexWhy ++ codeSiteWhy
    else codeSiteWhy
  match s.openTrustPrompt? why with
  | some s => (s, #[])
  | none => s.say (s.codeSiteSay (Trust.refusal .blueprint))

/-- Serve the generated site `dir` and open it then (`o`). -/
def serveCodeSite (s : State) (dir : String) (o : SiteOpen) : State × Array Cmd :=
  match s.site.url? with
  | some base =>
    if s.site.dir == dir then s.openSiteAt base o
    else
      ({ s with site := { s.site with pending? := some { o with serveAsked := true } },
                message := "Serving the generated blueprint…" },
        #[.io (.serveCodeSite s.codeRoot dir)])
  | none =>
    ({ s with site := { s.site with pending? := some { o with serveAsked := true } },
              message := "Serving the generated blueprint…" },
      #[.io (.serveCodeSite s.codeRoot dir)])

/-- Generate the site (`force`: every module read again); while a generation runs, the request
is kept (a forced one stays forced) and runs once that one ends. -/
def generateCodeSite (s : State) (force : Bool) (msg : String) : State × Array Cmd :=
  let v := s.codeView
  if v.generating then
    let s := s.withCode { v with again := true, againForce := v.againForce || force }
    if force then
      (s.withMessage "Blueprint: Rebuild (force) runs once the running generation ends", #[.redraw])
    else (s, #[])
  else
  ((s.withCode { v with generating := true, again := false, againForce := false, genForce := force,
                        waiting? := none }).withMessage msg,
    #[.io (.codeSite s.codeRoot force), .redraw])

/-- Blueprint: Open (and its forms) on a project without a Verso blueprint. -/
def openCodeSite (s : State) (o : SiteOpen) (forced : Bool := false) : State × Array Cmd :=
  if s.codeSiteRefused then s.codeSiteTrustRefused o else
  let v := { s.codeView with forced := forced || s.codeView.forced }
  if !v.dir.isEmpty then
    let (s, cs) := s.withCode v |>.serveCodeSite v.dir o
    -- the site is shown as it is; is it up to date?
    if v.checking || v.generating then (s, cs)
    else (s.withCode { s.codeView with checking := true },
      cs.push (.io (.codeSiteCheck s.codeRoot)))
  else
    ((s.withCode { v with pending? := some o, checking := true }).withMessage
        (if s.blueprint.latex then
          s.codeSiteSay "Looking for the site generated from the compiled code…"
        else "No Verso blueprint: looking for a site generated from the compiled code…"),
      #[.io (.codeSiteCheck s.codeRoot), .redraw])

/-- `AppMsg.codeSiteChecked`; `challenges` is kept as `CodeSiteView.challengeSrcs`. -/
def codeSiteCheckedMsg (s : State) (root : System.FilePath) (verso : Bool)
    (dir? : Option System.FilePath) (stale? : Option SiteStale)
    (challenges : Array System.FilePath := #[]) : State × Array Cmd :=
  if root.toString != s.codeRoot.toString then (s, #[]) else
  -- a site another generator wrote, or one without a record, is not shown before it is generated
  -- again (`SiteStale.unserved`)
  let dir? := if stale?.any (·.unserved) then none else dir?
  let v := { s.codeView with checking := false, verso? := some verso,
                             dir := (dir?.map (·.toString)).getD
                               (if stale?.any (·.unserved) then "" else s.codeView.dir),
                             challengeSrcs := challenges.map (·.toString) }
  let s := s.withCode v
  match v.pending? with
  | some o =>
    if verso && !v.forced then
      -- a Verso blueprint after all: the usual open
      (s.withCode { v with pending? := none }).openSite o
    else if v.dir.isEmpty then
      s.generateCodeSite false (if v.forced then
          "Generating the blueprint site from the compiled code…"
        else if s.blueprint.latex then
          s.codeSiteSay "Generating a blueprint site from the compiled code…"
        else "No Verso blueprint: generating a blueprint site from the compiled code…")
    else
      let (s, cs) := (s.withCode { v with pending? := none }).serveCodeSite v.dir o
      match stale? with
      | some why =>
        let (s, c2) :=
          s.generateCodeSite false s!"Blueprint out of date ({why.text}): regenerating…"
        (s.withCode { s.codeSite with stale? := some why }, cs ++ c2)
      | none => (s, cs)
  | none =>
    -- regenerated in the background only while the site is shown (a check to learn whether the
    -- detected blueprint is a Verso one regenerates nothing nobody asked for)
    match stale?, v.dir.isEmpty, s.codeSiteTabs.isEmpty with
    | some why, false, false =>
      let (s, cs) :=
        s.generateCodeSite false s!"Blueprint out of date ({why.text}): regenerating…"
      let s := s.withCode { s.codeSite with stale? := some why }
      (s, cs ++ s.codeSiteBanner "building"
        s!"⟳ Regenerating the blueprint ({why.text}): the pages reload when it is done")
    | _, _, _ => (s, #[])

/-- How long a generation that waits for another one waits before it is asked again (ms). -/
def codeSiteRetryMs : Nat := 1000

/-- `AppMsg.codeSiteBusy`: another running generation of the project holds its lock; this one
stays wanted (`generating`) and is asked again every `codeSiteRetryMs` until it starts, the
message line saying for whom it waits and how to stop waiting. -/
def codeSiteBusyMsg (s : State) (root : System.FilePath) (who : String) : State × Array Cmd :=
  if root.toString != s.codeRoot.toString || !s.codeView.generating then (s, #[]) else
  ((s.withCode { s.codeView with waiting? := some who, retryAt := s.nowMs + codeSiteRetryMs })
      |>.withMessage s!"Blueprint: waiting for another generation of this site ({who}); \
        Build: Cancel stops waiting", #[.redraw])

/-- Build: Cancel while a generation waits for another one: it stops waiting and does not run
(an open that waited for it is dropped). -/
def codeSiteStopWaiting (s : State) : State × Array Cmd :=
  ((s.withCode { s.codeView with waiting? := none, generating := false, again := false,
                                 againForce := false, pending? := none }).withMessage
      "Blueprint: stopped waiting for the other generation; this site was not generated",
    #[.redraw])

/-- Build: Cancel while the site is generated: the generation is stopped (`AppJob.codeSiteCancel`:
the generator and its kernel replay end) and its answer says so; a Build or Rebuild (force) asked
for while it ran does not run. -/
def codeSiteCancelRunning (s : State) : State × Array Cmd :=
  ((s.withCode { s.codeView with again := false, againForce := false }).withMessage
      "Blueprint: cancelling the generation of the site…",
    #[.io (.codeSiteCancel s.codeRoot), .redraw])

/-- `AppMsg.codeSiteProgress`: while the site is generated, the message line says what the
generator's kernel replay is doing (its start, each module, its end); a line whose acceptance is
the compiled build's comes with its short form (`short`), the qualification first. -/
def codeSiteProgressMsg (s : State) (root : System.FilePath) (line : String)
    (short : String := "") : State × Array Cmd :=
  if root.toString != s.codeRoot.toString || !s.codeView.generating then (s, #[]) else
  let pre := "Blueprint: generating the site"
  (s.withMessageShort s!"{pre} from the compiled code; {line}"
    (if short.isEmpty then "" else s!"{pre}; {short}"), #[.redraw])

/-- `AppMsg.codeSiteDone`: the message line says `message`, with its short form `short` (empty:
none; `State.withMessageShort`). -/
def codeSiteDoneMsg (s : State) (root : System.FilePath) (ok refused : Bool) (message : String)
    (dir? : Option System.FilePath) (short : String := "") : State × Array Cmd :=
  if root.toString != s.codeRoot.toString then (s, #[]) else
  let v := { s.codeView with generating := false, waiting? := none }
  if refused then s.withCode v |>.codeSiteTrustRefused (v.pending?.getD {}) else
  if !ok then
    let s := (s.withCode { v with pending? := none }).withMessage message
    let failed := s.codeSiteBanner "failed" s!"Blueprint generation failed: {message}"
    -- a Build or Rebuild (force) asked for while this ran still runs
    if v.again then
      let (s, cs) := s.generateCodeSite v.againForce message
      (s, cs ++ failed)
    else (s, #[.redraw] ++ failed)
  else
  let dir := (dir?.map (·.toString)).getD v.dir
  let v := { v with dir, stale? := none }
  let s := (s.withCode v).withMessageShort message short
  -- a check found it stale, or a Build or Rebuild (force) came, while this ran: once more
  if v.again then s.generateCodeSite v.againForce message else
  match v.pending? with
  | some o =>
    -- the build message (the declarations, the kernel replay) is shown once it is open
    (s.withCode { v with pending? := none, forced := false }).serveCodeSite dir
      { o with note? := some message }
  | none =>
    -- generated again in the background: the tabs that show it reload where they were, and
    -- read their page declarations again
    let tabs := s.codeSiteTabs
    let (s, decls) := (s.withCode { s.codeSite with restore := tabs.map (·.id) }).webDeclsRefresh
      (tabs.map (·.id))
    (s, #[.redraw] ++ tabs.map (fun w =>
      .io (.webTabEval w.id "keep-reload" RunBlueprintFresh.keepReloadJs)) ++ decls)

/-- Reveal in Blueprint in the generated site: the node of the declaration at the cursor. -/
def revealCodeSite (s : State) : State × Array Cmd :=
  if !(s.cur.kind matches .text) || s.cur.lang != .lean then
    s.say "Reveal in Blueprint needs a Lean declaration: put the cursor on one in a Lean file" else
  let name := s.declAtCursor
  if name.isEmpty then s.say "No declaration at the cursor" else
  let v := s.codeView
  if v.dir.isEmpty then s.say "No generated blueprint yet (Blueprint: Open)" else
  ((s.withCode { v with revealing := true }).withMessage s!"Looking for {name} in the blueprint…",
    #[.io (.findNode v.dir name)])

/-- `AppMsg.revealFound` for the generated site (`none`: not ours). -/
def codeSiteRevealFound? (s : State) (name : String) (loc? : Option (String × String)) :
    Option (State × Array Cmd) :=
  if !s.codeSite.revealing then none else
  let s := s.withCode { s.codeSite with revealing := false }
  some <| match loc? with
    | some l => s.openCodeSite { reveal? := some l }
    | none => s.say s!"{name} has no node in the generated blueprint"

/-- After **Trust**: a kept open of the generated site runs. -/
def codeSiteAfterTrust (s : State) : State × Array Cmd :=
  match s.codeSite.afterTrust? with
  | some o => (s.withCode { s.codeSite with afterTrust? := none }).openCodeSite o
  | none => (s, #[])

/-- Whether the reducer's commands `cmds` save a file of the project at `root` that is not a Lean
file (a Lean edit counts once it is built): a leanblueprint TeX file, a README, … ; or the
project's Comparator challenges (`CodeSiteView.challengeSrcs`), which no build of the default
targets rebuilds and whose statements and verdicts the headlines show. -/
def savesStatementsSource (s : State) (cmds : Array Cmd) (root : String) : Bool :=
  let challenges := s.codeView.challengeSrcs
  let counts (p : String) : Bool :=
    !root.isEmpty && p.startsWith (root ++ "/") &&
      (!p.endsWith ".lean" || challenges.contains p)
  if cmds.any (· matches .saveAll) then
    s.allDocs.any fun d => d.doc.dirty && counts d.doc.path.toString
  else (cmds.any (· matches .save) && counts s.doc.path.toString) ||
    cmds.any fun | .saveAs p _ => counts p.toString | _ => false

/-- Update hook: a root with a detected blueprint but no site is asked whether it is a Verso
one (once, on a tick: the blueprint mirror is applied there); the end of a Lake build while the
generated site is shown asks whether it is stale, and so does a save of a file of the project
that is not a Lean file or is one of its Comparator challenges (`savesStatementsSource`: the
informal statements' sources and the headline's), with the same
debounce as a Verso blueprint's rebuild on save (`BpAuto.debounceMs`); a generation that waits for
another one is asked again (`codeSiteRetryMs`). -/
def codeSiteKick (s : State) (e : Ideil.Term.Event) (cmds : Array Cmd := #[]) :
    State × Array Cmd := Id.run do
  let running := s.build.data.running && s.build.data.kind == .lake
  let v := s.codeView
  let mut s := s
  let mut out : Array Cmd := #[]
  if s.tree.root.toString.isEmpty then return (s, out)
  -- is the detected blueprint a Verso one?
  if e matches .tick _ && s.blueprint.detected && !s.blueprint.outExists && v.verso?.isNone &&
      !v.checking && s.codeSite.root != s.codeRoot.toString then
    s := s.withCode { v with checking := true }
    out := out.push (.io (.codeSiteCheck s.codeRoot))
  let v := s.codeView
  if v.buildSeen && !running && !v.dir.isEmpty && !v.checking && !v.generating &&
      !s.codeSiteTabs.isEmpty then
    s := s.withCode { v with checking := true }
    out := out.push (.io (.codeSiteCheck s.codeRoot))
  if s.codeSite.buildSeen != running then
    s := s.withCode { s.codeView with buildSeen := running }
  -- a saved statements source while the site is shown: checked once the saves settle
  let v := s.codeView
  if !v.dir.isEmpty && !s.codeSiteTabs.isEmpty && s.savesStatementsSource cmds s.codeRoot.toString
  then
    s := s.withCode { v with saveCheckAt? := some (s.nowMs + BpAuto.debounceMs) }
  if e matches .tick _ then
    let v := s.codeView
    if let some t := v.saveCheckAt? then
      if s.nowMs ≥ t && !v.checking && !v.generating then
        s := s.withCode { v with saveCheckAt? := none, checking := true }
        out := out.push (.io (.codeSiteCheck s.codeRoot))
    -- a generation waiting for another one: asked again (one request at a time)
    let v := s.codeView
    if v.generating && v.waiting?.isSome && s.nowMs ≥ v.retryAt then
      s := s.withCode { v with waiting? := none }
      out := out.push (.io (.codeSite s.codeRoot v.genForce))
  -- a tab reloaded after a generation: back to where it was; a page of a stale site loaded while
  -- it is generated again: the banner says so
  if let .app (.webEvent "done" id _) := e then
    if s.codeSite.restore.contains id then
      s := s.withCode { s.codeSite with restore := s.codeSite.restore.filter (· != id) }
      out := out.push (.io (.webTabEval id "restore-scroll" RunBlueprintFresh.restoreJs))
    else if let some why := s.codeSite.stale? then
      if s.codeSite.generating && s.codeSiteTabs.any (·.id == id) then
        out := out.push (.io (.webTabEval id "banner-building" (RunBlueprintFresh.bannerJs
          "building"
          s!"⟳ Regenerating the blueprint ({why.text}): the pages reload when it is done")))
  return (s, out)

end State

namespace RunCodeSite

/-- Blueprint: Open / Open in Web View / Open in Browser, Build, Rebuild (force), Build and Serve
and Reveal on a project without a Verso blueprint; `none` otherwise (the Verso blueprint's
handlers take them). -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  if c == .buildCancel && s.codeView.waiting?.isSome then some s.codeSiteStopWaiting else
  -- a running generation is cancelled unless a Lake build runs, which Build: Cancel stops first
  if c == .buildCancel && s.codeView.generating && !s.build.data.running then
    some s.codeSiteCancelRunning else
  if c == .blueprintCodeSite then
    some <| if s.tree.root.toString.isEmpty then
        s.say "The generated blueprint needs an open folder"
      else s.openCodeSite {} (forced := true)
  else
  if !s.noVersoBlueprint then none else
  match c with
  | .blueprintOpen | .blueprintOpenWeb => some (s.openCodeSite {})
  | .blueprintOpenBrowser => some (s.openCodeSite { browser := true })
  -- Build and Serve: the generated site, generated first when there is none, served in process
  | .blueprintServe => some (s.openCodeSite { serveOnly := true })
  | .blueprintBuild =>
    some <| if s.codeSiteRefused then s.codeSiteTrustRefused { serveOnly := true } else
      s.generateCodeSite false
        (s.codeSiteSay "Generating the blueprint site from the compiled code…")
  | .blueprintRebuildForce =>
    some <| if s.codeSiteRefused then s.codeSiteTrustRefused { serveOnly := true } else
      s.generateCodeSite true (s.codeSiteSay "Generating the blueprint site from every module…")
  | .blueprintReveal => some s.revealCodeSite
  | _ => none

end RunCodeSite

end Ideil.UI
