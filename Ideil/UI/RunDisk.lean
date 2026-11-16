/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunCore
import Ideil.UI.RunTree
import Ideil.UI.RunGit
import Ideil.UI.FileTree

/-!
# Files changed on disk, New File, Save As

An edit made outside IDEiL (another editor, `git checkout`, the integrated terminal) reaches the
open tabs, so the Comparator audit and the diff view never certify stale text. The rule:

* every `pollMs`, for every open tab, shown or not (a tab that is not shown must not keep a mark
  for text that is no longer the file's, and a terminal gets no focus events), and at once when
  the window regains the focus, the active tab changes, on F5 / "Sidebar: Refresh", and before a
  diff or an audit (`Cmd.checkDisk`, run by the shell, which stats the files);
* a text tab whose file's mtime differs from the one recorded at load / last save
  (`Document.mtime`, seconds and nanoseconds) is **reloaded** when unmodified (cursor and scroll
  kept where the new text allows, undo history dropped, the engine re-runs);
* a **modified** one gets the one-line notice `<name>: file changed on disk (Revert File to
  reload)` once per disk change; `File: Revert File` reloads it (dropping the changes);
* a tab whose file is **gone** (deleted, or moved away) keeps its text, which is now the only
  copy: the tab counts as modified, with the notice `<name>: file deleted on disk (Save writes it
  again)`, so nothing says of it that a saved version was checked.

A file is taken as changed by its modification time alone (seconds and nanoseconds): one
replaced by another file that carries the same time to the nanosecond is not noticed.

`decide` and `reloadDoc` are pure; `App.checkDisk` does the stat / read.

Also here: `File: New File` (an untitled tab) and the Save As prompt an untitled tab's Save opens.
-/

namespace Ideil.UI

open Ideil.Core

/-- What a disk check does with one tab. -/
inductive DiskAction where
  /-- Nothing: the file is unchanged, or the tab has none. -/
  | keep
  /-- Read the file again into the tab. -/
  | reload
  /-- Show the "file changed on disk" notice (the tab has unsaved changes). -/
  | notice
  /-- The file is gone: the tab keeps its text as unsaved changes and says so. -/
  | gone
deriving Repr, BEq, Inhabited

namespace RunDisk

/-- Every open tab is compared with the disk this often (ms) while the app runs (the default of
`Shell.diskPollMs`). -/
def pollMs : Nat := 2000

/-- What to do with tab `d` when its file's mtime is now `now` (`none`: no such file).
`force` (Revert File) reloads a modified tab too. A file that is gone is `gone` once, whether
the tab was modified or not. -/
def decide (d : EditorDoc) (now : Option (Nat × Nat)) (force : Bool := false) : DiskAction :=
  if d.kind != .text || !d.doc.existed || d.doc.loadError.isSome then .keep else
  match now with
  | none =>
    -- gone since it was loaded or saved (said once: the tab then records no file time)
    if d.doc.mtime.isNone then .keep else .gone
  | some t =>
    if force then .reload
    else if d.doc.mtime == some t then .keep
    else if d.doc.dirty then (if d.diskNoticed == some t then .keep else .notice)
    else .reload

/-- The status notice for a modified tab `d` whose file changed on disk. -/
def noticeText (d : EditorDoc) : String :=
  s!"{d.tabName}: file changed on disk (Revert File to reload)"

/-- The status notice for tab `d` whose file is gone. -/
def goneText (d : EditorDoc) : String :=
  s!"{d.tabName}: file deleted on disk (Save writes it again)"

/-- Tab `d` after its file went away: its text is the only copy, so it has unsaved changes
(until a save writes the file again), and no file time is recorded for it. -/
def goneDoc (d : EditorDoc) : EditorDoc :=
  { d with doc := { d.doc with dirty := true, mtime := none }, savedLines := none,
           diskNoticed := none, overwriteArmed := false }

/-- Tab `d` with the text just read from disk (`doc`, `buf`): the cursor and the first shown
line stay where the new text allows; the undo history (of the old text) is dropped; git hunks
are asked again. -/
def reloadDoc (d : EditorDoc) (doc : Document) (buf : Buffer) : EditorDoc :=
  let b := buf.setCursor (buf.clamp d.buf.cur)
  let t := d.withText b
  { t with doc := { doc with displayName := d.doc.displayName }, undo := {},
           anchor := none, scrollLine := min d.scrollLine (b.lineCount - min b.lineCount 1),
           scrollSub := if d.scrollLine + 1 < b.lineCount then d.scrollSub else 0,
           savedLines := none, overwriteArmed := false, diskNoticed := none,
           gitHunks := none, abbrev? := none, declFresh := none }

/-! ### File > New File -/

/-- `untitled-N.lean` with the smallest `N ≥ 1` no open tab uses. -/
def untitledName (s : State) : String := Id.run do
  let mut k := 1
  for _ in [0:s.allDocs.size + 1] do  -- both editor groups
    if s.allDocs.any (·.doc.path.toString == s!"untitled-{k}.lean") then k := k + 1 else break
  return s!"untitled-{k}.lean"

/-- A new empty tab, modified, in Lean mode; nothing is written until Save names it. -/
def newFile (s : State) : State × Array Cmd :=
  let name := untitledName s
  let d : EditorDoc := { doc := { path := name, dirty := true }, untitled := true }
  let s := s.openDoc d
  (s.withMessage s!"New file {name}: Save asks where to write it", #[.docSwitched])

/-- The Save As prompt's title for the untitled tab `name`. -/
def saveAsPrompt (name : String) : String :=
  s!"Save {name} as (a path; Enter saves, Esc cancels)"

/-- The path a Save As answer names: relative ones are under the workspace root (else the
directory IDEiL was started in); `.lean` is added when there is no extension. -/
def saveAsPath (s : State) (answer : String) : System.FilePath :=
  let a := answer.trimAscii.toString
  let a := if (a : System.FilePath).extension.isNone then a ++ ".lean" else a
  let p : System.FilePath := a
  if p.isAbsolute then p
  else if s.tree.root.toString.isEmpty then s.absPath p else s.tree.root / p

/-- Save of an untitled tab: ask for the path, then give the tab that path and save it (an
existing file is not overwritten). -/
def saveUntitled (s : State) : State × Array Cmd :=
  match s.pickAccepted? with
  | none =>
    ((s.openQuickPick (.input (saveAsPrompt s.cur.tabName) fun _ => some .save)).withInputRow
      "[Save]", #[])
  | some ans =>
    let s := { s with pickAccepted? := none }
    -- an empty answer cancels, and a pending close of the tab with it
    if ans.trimAscii.isEmpty then
      ({ s.clearCloseAfterSave with message := "Save cancelled: empty path" }, #[]) else
    let p := saveAsPath s ans
    if s.allDocs.any (fun d => s.absPath d.doc.path == p) then  -- in either editor group
      s.say s!"{p} is open in another tab"
    else
      let s := s.modifyDoc fun d =>
        { d with untitled := false,
                 doc :=
                   { d.doc with path := p, displayName := p.toString, existed := false,
                                mtime := none } }
      -- Save As picks the language of the new name
      let s := s.modifyDoc fun d => let d' := d.withLang;
        { d' with hl := d'.hl.reset d'.lang }
      (s, #[.save, .docSwitched])

/-- `Revert File`, `New File` and the Save of an untitled tab; `none` for the other commands (and
for the Save of a tab that has a file). -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c, s with
  | .newFile, s => some (newFile s)
  | .save, s => if s.cur.untitled then some (saveUntitled s) else none
  | .revertFile, s =>
    if s.cur.kind != .text || !s.doc.existed then
      some (s.say "Revert File: this tab has no file on disk")
    else some (s, #[.checkDisk false true])
  | _, _ => none

/-- Commands before which the open tabs are compared with the disk (`Command.run`). -/
def wantsCheck : Command → Bool
  | .refreshTree | .gitRefresh | .gitDiffHead | .compareWith | .comparatorAudit => true
  | _ => false

end RunDisk

end Ideil.UI
