/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunWebTab

/-!
# Blueprint build, serve and cancel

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
* `blueprintOpen`: the blueprint in a web tab (`Ideil/UI/RunWebJump.lean`).
* `blueprintOpenWeb` / `blueprintOpenBrowser`: the served site in a web tab (the terminal falls
  back to the browser) or in the browser; when nothing is served, serve first and open
  once the URL is printed (`pendingOpen.web` / `.browser`, fired by `firePending` on a tick).

`RunWebJump.handle` comes first in `Command.handlers` and takes `blueprintServe`,
`blueprintStop`, `blueprintOpenWeb` and `blueprintOpenBrowser` (the in-process server), so through
`Command.run` only `blueprintBuild` and `buildCancel` reach `RunBlueprint.handle`.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace RunBlueprint

/-- The status message of Blueprint: Stop with no server running. -/
def noServerMsg : String := "No blueprint server is running (Blueprint: Build and Serve starts one)"
/-- The status message of Build: Cancel with no build running. -/
def noBuildMsg : String := "No build running"

/-- `s` with the panel open on the Build tab and `msg` in the status line. -/
def showBuild (s : State) (msg : String) : State :=
  { s with panel := { s.panel with tab := .build }, build := { s.build with visible := true },
           message := msg }

private def addPending (s : State) (f : BlueprintPending → BlueprintPending) : State :=
  { s with blueprint :=
             { s.blueprint with pendingOpen := some (f (s.blueprint.pendingOpen.getD {})) } }

/-- Start `vbp build` (the state says `building` at once; the mirror confirms). -/
def startBuild (s : State) : State × Array Cmd :=
  let s := showBuild s "Building the blueprint (lake exe vbp build)"
  ({ s with blueprint := { s.blueprint with building := true, lastExit? := none } },
    #[.blueprint .build])

/-- Start `vbp build --serve`. -/
def startServe (s : State) : State × Array Cmd :=
  let s := showBuild s "Building and serving the blueprint (lake exe vbp build --serve)"
  ({ s with blueprint := { s.blueprint with serving := true, building := true, url? := none } },
    #[.blueprint .serve])

/-- `Blueprint: Open in Web View` / `Open in Browser`: the served site, else serve and open then. -/
def openServed (s : State) (web : Bool) : State × Array Cmd :=
  let b := s.blueprint
  match b.url? with
  | some url =>
    if web then s.openWebTab url "Blueprint" (reuse := (·.url.startsWith url))
    else (s.withMessage s!"Opening {url} in the browser", #[.openUrl url])
  | none =>
    let mark (s : State) := addPending s fun p => if web then
      { p with web := true } else { p with browser := true }
    if b.serving then
      ({ mark s with message := "Opening the blueprint once the server is up" }, #[])
    else
      let (s, cs) := startServe s
      (mark s, cs)

/-- Blueprint: Build / Build and Serve / Stop / Open in Web View / Open in Browser and Build:
Cancel; `none` for the other commands. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c, s with
  | .blueprintBuild, s => some (startBuild s)
  | .blueprintServe, s => some (startServe s)
  | .blueprintStop, s =>
    some (if s.blueprint.serving then
      (s.withMessage "Stopping the blueprint server", #[.blueprint .stop])
    else s.say noServerMsg)
  | .buildCancel, s =>
    some (if s.build.data.running then
      (s.withMessage "Cancelling the build", #[.blueprint .cancelBuild])
    else s.say noBuildMsg)
  | .blueprintOpenWeb, s => some (openServed s true)
  | .blueprintOpenBrowser, s => some (openServed s false)
  | _, _ => none

/-- A pending open can fire: the URL is known or the server stopped. -/
def pendingReady (s : State) : Bool :=
  match s.blueprint.pendingOpen with
  | none => false
  | some p =>
    let b := s.blueprint
    ((p.web || p.browser) && (b.url?.isSome || !b.serving))

/-- Fire the pending open (called from the tick when `pendingReady`). -/
def firePending (s : State) : State × Array Cmd := Id.run do
  let some p := s.blueprint.pendingOpen | return (s, #[])
  let b := s.blueprint
  let mut s := { s with blueprint := { b with pendingOpen := none } }
  let mut cs : Array Cmd := #[.redraw]
  if p.web || p.browser then
    match b.url? with
    | some url =>
      if p.web then
        let (s', c') := s.openWebTab url "Blueprint" (reuse := (·.url.startsWith url))
        s := s'
        cs := cs ++ c'
      if p.browser then
        s := s.withMessage s!"Opening {url} in the browser"
        cs := cs.push (.openUrl url)
    | none =>
      if !b.serving then
        s := s.withMessage
          "The blueprint server stopped before it printed its URL; see the Build panel"
      else s := { s with blueprint := { s.blueprint with pendingOpen := some p } }
  return (s, cs)

end RunBlueprint

end Ideil.UI
