import Ideil.UI.Commands

/-!
# Async shell answers

`AppMsg` is what the IO shell feeds back into the reducer as `Event.app` once an
asynchronous job (`Cmd.io`) or a platform request has an answer. It lives in its own
module, below both `Ideil.Term.Input` (which defines `Event`) and `Ideil.UI.State`
(which re-exports it), so `State` can import `Input` without a cycle
(docs/decisions/WP2-A-events.md).
-/

namespace Ideil.UI

inductive AppMsg where
  /-- A directory listing for the file tree: `(name, isDir)` entries. -/
  | dirLoaded (path : System.FilePath) (entries : Array (String × Bool))
  /-- Workspace scan for quick open: relative paths. -/
  | treeScanned (paths : Array String)
  /-- Platform clipboard contents (answer to `Cmd.requestPaste`). -/
  | clipboard (text : String)
  /-- The GUI font changed size; the grid is now `cols × rows`. -/
  | fontChanged (cols rows : Nat)
  /-- F1b: the crash-recovery copy of `path` (its disk bytes), `none` when there is none. -/
  | recoveryLoaded (path : System.FilePath) (text : Option String)
  /-- WP3-U3: a command from the macOS menu bar (`IdeilGui.Menu`); the reducer closes any open
  mode or overlay first, then runs it as a key would. -/
  | command (c : Command)
  /-- WP3-U10a: the theme file was written (`Cmd.io (.saveTheme spec)`). -/
  | themeSaved (ok : Bool)

deriving Repr, BEq, Inhabited

end Ideil.UI
