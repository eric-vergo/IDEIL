/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Path pick kinds (Open Folder, Open File, a color theme to import or export)

What a path pick asks for, and what the native dialog answers. This module is on its own, below
`AppMsg` (which carries the answer), `State` (`AppJob.pickPath`) and `QuickPick` (the path prompt).
Thus all three can name it. The effects are in `Ideil/UI/RunWorkspace.lean`.
-/

namespace Ideil.UI

/-- `Open Folder…`, `Open File…`, or the file of an import or export of a VS Code color theme. -/
inductive PickKind
  /-- Open Folder…: a directory, which becomes the workspace. -/
  | folder
  /-- Open File…: one file, opened in a tab. -/
  | file
  /-- Import VS Code Color Theme…: a theme file, imported into the preview of the theme designer. -/
  | themeImport
  /-- Export Color Theme for VS Code…: the file to write. This always uses the path prompt, because
  there is no native save panel. -/
  | themeExport
deriving Repr, BEq, Inhabited

/-- The answer of a native dialog (`Platform.pickPath`). This is a path, or the user canceled, or
the shell has no dialog. The terminal and `IDEIL_GUI_NO_DIALOGS=1` have no dialog, and then IDEiL
uses the path prompt. -/
inductive PickResult
  /-- The user chose the path `p`. -/
  | picked (p : System.FilePath)
  /-- The user closed the dialog and chose nothing. -/
  | cancelled
  /-- The shell has no native dialog. The path prompt opens instead. -/
  | unsupported
deriving Repr, BEq, Inhabited

end Ideil.UI
