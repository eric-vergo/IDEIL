import Ideil.UI.RunCore

/-!
# Blueprint build, serve and build cancel (round 4 B1)

Commands (palette, the macOS `Blueprint` menu, the status item, the Build panel's `[Cancel]`):

- `Blueprint: Build` → `Cmd.blueprint .build`: `lake exe vbp build --verbose` in the workspace
  root, in the build slot (single-flight with `lake build`); its output fills the Build tab
  (`vbp build: …`, progress lines dimmed, `error: file:l:c:` lines as entries).
- `Blueprint: Build and Serve` → `.serve`: the same with `--serve`, in its own slot; the Build tab
  shows it; the status item reads `§ blueprint :<port>` once `Preview URL: …` is printed.
- `Blueprint: Stop Server` → `.stop` (SIGTERM, then SIGKILL, to `lake`, `vbp` and `python3`).
- `Blueprint: Open in Browser`: the URL when serving (`Cmd.openUrl`), else start the server and
  open the page when the URL arrives (`BlueprintState.pendingOpen`, `blueprintKick`).
- `Blueprint: Open in Web View` (GUI): B3's web window once it exists (hook below).
- `Blueprint: Open` (B2 placeholder) and `Blueprint: Work Queue` (B5 placeholder).
- `Build: Cancel` → `.cancelBuild`: the running build in the Build tab (either kind).

The bridge (`EngineBridge.onBlueprint`, poll step 4c) mirrors the runs into
`EngineUpdate.blueprint`; `applyEngineUpdate` merges it (`BlueprintState.apply`).
-/

namespace Ideil.UI

namespace State

/-- Show the Build tab (the run's output lands there). -/
def showBuildTab (s : State) : State :=
  { s with panel := { s.panel with tab := .build } }

def blueprintBuild (s : State) : State × Array Cmd :=
  ({ s.showBuildTab with message := "Blueprint: building (lake exe vbp build)" }, #[.blueprint .build])

def blueprintServe (s : State) : State × Array Cmd :=
  match s.blueprint.serving, s.blueprint.url? with
  | true, some u => ({ s with message := s!"Blueprint: already serving at {u}" }, #[])
  | true, none => ({ s with message := "Blueprint: the server is starting" }, #[])
  | false, _ =>
    ({ s.showBuildTab with message := "Blueprint: building and serving (lake exe vbp build --serve)" },
     #[.blueprint .serve])

def blueprintStop (s : State) : State × Array Cmd :=
  if !s.blueprint.serving then ({ s with message := "No blueprint server running" }, #[]) else
  ({ s with message := "Blueprint: server stopped", blueprint := { s.blueprint with pendingOpen := none } },
   #[.blueprint .stop])

/-- Serve (unless serving) and open the page once the URL arrives (`blueprintKick`; `web`: in
B3's web window, else the browser). -/
def serveThenOpen (s : State) (web : Bool := false) : State × Array Cmd :=
  let s := { s with blueprint := { s.blueprint with pendingOpen := some (false, web) } }
  if s.blueprint.serving then ({ s with message := "Blueprint: the page opens when the server is up" }, #[])
  else
    let (s, c) := s.blueprintServe
    ({ s with message := "Blueprint: starting the server; the page opens when it is up" }, c)

def blueprintOpenBrowser (s : State) : State × Array Cmd :=
  match s.blueprint.url?, s.blueprint.serving with
  | some u, true => ({ s with message := s!"Opened {u}" }, #[.openUrl u])
  | _, _ => s.serveThenOpen

/-- B3's web window (the terminal's `webOpen` falls back to the browser with a message). -/
def blueprintOpenWeb (s : State) : State × Array Cmd :=
  match s.blueprint.url?, s.blueprint.serving with
  | some u, true => ({ s with message := s!"Opening {u}" }, #[.io (.webOpen u "Blueprint")])
  | _, _ => s.serveThenOpen (web := true)

/-- B2 placeholder: the reader tab. Opens the served contents page in the browser meanwhile. -/
def blueprintOpen (s : State) : State × Array Cmd :=
  let dir := if s.blueprint.outDir.isEmpty then "_out/site/html-multi" else s.blueprint.outDir
  let msg := s!"Blueprint reader lands with B2; built site at {dir}"
  match s.blueprint.serving, s.blueprint.url? with
  | true, some u => ({ s with message := msg }, #[.openUrl u])
  | _, _ => ({ s with message := msg }, #[])

def blueprintWorkQueue (s : State) : State × Array Cmd :=
  ({ s with message := "Blueprint work queue lands with B5" }, #[])

def buildCancel (s : State) : State × Array Cmd :=
  if !s.build.data.running then ({ s with message := "No build running" }, #[]) else
  ({ s with message := "Build: cancelling" }, #[.blueprint .cancelBuild])

/-- After each event: a pending open whose URL arrived opens it. -/
def blueprintKick (s : State) : State × Array Cmd :=
  match s.blueprint.pendingOpen, s.blueprint.url?, s.blueprint.serving with
  | some (_, web), some u, true =>
    ({ s with blueprint := { s.blueprint with pendingOpen := none }, message := s!"Opened {u}" },
     #[if web then .io (.webOpen u "Blueprint") else .openUrl u])
  | _, _, _ => (s, #[])

end State

namespace RunBlueprint

def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c with
  | .blueprintBuild => some s.blueprintBuild
  | .blueprintServe => some s.blueprintServe
  | .blueprintStop => some s.blueprintStop
  | .blueprintOpenBrowser => some s.blueprintOpenBrowser
  | .blueprintOpenWeb => some s.blueprintOpenWeb
  | .blueprintOpen => some s.blueprintOpen
  | .blueprintWorkQueue => some s.blueprintWorkQueue
  | .buildCancel => some s.buildCancel
  | _ => none

end RunBlueprint

end Ideil.UI
