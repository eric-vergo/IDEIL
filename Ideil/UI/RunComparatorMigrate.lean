/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.TrustPrompt
import Ideil.UI.ImageSource

/-!
# Blueprint: Migrate Comparator Layout…

The blueprint generator refuses a project whose Comparator challenge is in the single-challenge
layout. That layout has `Comparator/Challenge.lean`, `Comparator/Solution.lean` and a
`comparator.json` at the root. `Ideil.UI.ComparatorText.legacyText` says so on the message line. The
own command of the fork, `vbp comparator-migrate`, moves the challenge into `Comparator/Main/`.
IDEiL runs it only on this command, and only after the user saw what it will change:

* **Blueprint: Migrate Comparator Layout…** (`blueprintMigrateComparator`) asks the shell for the
  dry run of the generator (`AppJob.comparatorMigrate root false`, which changes nothing).
* Its answer (`AppMsg.comparatorMigrated`) opens a dialog that lists the changes that the generator
  printed (`migrateDialog`). The dialog has `[Move Files] [Cancel]`, with **Cancel selected**, as
  for each question that writes into the folder. Enter or Esc changes nothing.
* **Move Files** asks for the migration itself (`DialogAction.migrateComparator`,
  `AppJob.comparatorMigrate root true`). Its answer puts the result on the message line.
* A project not in that layout, a missing generator and a failed run give the reason on the message
  line, and no dialog opens.
* The command is subject to workspace trust (`Effect.blueprint`). In a folder that is known to be
  restricted, it sends nothing and opens the trust prompt.

The lines of the generator are untrusted text (file names from the project). The dialog shows them
with control and invisible characters marked (`ImageSource.shown`), each cut to `migrateLineChars`
characters, and at most `migrateShownLines` lines.
-/

namespace Ideil.UI

namespace State

/-- The largest number of lines of the dry run of the generator that the dialog lists. -/
def migrateShownLines : Nat := 16

/-- The longest line of the dry run of the generator that the dialog shows, in characters. -/
def migrateLineChars : Nat := 100

/-- The first lines of the prompt that a refused migration opens. -/
def migrateWhy : Array String :=
  #["Moving the Comparator challenge into its folder", "only once you trust the folder."]

/-- True if workspace trust refuses the migration: the Lake project of the folder is known to be in
restricted mode (`allowed` over `AppJob.comparatorMigrate`). -/
def migrateRefused (s : State) : Bool :=
  match s.trust.lakeLevel? with
  | some t => s.trust.enabled && !allowed t (.io (.comparatorMigrate s.tree.root false))
  | none => false

/-- **Blueprint: Migrate Comparator Layout…** (see the module docstring). The dry run comes first.
-/
def blueprintMigrateComparator (s : State) : State × Array Cmd :=
  if s.tree.root.toString.isEmpty then
    s.say "Blueprint: Migrate Comparator Layout needs an open folder"
  else if s.migrateRefused then
    match s.openTrustPrompt? migrateWhy with
    | some s =>
      (s.withMessage "Trust the folder, then run Blueprint: Migrate Comparator Layout again", #[])
    | none => s.say (Trust.refusal .blueprint)
  else
    (s.withMessage "Asking the blueprint generator what the migration would change…",
      #[.io (.comparatorMigrate s.tree.root false), .redraw])

/-- The question after the dry run of the project at `root`, with the lines `lines` that the
generator printed. It shows the changes (at most `migrateShownLines`, each through
`ImageSource.shown`), then `[Move Files] [Cancel]` with Cancel selected. -/
def migrateDialog (root : System.FilePath) (lines : Array String) : Dialog :=
  let shownLines := (lines.extract 0 migrateShownLines).map
    fun l => ImageSource.shown l.trimAscii.toString migrateLineChars
  let more := if lines.size > migrateShownLines then
      #[s!"… and {lines.size - migrateShownLines} more lines"]
    else #[]
  { title := "Blueprint: Migrate Comparator Layout",
    body := #["The blueprint generator would make these changes in this project:", ""] ++
      shownLines ++ more ++
      #["", "Nothing is changed unless you choose Move Files."],
    buttons := #[("Move Files", .migrateComparator root), ("Cancel", .cancel)],
    sel := 1 }

/-- `AppMsg.comparatorMigrated`. After a dry run that succeeded, this opens the question
(`migrateDialog`). After the moves, it tells what occurred. Otherwise, it tells why nothing was
done. -/
def comparatorMigratedMsg (s : State) (root : System.FilePath) (apply ok : Bool)
    (lines : Array String) : State × Array Cmd :=
  let first := ImageSource.shown ((lines[0]?.getD "").trimAscii.toString) migrateLineChars
  let last := ImageSource.shown ((lines.back?.getD "").trimAscii.toString) migrateLineChars
  if !apply && ok && !lines.isEmpty then
    let s := s.withMessage "Blueprint: the migration's changes are listed; Cancel changes nothing"
    (s.openDialog (migrateDialog root lines), #[.redraw])
  else if !apply && ok then
    (s.withMessage "Blueprint: the generator listed no change to make", #[.redraw])
  else if apply && ok then
    (s.withMessage s!"Blueprint: the Comparator challenge was moved into Comparator/Main/: {last}",
      #[.redraw])
  else if apply then
    (s.withMessage s!"Blueprint: the Comparator migration failed: {last}", #[.redraw])
  else (s.withMessage (if first.startsWith "Blueprint:" || first.startsWith "Restricted mode" then
      first else s!"Blueprint: the Comparator migration's dry run failed: {first}"), #[.redraw])

end State

namespace RunComparatorMigrate

/-- The migration command, or `none` if the command is not of this family. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c with
  | .blueprintMigrateComparator => some s.blueprintMigrateComparator
  | _ => none

end RunComparatorMigrate

end Ideil.UI
