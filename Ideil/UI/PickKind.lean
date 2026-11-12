/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Open Folder / Open File (WP4-W1)

What a path pick asks for, below `AppMsg` (its answer), `State` (`AppJob.pickPath`) and
`QuickPick` (the path prompt). See `Ideil/UI/RunWorkspace.lean`.
-/

namespace Ideil.UI

/-- `Open Folder…` or `Open File…`. -/
inductive PickKind | folder | file
deriving Repr, BEq, Inhabited

/-- The answer of a native dialog (`Platform.pickPath`): a path, the user cancelled, or the
shell has no dialog (the terminal, `IDEIL_GUI_NO_DIALOGS=1`): the path prompt is used instead. -/
inductive PickResult | picked (p : System.FilePath) | cancelled | unsupported
deriving Repr, BEq, Inhabited

end Ideil.UI
