/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Path pick kinds (Open Folder, Open File, a colour theme to import or export)

What a path pick asks for and what the native dialog answers. On its own, below `AppMsg` (which
carries the answer), `State` (`AppJob.pickPath`) and `QuickPick` (the path prompt), so all three
can name it. The effects are in `Ideil/UI/RunWorkspace.lean`.
-/

namespace Ideil.UI

/-- `Open Folder…`, `Open File…`, or the file of a VS Code colour theme import or export. -/
inductive PickKind
  /-- Open Folder…: a directory, which becomes the workspace. -/
  | folder
  /-- Open File…: one file, opened in a tab. -/
  | file
  /-- Import VS Code Color Theme…: a theme file, imported into the theme designer's preview. -/
  | themeImport
  /-- Export Color Theme for VS Code…: the file to write (always the path prompt: there is no
  native save panel). -/
  | themeExport
deriving Repr, BEq, Inhabited

/-- The answer of a native dialog (`Platform.pickPath`): a path, the user cancelled, or the
shell has no dialog (the terminal, `IDEIL_GUI_NO_DIALOGS=1`): the path prompt is used instead. -/
inductive PickResult
  /-- The user chose the path `p`. -/
  | picked (p : System.FilePath)
  /-- The user closed the dialog without choosing. -/
  | cancelled
  /-- The shell has no native dialog; the path prompt opens instead. -/
  | unsupported
deriving Repr, BEq, Inhabited

end Ideil.UI
