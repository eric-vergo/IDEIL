/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunWebTab
import Ideil.UI.Panel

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

* `blueprintBuild` / `buildCancel`: here.
* `blueprintServe`, `blueprintStop`, `blueprintOpen`, `blueprintOpenWeb`, `blueprintOpenBrowser`:
  the in-process site server and the web tab, viewer or browser (`Ideil/UI/RunWebJump.lean`,
  whose handler comes first in `Command.handlers`). An open that finds no built site builds it
  first and opens it once the build finishes (`SiteState.pending?`, `RunWebJump.siteKick`).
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

/-- Start `vbp build` (the state says `building` at once; the mirror confirms). -/
def startBuild (s : State) : State × Array Cmd :=
  let s := showBuild s "Building the blueprint (lake exe vbp build)"
  ({ s with blueprint := { s.blueprint with building := true, lastExit? := none } },
    #[.blueprint .build])

/-- Blueprint: Build and Build: Cancel; `none` for the other commands. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c, s with
  | .blueprintBuild, s => some (startBuild s)
  | .buildCancel, s =>
    some (if s.build.data.running then
      (s.withMessage "Cancelling the build", #[.blueprint .cancelBuild])
    else s.say noBuildMsg)
  | _, _ => none

end RunBlueprint

end Ideil.UI
