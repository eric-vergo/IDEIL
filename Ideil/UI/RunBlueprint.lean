/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunWebTab
import Ideil.UI.Panel

/-!
# Blueprint build, serve and cancel

The Verso blueprint of a workspace (`BlueprintMain.lean`, `VbpMain.lean` or `blueprint/`, or
`VersoBlueprint` in the manifest, see `Ideil.Project.Workspace.blueprint?`). IDEiL builds it with
`lake exe vbp build --verbose`, and serves it with `--serve`. The serve option starts an embedded
preview server, which prints `Preview URL: http://127.0.0.1:<port>/`.

The reducer only asks (`Cmd.blueprint op`, which `EngineBridge.onBlueprint` runs). It gets the
answers through these routes:

* `EngineUpdate.blueprint` (`BlueprintUpdate` → `State.blueprint`, applied in `applyEngineUpdate`);
* the Build panel (`BuildData.kind`, with the summary `vbp build: …` or `vbp serve: …`).

The commands come from the palette, the macOS `Blueprint` menu, the clickable status item
(`▤ blueprint [:port]` or `| blueprint`) and the `[Cancel]` button of the Build tab:

* `blueprintBuild` and `buildCancel` are in this module.
* `blueprintServe`, `blueprintStop`, `blueprintOpen`, `blueprintOpenWeb` and `blueprintOpenBrowser`
  use the in-process site server and the web tab, viewer or browser (`Ideil/UI/RunWebJump.lean`,
  whose handler comes first in `Command.handlers`). An open that finds no built site first builds
  it, and opens it when the build is complete (`SiteState.pending?`, `RunWebJump.siteKick`).
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace RunBlueprint

/-- The status message of Blueprint: Stop when no server runs. -/
def noServerMsg : String := "No blueprint server is running (Blueprint: Build and Serve starts one)"
/-- The status message of Build: Cancel when no build runs. -/
def noBuildMsg : String := "No build running"

/-- `s` with the panel open on the Build tab and `msg` in the status line. -/
def showBuild (s : State) (msg : String) : State :=
  { s with panel := { s.panel with tab := .build }, build := { s.build with visible := true },
           message := msg }

/-- Starts `vbp build`. The state says `building` at once, and the mirror confirms it. -/
def startBuild (s : State) : State × Array Cmd :=
  let s := showBuild s "Building the blueprint (lake exe vbp build)"
  ({ s with blueprint := { s.blueprint with building := true, lastExit? := none } },
    #[.blueprint .build])

/-- Blueprint: Build and Build: Cancel, or `none` for the other commands. -/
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
