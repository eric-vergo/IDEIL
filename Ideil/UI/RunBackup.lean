/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Session
import Ideil.UI.BackupText
import Ideil.UI.FileTree

/-!
# Restoring unsaved buffers, and quitting without the save prompt

The reducer's side of hot exit, as VS Code's `files.hotExit` default (`onExit`) has it: the shell
keeps a recovery copy of every unsaved buffer (`Ideil.Project.Recovery`; files, File ▸ New File
tabs never saved, the scratchpad's input line), a quit keeps them instead of asking to save, and
the next start (or an Open Folder of that root) brings every one back.

* **Restore** (`State.applyBackups`): the copies of the workspace root, each with its file as it
  is on disk now (`RestoreItem`). A copy of a file whose tab is open (the session reopened it)
  becomes that tab's text; else a tab is opened at the copy's place (group, index): the file as it
  is on disk, or, when it is gone, an empty tab of that path; an untitled copy opens an untitled tab
  of its name. The text comes in as one undoable edit, so the tab is modified and Undo brings back
  the file's text. The tab's notice (`EditorDoc.restored`, `restoreNotice`) says when the copy was
  written and whether the file changed on disk since (the tab then keeps the copy's text and the
  modification time the copy was made against, so a save asks before overwriting the newer file,
  as VS Code reports the conflict on save) or is gone (a save writes it again). A tab that already
  shows the file or name with unsaved changes keeps them (it is this session's own buffer). The
  scratchpad's copy fills its input line when that is empty. The copies restored are handed to the
  shell (`restoredCopies`), which owns them from then on: a save, a revert, closing the tab or a
  quit that discards removes them.
* **Quit** (`State.quitAsks`, `State.quitCommand` in `Ideil/UI/RunCore.lean`): while copies can
  be written (`backupsOn`, which the shell keeps current) a quit asks only when the setting
  `askToSaveOnQuit` is on (or a command runs in the terminal); otherwise it quits keeping the
  copies (`quitKeeps`). The shell then writes every unsaved buffer's copy, waits for the writes and
  reads each back; a tab whose current text is in no such copy (the write failed, its name cannot
  name a copy, its text is too large, its file could not be read) stops the quit, and the quit
  dialog names those tabs (`State.uncopiedQuit`; the shell's `quitKeeping`). When copies cannot be
  written (no recovery folder, `IDEIL_RECOVERY=off`, a folder that cannot be written) the quit asks
  as before. So unsaved text is never lost without a word. The window's close button and a quit
  request from the system (`Event.closeRequest`, which the system also sends at log-out and
  restart) quit the same way, without the setting's question (`closeRequestQuit`). Closing one
  tab with unsaved changes still asks.
-/

namespace Ideil.UI

open Ideil.Core

namespace State

/-- The restored tab's notice: when its copy was written, and what happened to the file since. -/
def restoreNotice (it : RestoreItem) : String :=
  let b := it.backup
  let base := match b.kind with
    | .file => s!"Restored unsaved changes from {it.stamp}"
    | _ => s!"Restored unsaved text from {it.stamp}"
  let disk := if b.kind != .file then "" else
    match it.disk, it.diskMtime with
    | none, none => "; the file is no longer on disk (a save writes it again)"
    | none, some _ =>
      "; the file on disk can no longer be read as text (a save asks before overwriting it)"
    | _, m =>
      if m != b.mtime then "; the file changed on disk since (a save asks before overwriting it)"
      else ""
  let temp := if it.temp then " (the copy was in the temporary folder)" else ""
  base ++ disk ++ temp

/-- The tabs a copy restores into: a file's tab of its path, an untitled tab of its name. -/
def restoreTarget (s : State) (b : Backup) (d : EditorDoc) : Bool :=
  match b.kind with
  | .file => d.kind == .text && !d.untitled && (s.absPath d.doc.path).toString == b.path
  | .untitled => d.untitled && d.doc.path.toString == b.path
  | .scratch => false

/-- The tab a copy opens when no tab shows it: the file as it is on disk now (empty, with that
path, when it is gone), or an untitled tab of the copy's name. A file that is on disk but no
longer reads as text (`disk` none, `diskMtime` some) gives an empty tab that knows the file exists
and has no modification time of it, so a save always asks before overwriting it
(`Document.save` reports it changed on disk: Overwrite / Revert / Cancel). -/
def restoreFresh (s : State) (it : RestoreItem) : EditorDoc :=
  let b := it.backup
  match b.kind with
  | .file =>
    let displayName := Document.relativeName s.tree.cwd b.path
    match it.disk with
    | some t =>
      let crlf := Document.detectCrlf t
      let (buf, nl) := Document.parse (Document.toLf crlf t)
      ({ buf, doc := { path := b.path, displayName, finalNewline := nl, existed := true, crlf,
                       mtime := it.diskMtime } } : EditorDoc).withLang
    | none =>
      ({ doc := { path := b.path, displayName, existed := it.diskMtime.isSome } } :
        EditorDoc).withLang
  | _ => ({ doc := { path := b.path }, untitled := true } : EditorDoc).withLang

/-- `d` in the focused group at index `i` (at most its size); it becomes the active tab. A lone
Welcome tab, or a lone blank untitled placeholder, gives its place. -/
def insertTabAt (s : State) (i : Nat) (d : EditorDoc) : State :=
  if s.docs.size == 1 && (s.cur.kind == .welcome || (s.cur.isBlank && !s.cur.doc.dirty)) then
    { s with docs := #[d], active := 0 }
  else
    let i := min i s.docs.size
    { s with docs := s.docs.insertIdxIfInBounds i d, active := i }

/-- Whether a tab that shows the copy's file failed to load it (a start argument that is no
longer text): the copy is not applied to it, since that tab can never be saved. -/
def restoreBlocked (s : State) (b : Backup) : Bool :=
  s.allDocs.any fun d => s.restoreTarget b d && d.doc.loadError.isSome

/-- Restore one copy of a tab (module doc); `true` when the tab now holds the copy's text. Never
into a tab that failed to load its file (`restoreBlocked`). -/
def restoreTab (s : State) (it : RestoreItem) : State × Bool :=
  let b := it.backup
  let p := s.restoreTarget b
  if s.restoreBlocked b || s.allDocs.any fun d => p d && d.doc.dirty then (s, false) else
  let s := (s.toGroupWith p).1
  let s := match s.docs.findIdx? p with
    | some i => { s with active := i }
    | none =>
      let s := if s.isSplit && b.group != s.activeGroup then (s.focusGroup b.group).1 else s
      s.insertTabAt b.index (s.restoreFresh it)
  let (nb, nl) := Document.parse (Document.toLf s.doc.crlf b.text)
  let (s, _) := s.edit (fun _ => nb.setCursor (nb.clamp ⟨b.line, b.col⟩)) .other
  if !s.doc.dirty then (s, false) else
  -- a file changed on disk since: the notice says so already, the disk check need not again
  let noticed := if b.kind == .file && it.diskMtime != b.mtime then it.diskMtime else none
  let s := s.modifyDoc fun d =>
    { d with restored := some (restoreNotice it), undo := d.undo.breakGroup,
             diskNoticed := noticed.orElse fun _ => d.diskNoticed,
             doc := { d.doc with finalNewline := nl,
                                 mtime := if b.kind == .file && it.disk.isSome then b.mtime
                                   else d.doc.mtime } }
  (s, true)

/-- The message of a start that restored `n` buffers, refused `bad` copies (`name: reason`), kept
the copies of the files `kept` without restoring them (their tabs could not load the file), and
the active tab's notice `act`. -/
def restoredMessage (n : Nat) (bad : Array String) (act : Option String)
    (kept : Array String := #[]) : String :=
  let parts := (if n == 0 then #[] else
      #[s!"Restored {n} unsaved buffer{if n == 1 then "" else "s"} from recovery copies"]) ++
    (act.map fun a => #[a]).getD #[] ++
    (if kept.isEmpty then #[] else
      #[s!"the recovery cop{if kept.size == 1 then "y" else "ies"} of \
        {", ".intercalate kept.toList} {if kept.size == 1 then "is" else "are"} kept, not \
        restored: the file cannot be read as text now (it comes back when the file reads again \
        or is gone)"]) ++
    (if bad.isEmpty then #[] else
      #[s!"{bad.size} recovery cop{if bad.size == 1 then "y" else "ies"} could not be read \
        and {if bad.size == 1 then "was" else "were"} set aside as .bad ({bad[0]!}" ++
        (if bad.size > 1 then ", …)" else ")")])
  "; ".intercalate parts.toList

/-- Restore the copies `items` and report the refused ones `bad` (module doc). The active tab stays
active when it is still open; the copies of the scratchpad come last. -/
def applyBackups (s : State) (items : Array RestoreItem) (bad : Array String) : State :=
  let actPath := s.cur.doc.path
  let actKind := s.cur.kind
  let tabs := (items.filter (·.backup.kind != .scratch)).qsort fun a b =>
    a.backup.group < b.backup.group ||
      (a.backup.group == b.backup.group && a.backup.index < b.backup.index)
  -- a copy whose file's tab failed to load is kept and named, never applied (`restoreBlocked`)
  let kept := (tabs.filter fun it => s.restoreBlocked it.backup).map fun it =>
    (System.FilePath.mk it.backup.path).fileName.getD it.backup.path
  let (s, n, copies, first?) := tabs.foldl (init := (s, 0, #[], none))
    fun (s, n, copies, first?) it =>
      let (s', ok) := s.restoreTab it
      if ok then (s', n + 1, copies.push it.copy, first?.orElse fun _ => some s'.cur.doc.path)
      else (s', n, copies, first?)
  -- the scratchpad's unsent input
  let (s, n, copies) := match items.find? (·.backup.kind == .scratch) with
    | some it =>
      if !s.scratch.input.isEmpty || it.backup.text.isEmpty then (s, n, copies) else
      let row : ScratchRow :=
        { text := s!"Restored the unsent input from {it.stamp}", kind := .info }
      ({ s with scratch := { (s.scratch.setInput it.backup.text) with
                             rows := s.scratch.rows.push row } }, n + 1, copies.push it.copy)
    | none => (s, n, copies)
  -- the tab that was active, else the first one restored
  let back (q : System.FilePath) (k : DocKind) : State :=
    let same (d : EditorDoc) := d.doc.path == q && d.kind == k
    let s := (s.toGroupWith same).1
    match s.docs.findIdx? same with
    | some i => { s with active := i }
    | none => s
  let s := if s.allDocs.any fun d => d.doc.path == actPath && d.kind == actKind then
      back actPath actKind
    else match first? with
      | some q => back q .text
      | none => s
  let s := { s with restoredCopies := s.restoredCopies ++ copies }
  let msg := restoredMessage n bad (s.cur.restored.filter fun _ => s.cur.doc.dirty) kept
  if msg.isEmpty then s else s.addMessage msg

/-- `AppMsg.backupsLoaded`: the copies of the current root are restored (`applyBackups`); an
answer for another root is dropped. -/
def backupsLoadedMsg (s : State) (root : System.FilePath) (items : Array RestoreItem)
    (bad : Array String) : State × Array Cmd :=
  if Path.normPath root != Path.normPath s.tree.root then (s, #[]) else
  if items.isEmpty && bad.isEmpty then (s, #[]) else
  (s.applyBackups items bad, #[.docSwitched, .docChanged, .redraw])

/-! ## Quitting -/

/-- `Event.closeRequest` (the window's close button; a quit request from the system, at log-out or
restart too): while copies can be written it quits keeping them, without the setting's question
(the shell still asks about tabs that got no copy: `uncopiedQuit`); otherwise it is the quit key
(`Ctrl-Q`: asks when there are unsaved buffers). `none`: the latter. -/
def closeRequestQuit (s : State) : Option (State × Array Cmd) :=
  if s.backupsOn then
    some ({ s with quitKeeps := true, quitUncopiedAsked := false, mode := .normal,
                   overlay := none }, #[.quit])
  else none

/-- What a close request does to an open dialog before the quit key runs: the quit question keeps
its own `Ctrl-Q` (it then quits without saving); any other dialog (the trust prompt, a delete or
tab-close question) closes without an answer, as a menu command closes it, so the request is never
swallowed by a dialog that has no answer for `Ctrl-Q`. -/
def closeRequestDialog (s : State) : State :=
  match s.dialog? with
  | some d =>
    if (d.keyButton? (.ctrl 'q')).isSome then s
    else { s with overlay := none, mode := .normal, message := "" }
  | none => s

end State

end Ideil.UI
