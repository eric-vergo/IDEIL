/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.TrustPrompt
import Ideil.UI.FileTree

/-!
# Blueprint: Create from Code

The reducer side of `Ideil.Project.Scaffold`. **Blueprint: Create from Code** (`blueprintScaffold`)
asks the shell to write a Verso blueprint for the Lake project of the folder. The blueprint goes
into a new folder next to its library, and comes from the site generated from its code
(`AppJob.scaffold`).

* The answer `AppMsg.scaffoldDone` puts what was written, or why nothing was written, on the message
  line. After a write, it opens `BlueprintMain.lean` of the new folder. The Blueprint commands act
  on the open folder (`State.bpRoot`), so the new blueprint is built and opened with the new folder
  open.
* When `blueprint/` exists, the shell writes nothing, and answers `AppMsg.scaffoldAsk` with the
  first free name. A dialog asks if it must create the blueprint there
  (`[Create in blueprint-2] [Cancel]`). Cancel is selected, as for each question that writes into
  the folder. IDEiL never replaces anything that exists.
* The command is subject to workspace trust (`Effect.blueprint`, as for the generated site that it
  reads). In a folder that is known to be restricted, it sends nothing and opens the trust prompt.
  Run it again after **Trust**.
-/

namespace Ideil.UI

namespace State

/-- The first lines of the prompt that a refused Create from Code opens. -/
def scaffoldWhy : Array String :=
  #["Creating a blueprint from the project's code", "only once you trust the folder."]

/-- True if workspace trust refuses Create from Code: the Lake project of the folder is known to be
in restricted mode (`allowed` over `AppJob.scaffold`). -/
def scaffoldRefused (s : State) : Bool :=
  match s.trust.lakeLevel? with
  | some t => s.trust.enabled && !allowed t (.io (.scaffold s.tree.root none))
  | none => false

/-- **Blueprint: Create from Code** (see the module docstring). -/
def blueprintScaffold (s : State) : State × Array Cmd :=
  if s.tree.root.toString.isEmpty then s.say "Blueprint: Create from Code needs an open folder"
  else if s.scaffoldRefused then
    match s.openTrustPrompt? scaffoldWhy with
    | some s => (s.withMessage "Trust the folder, then run Blueprint: Create from Code again", #[])
    | none => s.say (Trust.refusal .blueprint)
  else
    (s.withMessage "Creating a blueprint from the project's code…",
      #[.io (.scaffold s.tree.root none), .redraw])

/-- The question when the folder `dir` of the blueprint exists: create it in `free` instead
(`DialogAction.createBlueprint`), or cancel. Cancel is selected. The names come from IDEiL
(`Project.Scaffold.folderBase` and a number), not from the project. -/
def scaffoldAskDialog (root dir : System.FilePath) (free : String) : Dialog :=
  { title := "Blueprint: Create from Code",
    body := #[s!"{(dir.fileName.getD "blueprint")}/ already exists in this folder.",
      s!"Create the blueprint in {free}/ instead? Nothing that exists is changed."],
    buttons := #[(s!"Create in {free}", .createBlueprint root free), ("Cancel", .cancel)],
    sel := 1 }

/-- `AppMsg.scaffoldAsk`: asks before IDEiL creates the blueprint under another name
(`scaffoldAskDialog`). -/
def scaffoldAskMsg (s : State) (root dir : System.FilePath) (free : String) : State :=
  let d := scaffoldAskDialog root dir free
  (s.withMessage (d.body.getD 0 "")).openDialog d

/-- `AppMsg.scaffoldDone`: the message line tells what was written (and `BlueprintMain.lean` of the
new folder opens), or why nothing was written. -/
def scaffoldDoneMsg (s : State) (dir? : Option System.FilePath) (message : String) :
    State × Array Cmd :=
  match dir? with
  | some dir => (s.withMessage message, #[.openFile (dir / "BlueprintMain.lean"), .redraw])
  | none => (s.withMessage message, #[.redraw])

end State

namespace RunScaffold

/-- The Create from Code command, or `none` if the command is not of this family. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c with
  | .blueprintScaffold => some s.blueprintScaffold
  | _ => none

end RunScaffold

end Ideil.UI
