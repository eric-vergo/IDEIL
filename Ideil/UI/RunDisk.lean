import Ideil.UI.RunCore
import Ideil.UI.RunTree
import Ideil.UI.RunGit

/-!
# Files changed on disk (F, QA6-502)

An open tab never re-read its file, so an edit made outside IDEIL (another editor, `git
checkout`, the integrated terminal) was invisible, and the Comparator audit and the diff view
certified the stale text. The rule:

* when the window regains the focus, the active tab changes, on F5 / "Sidebar: Refresh", and
  before a diff or an audit (`Cmd.checkDisk`, run by the shell, which stats the files), plus
  every `pollMs` for the active tab;
* a text tab whose file's mtime differs from the one recorded at load / last save
  (`Document.mtime`, seconds and nanoseconds) is **reloaded** when unmodified (cursor and scroll
  kept where the new text allows, undo history dropped, the engine re-runs);
* a **modified** one gets the one-line notice `<name>: file changed on disk (Revert File to
  reload)` once per disk change; `File: Revert File` reloads it (dropping the changes).

`decide` and `reloadDoc` are pure; `App.checkDisk` does the stat / read.
-/

namespace Ideil.UI

open Ideil.Core

inductive DiskAction where
  | keep | reload | notice
deriving Repr, BEq, Inhabited

namespace RunDisk

/-- The active tab is re-checked at least this often (ms) while the app runs. -/
def pollMs : Nat := 2000

/-- What to do with tab `d` when its file's mtime is now `now` (`none`: no such file).
`force` (Revert File) reloads a modified tab too. -/
def decide (d : EditorDoc) (now : Option (Nat × Nat)) (force : Bool := false) : DiskAction :=
  if d.kind != .text || !d.doc.existed || d.doc.loadError.isSome then .keep else
  match now with
  | none => .keep
  | some t =>
    if force then .reload
    else if d.doc.mtime == some t then .keep
    else if d.doc.dirty then (if d.diskNoticed == some t then .keep else .notice)
    else .reload

def noticeText (d : EditorDoc) : String :=
  s!"{d.tabName}: file changed on disk (Revert File to reload)"

/-- Tab `d` with the text just read from disk (`doc`, `buf`): the cursor and the first shown
line stay where the new text allows; the undo history (of the old text) is dropped; git hunks
are asked again. -/
def reloadDoc (d : EditorDoc) (doc : Document) (buf : Buffer) : EditorDoc :=
  let b := buf.setCursor (buf.clamp d.buf.cur)
  { d with buf := b, doc := { doc with displayName := d.doc.displayName }, undo := {},
           anchor := none, scrollLine := min d.scrollLine (b.lineCount - min b.lineCount 1),
           savedLines := none, overwriteArmed := false, diskNoticed := none,
           editGen := d.editGen + 1, gitHunks := none, abbrev? := none }

/-- `Revert File`: the shell reloads the active tab (`force`). -/
def handle : Command → State → Option (State × Array Cmd)
  | .revertFile, s =>
    if s.cur.kind != .text || !s.doc.existed then some ({ s with message := "Revert File: this tab has no file on disk" }, #[])
    else some (s, #[.checkDisk false true])
  | _, _ => none

/-- Commands before which the open tabs are compared with the disk (`Command.run`). -/
def wantsCheck : Command → Bool
  | .refreshTree | .gitRefresh | .gitDiffHead | .compareWith | .comparatorAudit => true
  | _ => false

end RunDisk

end Ideil.UI
