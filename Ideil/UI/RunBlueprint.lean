import Ideil.UI.RunWebTab

/-!
# Blueprint build, serve and cancel (round 4 B1)

The Verso blueprint of a workspace (`BlueprintMain.lean` / `VbpMain.lean` / `blueprint/`, or
`VersoBlueprint` in the manifest; `Ideil.Project.Workspace.blueprint?`) is built with `lake exe
vbp build --verbose` and served with `--serve` (an embedded preview server printing `Preview
URL: http://127.0.0.1:<port>/`). The reducer only asks (`Cmd.blueprint op`, run by
`EngineBridge.onBlueprint`) and hears back through `EngineUpdate.blueprint`
(`BlueprintUpdate` → `State.blueprint`, applied in `applyEngineUpdate`) and the Build panel
(`BuildData.kind`, summary `vbp build: …` / `vbp serve: …`).

Commands (palette, the macOS `Blueprint` menu, the clickable status item `▤ blueprint [:port]`
/ `| blueprint`, the Build tab's `[Cancel]` button):

* `blueprintBuild` / `blueprintServe` / `blueprintStop` / `buildCancel`.
* `blueprintOpen`: reads the built site (`AppJob.readBlueprint`) and B2's reader tab shows it
  (`Ideil/UI/RunBlueprintDoc.lean`). With no `_out` yet the build starts and the open waits
  (`pendingOpen.tab`).
* `blueprintOpenWeb` / `blueprintOpenBrowser`: the served site in B3's web window (the terminal
  falls back to the browser) or in the browser; when nothing is served, serve first and open
  once the URL is printed (`pendingOpen.web` / `.browser`, fired by `firePending` on a tick).
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace RunBlueprint

def noServerMsg : String := "No blueprint server is running (Blueprint: Build and Serve starts one)"
def noBuildMsg : String := "No build running"

/-- Show the Build tab with the panel and `msg`. -/
def showBuild (s : State) (msg : String) : State :=
  { s with panel := { s.panel with tab := .build }, build := { s.build with visible := true }, message := msg }

private def addPending (s : State) (f : BlueprintPending → BlueprintPending) : State :=
  { s with blueprint := { s.blueprint with pendingOpen := some (f (s.blueprint.pendingOpen.getD {})) } }

/-- Start `vbp build` (the state says `building` at once; the mirror confirms). -/
def startBuild (s : State) : State × Array Cmd :=
  let s := showBuild s "Building the blueprint (lake exe vbp build)"
  ({ s with blueprint := { s.blueprint with building := true, lastExit? := none } }, #[.blueprint .build])

/-- Start `vbp build --serve`. -/
def startServe (s : State) : State × Array Cmd :=
  let s := showBuild s "Building and serving the blueprint (lake exe vbp build --serve)"
  ({ s with blueprint := { s.blueprint with serving := true, building := true, url? := none } }, #[.blueprint .serve])

/-- The root the blueprint belongs to (the open folder, else above `_out/site/html-multi`). -/
def rootOf (s : State) : System.FilePath :=
  if !s.tree.root.toString.isEmpty then s.tree.root else
  let out : System.FilePath := s.blueprint.outDir
  ((out.parent.bind (·.parent)).bind (·.parent)).getD out

/-- B2: read the built site on a job; `AppMsg.blueprintRead` opens the reader tab
(`State.openBlueprintDoc`, `Ideil/UI/RunBlueprintDoc.lean`). -/
def readSite (s : State) : State × Array Cmd :=
  ({ s with message := "Reading the blueprint…" }, #[.io (.readBlueprint (rootOf s) s.blueprint.outDir)])

/-- `Blueprint: Open`: the built site in the reader tab (B2), else build first and open then. -/
def openBlueprint (s : State) : State × Array Cmd :=
  let b := s.blueprint
  if b.outExists && !b.building then readSite s
  else if b.building then
    ({ addPending s fun p => { p with tab := true } with message := "Opening the blueprint when the build finishes" }, #[])
  else
    let (s, cs) := startBuild s
    (addPending s fun p => { p with tab := true }, cs)

/-- `Blueprint: Open in Web View` / `Open in Browser`: the served site, else serve and open then. -/
def openServed (s : State) (web : Bool) : State × Array Cmd :=
  let b := s.blueprint
  match b.url? with
  | some url =>
    if web then s.openWebTab url "Blueprint" (reuse := (·.url.startsWith url))  -- round 5 B8: a web tab
    else ({ s with message := s!"Opening {url} in the browser" }, #[.openUrl url])
  | none =>
    let mark (s : State) := addPending s fun p => if web then { p with web := true } else { p with browser := true }
    if b.serving then
      ({ mark s with message := "Opening the blueprint once the server is up" }, #[])
    else
      let (s, cs) := startServe s
      (mark s, cs)

def handle : Command → State → Option (State × Array Cmd)
  | .blueprintBuild, s => some (startBuild s)
  | .blueprintServe, s => some (startServe s)
  | .blueprintStop, s =>
    some (if s.blueprint.serving then
      ({ s with message := "Stopping the blueprint server" }, #[.blueprint .stop])
    else ({ s with message := noServerMsg }, #[]))
  | .buildCancel, s =>
    some (if s.build.data.running then
      ({ s with message := "Cancelling the build" }, #[.blueprint .cancelBuild])
    else ({ s with message := noBuildMsg }, #[]))
  | .blueprintOpen, s => some (openBlueprint s)
  | .blueprintOpenWeb, s => some (openServed s true)
  | .blueprintOpenBrowser, s => some (openServed s false)
  | _, _ => none

/-- A pending open can fire: the build ended (tab), the URL is known or the server stopped
(web / browser). -/
def pendingReady (s : State) : Bool :=
  match s.blueprint.pendingOpen with
  | none => false
  | some p =>
    let b := s.blueprint
    (p.tab && !b.building && (b.lastExit?.isSome || b.outExists)) ||
    ((p.web || p.browser) && (b.url?.isSome || !b.serving))

/-- Fire the pending open (called from the tick when `pendingReady`). -/
def firePending (s : State) : State × Array Cmd := Id.run do
  let some p := s.blueprint.pendingOpen | return (s, #[])
  let b := s.blueprint
  let mut s := { s with blueprint := { b with pendingOpen := none } }
  let mut cs : Array Cmd := #[.redraw]
  if p.tab && !b.building then
    if b.lastExit? == some 0 || (b.lastExit?.isNone && b.outExists) then
      let (s', cs') := readSite s  -- B2: the reader tab, once the site is read
      s := s'
      cs := cs ++ cs'
    else
      s := { s with message := s!"Blueprint build failed (exit {b.lastExit?.getD 1}); see the Build panel" }
  if p.web || p.browser then
    match b.url? with
    | some url =>
      if p.web then
        let (s', c') := s.openWebTab url "Blueprint" (reuse := (·.url.startsWith url))  -- round 5 B8
        s := s'
        cs := cs ++ c'
      if p.browser then
        s := { s with message := s!"Opening {url} in the browser" }
        cs := cs.push (.openUrl url)
    | none =>
      if !b.serving then s := { s with message := "The blueprint server stopped before it printed its URL; see the Build panel" }
      else s := { s with blueprint := { s.blueprint with pendingOpen := some { p with tab := false } } }
  return (s, cs)

end RunBlueprint

end Ideil.UI
