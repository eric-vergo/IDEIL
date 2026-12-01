/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.TrustPrompt
import Ideil.UI.FileTree

/-!
# Blueprint: Extract from Code

The reducer side of the auto-blueprint (`Ideil.Project.AutoBlueprint`). **Blueprint: Extract from
Code** (`blueprintExtract`) asks the shell to read the declarations of the Lake project of the
folder from its build (`AppJob.autoBlueprint`). The answer (`AppMsg.autoBlueprintDone`) puts the
counts, or the reason that there are none, on the message line. The data stays in the auto-blueprint
cache for the generated site.

To read the declarations, IDEiL imports the modules of the project, which runs its code. Thus the
command is subject to workspace trust (`Effect.blueprint`):

* In a folder that is known to be restricted, the command sends nothing, opens the trust prompt and
  waits (`SiteState.extractAfterTrust`). **Trust** runs it (`State.trustGrantedMsg`).
* With no answer about the folder yet, the chokepoint of the shell decides, and answers with the
  refusal.
-/

namespace Ideil.UI

namespace State

/-- The first lines of the prompt a refused extraction opens. -/
def extractWhy : Array String :=
  #["Reading the project's declarations runs its code", "only once you trust the folder."]

/-- True if workspace trust refuses the extraction: the Lake project of the folder is known to be in
restricted mode (`allowed` over `AppJob.autoBlueprint`). -/
def extractRefused (s : State) : Bool :=
  match s.trust.lakeLevel? with
  | some t => s.trust.enabled && !allowed t (.io (.autoBlueprint s.tree.root))
  | none => false

/-- **Blueprint: Extract from Code** (see the module docstring). -/
def blueprintExtract (s : State) : State × Array Cmd :=
  if s.tree.root.toString.isEmpty then s.say "Blueprint: Extract from Code needs an open folder"
  else if s.extractRefused then
    let s := { s with site := { s.site with extractAfterTrust := true } }
    match s.openTrustPrompt? extractWhy with
    | some s => (s, #[])
    | none => s.say (Trust.refusal .blueprint)
  else
    (s.withMessage "Auto-blueprint: reading the project's declarations from its build…",
      #[.io (.autoBlueprint s.tree.root), .redraw])

/-- `AppMsg.autoBlueprintDone`: the message line tells what was read, or why nothing was read. -/
def autoBlueprintDoneMsg (s : State) (_root : System.FilePath) (_ok : Bool) (message : String) :
    State × Array Cmd :=
  (s.withMessage message, #[.redraw])

end State

namespace RunAutoBlueprint

/-- The auto-blueprint command, or `none` if the command is not of this family. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c with
  | .blueprintExtract => some s.blueprintExtract
  | _ => none

end RunAutoBlueprint

end Ideil.UI
