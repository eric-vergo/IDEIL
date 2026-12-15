/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import Ideil.Project.Recovery
import LeanTests.Support.TempDir
import LeanTests.Support.Check
import LeanTests.Support.Events
import Ideil.UI.Panel

/-!
# Unsaved work is never lost without a word

Run from `LeanTests/Gui.lean`'s `main` (alone: `IDEIL_UNSAVED_ONLY=1`):

1. **Quit** (pure): the dialog for unsaved tabs that got no recovery copy (`State.uncopiedQuit`):
   it names those tabs, keeps the other copies, and a quit from it goes on; a new quit command
   or the close button checks again. While copies are on but cannot be written, the quit also
   names the Scratchpad's unrun input (`State.scratchUnkept`), alone when no tab is unsaved (with
   Quit and Cancel: it cannot be saved to a file), and with copies off too; not a page's code.
2. **Restore of a file that no longer reads as text** (`State.applyBackups`): a fresh tab knows
   the file exists and has no modification time of it, so a save asks Overwrite / Revert / Cancel
   (`Document.save` on a real file gives `changedOnDisk`); a tab that failed to load its file is
   never given the copy's text, and the copy is kept; File ▸ Restore from Recovery Copy refuses
   such a tab.
3. **Delete in the Explorer** (`State.treeDeleteDialog`): a file or folder with unsaved tabs under
   it gets VS Code's question, with Cancel selected; a clean one the usual question.
4. **The shell** (the GUI loop on the stub backend): a copy write that fails (the stand-in
   `TestHooks.durableStandIn`) is said once, `backupsOn` goes off and the quit key asks; a write
   that succeeds again brings the quit without a prompt back; a file whose name cannot name a
   copy is named once and the quit asks about it alone, its neighbour's copy kept; a start on a
   file that no longer reads as text keeps that file's copy; the Scratchpad's input without a
   current copy is among the uncopied (`uncopied`), after the tabs. Each quit route removes
   only the copies of what it saved or a quit dialog named (`quitChecked`): the Scratchpad's
   input survives the dialog's Discard and Save All; a full disk or a read-only folder while the
   dialog is open makes Discard name the input first; a copy that cannot be removed is told about
   and not restored (`Recovery.markDiscarded`); with copies off the input is named first, then the
   tab, and alone after Save All.
5. **A start** (`Recovery.loadFor`) reads a copy of another workspace no further than its header.
6. **The marker** of discarded copies drops a line with an empty name, is never made larger than
   its cap (a copy past it is not recorded; older lines are never dropped), and a marked leftover's
   open message says a quit discarded it.

The terminal UI's runs (a recovery folder that cannot be written, a file in its place, a name with
a trailing blank, a text over the copy limit, the restore cases, the Explorer delete) are
`tests/pty/test_unsaved_work.py`; the GUI's quit is `tests/gui/app-flows.sh hotexit-quit`.
-/

namespace LeanTests.UnsavedWork

open Ideil.UI Ideil.Core Ideil.Term LeanTests.Support IdeilGui

/-- A state with the text tabs `docs` (the first active) under the root `/p`, copies writable. -/
def stateWith (docs : Array EditorDoc) : State :=
  { docs, active := 0, tree := { root := "/p", cwd := "/p" }, backupsOn := true,
    recoveryOn := true }

/-- A tab of the file `path` holding `text` as loaded from disk at `mtime`, `dirty` or not. -/
def diskTab (path text : String) (dirty : Bool := false) : EditorDoc :=
  let (buf, nl) := Document.parse text
  ({ buf, doc := { path, finalNewline := nl, savedFinalNewline := nl, existed := true,
                    mtime := some (1, 0), dirty } } :
    EditorDoc).withLang

/-! ## 1. Quit -/

/-- The dialog for tabs without a copy, and how a quit goes on from it. -/
def quitChecks (check : Check) : IO Unit := do
  let s := stateWith #[diskTab "/p/A.lean" "a\n" true, diskTab "/p/B.lean " "b\n" true]
  let q := s.uncopiedQuit #[{ item := .tab "/p/B.lean ", name := "B.lean ", copy := .none,
                              why := "its path begins or ends with a blank" }]
  let d := q.dialog?.getD default
  check "quit: the dialog names only the tab without a copy, and why"
    (d.title == "Quit" && d.body == #["No recovery copy could be written for B.lean .",
      "B.lean : its path begins or ends with a blank.",
      "Your changes will be lost if you don't save them."]) s!"{d.body}"
  check "quit: Save All, Discard, Cancel; Ctrl-S saves all and quits; no quit key"
    (d.buttons.map (·.1) == #["Save All", "Discard", "Cancel"] &&
      d.keys == #[(.ctrl 's', 0)]) ""
  let (qa, ca) := update q (.key (.ctrl 's') {})
  check "quit: Save All in it saves, then quits when each save succeeded"
    (ca == #[.saveAll, .quitIfSaved] && qa.dialog?.isNone) s!"{repr ca}"
  check "quit: the message line says it too"
    (q.message.startsWith "No recovery copy of B.lean . Ctrl-S saves all, Tab and Enter \
      discard") q.message
  check "quit: the record names that tab alone, so the other copies are kept"
    (q.mode == .confirmQuit && q.quitUncopiedAsked &&
      q.quitNamed == { tabs := #["/p/B.lean "] }) s!"{repr q.quitNamed}"
  let (qq, cq) := update q (.key (.ctrl 'q') {})
  check "quit: Ctrl-Q in it is ignored (the dialog stays)"
    (!cq.contains .quit && qq.dialog?.isSome && qq.mode == .confirmQuit) ""
  let (q2, c2) := update (update q (.key .tab {})).1 (.key .enter {})
  check "quit: its Discard (Tab, Enter) quits on that record"
    (c2.contains .quit && q2.quitNamed == { tabs := #["/p/B.lean "] }) ""
  let (q3, c3) := update q (.key .esc {})
  check "unsaved work: Esc at the quit dialog stays in the editor"
      (!c3.contains .quit && q3.dialog?.isNone) ""
  let (q4, c4) := Command.quit.run q3
  check "quit: a new quit command checks the copies again, naming nothing"
    (c4.contains .quit && !q4.quitUncopiedAsked && q4.quitNamed.isEmpty) ""
  let (q5, c5) := update q .closeRequest
  check "quit: the close button while the dialog is open does nothing (the dialog stays)"
    (!c5.contains .quit && q5.dialog?.isSome && q5.quitUncopiedAsked) ""
  let (q5b, c5b) := update q3 .closeRequest
  check "quit: the close button checks the copies again, naming nothing"
    (c5b.contains .quit && !q5b.quitUncopiedAsked && q5b.quitKeeps && q5b.quitNamed.isEmpty) ""
  let (q6, c6) := Command.quit.run { s with backupsOn := false }
  check "quit: when copies cannot be written now, the quit asks about every unsaved tab"
    (!c6.contains .quit && q6.message.startsWith "Unsaved changes in A.lean, B.lean⟨U+0020⟩")
    q6.message
  -- the Scratchpad's unrun input: named when copies are on but cannot be written now
  let typed := { s.scratch with input := "#eval 6 * 7" }
  let (q7, c7) := Command.quit.run
    { stateWith #[diskTab "/p/A.lean" "a\n" true] with backupsOn := false, scratch := typed }
  check "quit: copies cannot be written: the Scratchpad's input is named first, then the tabs"
    (!c7.contains .quit &&
      q7.message.startsWith "Unsaved changes in the Scratchpad's input, A.lean." &&
      (q7.dialog?.map (·.body)) == some #["Unsaved changes in these 2 items:",
        "  the Scratchpad's input", "  A.lean"])
    q7.message
  let (q8, c8) := Command.quit.run
    { stateWith #[diskTab "/p/A.lean" "a\n"] with backupsOn := false, scratch := typed }
  check "quit: … and asked about alone when no tab is unsaved, with Quit and Cancel"
    (!c8.contains .quit && q8.mode == .confirmQuit &&
      (q8.dialog?.map (·.buttons.map (·.1))) == some #["Quit", "Cancel"] &&
      (q8.dialog?.map (·.body)) == some #[
        "The Scratchpad's input has no recovery copy (recovery copies cannot be written now).",
        "It cannot be saved to a file. Quitting loses it."] &&
      q8.message.startsWith "The Scratchpad's input has no recovery copy and cannot be saved.")
    q8.message
  let (_, c9) := update q8 (.key (.ctrl 'q') {})
  let (_, c9b) := update (update q8 (.key .tab {})).1 (.key .enter {})
  check "quit: … whose Quit (Tab, Enter) quits; the quit key does not"
    (!c9.contains .quit && c9b.contains .quit) ""
  let (_, c10) := Command.quit.run
    { stateWith #[diskTab "/p/A.lean" "a\n"] with scratch := typed }
  check "quit: copies writable: no question for the Scratchpad (its copy is written)"
    (c10.contains .quit) ""
  let (_, c11) := Command.quit.run { stateWith #[diskTab "/p/A.lean" "a\n"] with
    backupsOn := false, scratch := { typed with fromPage := true } }
  check "quit: a page's code in the Scratchpad is not asked about (no copy keeps it)"
    (c11.contains .quit) ""
  let (q12, c12) := Command.quit.run { stateWith #[diskTab "/p/A.lean" "a\n"] with
    backupsOn := false, recoveryOn := false, scratch := typed }
  check "quit: copies off by choice: the Scratchpad's input is asked about (no copy keeps it)"
    (!c12.contains .quit && q12.quitNamed == { input := true } &&
      (q12.dialog?.map (·.body[0]!)) ==
        some "The Scratchpad's input has no recovery copy (recovery copies are off).") ""
  let (_, c13) := Command.quit.run
    { stateWith #[diskTab "/p/A.lean" "a\n"] with backupsOn := false }
  check "quit: an empty Scratchpad is not asked about" (c13.contains .quit) ""

/-! ## 2. Restore of a file that no longer reads as text -/

/-- A file copy of `/p/A.lean` made against the modification time `(1, 0)`. -/
def copyA : Backup :=
  { kind := .file, path := "/p/A.lean", root := "/p", mtime := some (1, 0), text := "mine\n" }

/-- The restore cases, pure and against a real file. -/
def restoreChecks (check : Check) : IO Unit := withTempDir fun tmp => do
  let it : RestoreItem := { backup := copyA, copy := "/r/a", disk := none,
                            diskMtime := some (9, 0), stamp := "14:32" }
  let r := (stateWith #[diskTab "/p/B.lean" "b\n"]).applyBackups #[it] #[]
  let tab := (r.docs.find? (·.doc.path.toString == "/p/A.lean")).getD default
  check "restore: an unreadable file's copy opens a tab that knows the file exists"
    (tab.buf.lines == #["mine"] && tab.doc.dirty && tab.doc.existed && tab.doc.mtime.isNone &&
      tab.doc.loadError.isNone) s!"{tab.doc.existed} {tab.doc.mtime}"
  check "restore: its notice says the file no longer reads as text"
    ((tab.restored.getD "").endsWith
      "the file on disk can no longer be read as text (a save asks before overwriting it)")
    s!"{tab.restored}"
  -- a save of that tab over a real file that is not UTF-8 asks first
  let f := tmp / "a.lean"
  IO.FS.writeBinFile f (ByteArray.mk #[0x63, 0x61, 0x66, 0xe9, 0x0a])
  let res ← Document.save { tab.doc with path := f } tab.buf
  check "restore: a save asks before overwriting the file (changed on disk)"
    (match res with | .changedOnDisk _ => true | _ => false) ""
  check "restore: the file on disk is untouched"
    ((← IO.FS.readBinFile f) == ByteArray.mk #[0x63, 0x61, 0x66, 0xe9, 0x0a]) ""
  -- a tab that failed to load its file is never given the copy's text
  let bad : EditorDoc := { (diskTab "/p/A.lean" "") with
    doc := { path := "/p/A.lean", existed := true, loadError := some "not valid UTF-8 text" } }
  let r2 := (stateWith #[bad]).applyBackups #[{ it with diskMtime := some (9, 0) }] #[]
  check "restore: a tab that failed to load keeps its empty, unmodified buffer"
    (r2.cur.buf.lines == #[""] && !r2.cur.doc.dirty && r2.cur.restored.isNone) ""
  check "restore: the copy is not handed to the shell (so it is never removed)"
    r2.restoredCopies.isEmpty s!"{r2.restoredCopies}"
  check "restore: the message says the copy is kept"
    ((r2.message.splitOn "the recovery copy of A.lean is kept, not restored").length > 1)
    r2.message
  let (r3, _) := (stateWith #[bad]).restoreRecovery "/p/A.lean" (some "mine\n")
  check "restore: File > Restore from Recovery Copy refuses a tab that failed to load"
    (r3.cur.buf.lines == #[""] && !r3.cur.doc.dirty &&
      (r3.message.splitOn "its recovery copy is kept").length > 1) r3.message

/-! ## 3. Delete in the Explorer -/

/-- The delete dialogs with and without unsaved tabs under the path. -/
def deleteChecks (check : Check) : IO Unit := do
  let s : State := { stateWith #[diskTab "/p/d/a.lean" "a\n" true, diskTab "/p/d/b.lean" "b\n" true,
                       diskTab "/p/c.lean" "c\n"] with trashOn := true }
  let body (st : State) : Array String := (st.dialog?.map (·.body)).getD #[]
  let file := s.treeDeleteDialog "/p/d/a.lean" false
  check "delete: a file with unsaved changes gets VS Code's question"
    (body file == #["You are deleting a.lean with unsaved changes. Do you want to continue?",
      "Your changes will be lost if you don't save them."]) s!"{body file}"
  let d := file.dialog?.getD default
  check "delete: Move to Trash or Cancel, Cancel selected"
    (d.buttons == #[("Move to Trash", .deletePath "/p/d/a.lean" true), ("Cancel", .cancel)] &&
      d.sel == 1) ""
  let folder := s.treeDeleteDialog "/p/d" true
  check "delete: a folder counts its unsaved files"
    ((body folder)[0]! ==
      "You are deleting a folder d with unsaved changes in 2 files. Do you want to continue?")
    s!"{body folder}"
  let one := { s with docs := #[diskTab "/p/d/a.lean" "a\n" true] }.treeDeleteDialog "/p/d" true
  check "delete: … one file"
    ((body one)[0]! ==
      "You are deleting a folder d with unsaved changes in 1 file. Do you want to continue?")
    s!"{body one}"
  let perm := { s with trashOn := false }.treeDeleteDialog "/p/d/a.lean" false
  check "delete: without a Trash the button is Delete"
    ((perm.dialog?.map (·.buttons)) ==
      some #[("Delete", .deletePath "/p/d/a.lean" false), ("Cancel", .cancel)]) ""
  let clean := s.treeDeleteDialog "/p/c.lean" false
  check "delete: a clean file gets the usual question"
    (body clean == #["Are you sure you want to delete 'c.lean'?",
      "You can restore this file from the Trash."]) s!"{body clean}"
  let (cancelled, cmds) := update file (.key .esc {})
  check "delete: Cancel keeps the tab and its changes"
    (cmds.isEmpty && cancelled.dialog?.isNone && cancelled.docs.size == 3 &&
      cancelled.docs.all (fun d => d.doc.path.toString != "/p/d/a.lean" || d.doc.dirty)) ""

/-! ## 4. The shell -/

/-- Run one step of the stub GUI loop with the keys `ks` pressed; `none` when it quit. -/
def stepKeys (tr : Stub.Rec) (sh : Shell) (ks : Array Key := #[]) : IO (Option Shell) := do
  tr.keys.set ks
  step (Stub.backend tr) {} sh

/-- A step that makes the copies due, then waits for their writes and notes the results. -/
def stepCopies (tr : Stub.Rec) (sh : Shell) : IO (Option Shell) := do
  let some sh ← stepKeys tr { sh with recoverDue := some 0 } | return none
  waitRecoveryWrites
  stepKeys tr sh

/-- Failed writes, a name that cannot name a copy, a start on a file that is not text. -/
def shellChecks (check : Check) : IO Unit := withTempDir fun tmp => do
  let saved ← Ideil.Project.Recovery.dirOverride.get
  let rdir := tmp / "recover"
  Ideil.Project.Recovery.dirOverride.set (some rdir)
  copyReports.set #[]
  copyOutcomes.set {}
  try
    let proj := tmp / "proj"
    IO.FS.createDirAll proj
    let a := proj / "a.lean"
    IO.FS.writeFile a "def a := 1\n"
    -- the copy write fails (a stand-in for a full disk at the flush)
    Ideil.Rt.TestHooks.durableStandIn.set (some fun s =>
      if s == "data" then throw (IO.userError "stand-in: no space left on device") else pure ())
    let st0 ← initialState #[a] "" 60 12
    check "shell: copies can be written at the start" (st0.backupsOn && st0.recoveryOn) ""
    let tr ← Stub.new 60 12
    let some sh ← stepKeys tr { st := st0 } | check "shell: first step" false ""; return
    let some sh ← stepKeys tr sh #[.char 'x'] | check "shell: edit" false ""; return
    let some sh ← stepCopies tr sh | check "shell: copies due" false ""; return
    check "shell: a failed write is said on the message line"
      (sh.st.message.startsWith "Recovery copies cannot be written (stand-in: no space left")
      sh.st.message
    check "shell: … and copies cannot be written now" (!sh.st.backupsOn) ""
    let some sh ← stepKeys tr { sh with st := sh.st.clearMessage } #[.char 'y']
      | check "shell: edit 2" false ""; return
    let some sh ← stepCopies tr sh | check "shell: copies due 2" false ""; return
    check "shell: a second failure is not said again" (sh.st.message.isEmpty) sh.st.message
    let some sh ← stepKeys tr sh #[.ctrl 'q'] | check "shell: the quit key asked" false ""; return
    check "shell: the quit key asks, naming the unsaved tab"
      (sh.st.mode == .confirmQuit && sh.st.message.startsWith "Unsaved changes in a.lean")
      sh.st.message
    let some sh ← stepKeys tr sh #[.esc] | check "shell: cancel" false ""; return
    -- the Scratchpad's input with copies still failing: `uncopied` names it after the tab
    let typedIn := { sh.st.scratch with input := "#eval 6 * 7" }
    let sh := { sh with st := { sh.st with scratch := typedIn } }
    let sh ← keepCopies sh
    let names := (← uncopied sh.st).map (·.name)
    check "shell: the Scratchpad's input without a current copy is among the uncopied"
      (names == #["a.lean", "the Scratchpad's input"]) s!"{names}"
    let sh := { sh with st := { sh.st with scratch := { sh.st.scratch with input := "" } } }
    -- the disk has room again: the next write succeeds, the quit keeps the copy
    Ideil.Rt.TestHooks.durableStandIn.set none
    let some sh ← stepKeys tr sh #[.char 'z'] | check "shell: edit 3" false ""; return
    let some sh ← stepCopies tr sh | check "shell: copies due 3" false ""; return
    check "shell: a write that succeeds makes copies writable again" sh.st.backupsOn ""
    let r ← stepKeys tr sh #[.ctrl 'q']
    check "shell: … and the quit key quits at once, the copy kept"
      (r.isNone && (← Ideil.Project.Recovery.scan rdir).size == 1) ""
    -- a file whose name cannot name a copy (a trailing blank), beside one that can
    let b := proj / "b.lean "
    IO.FS.writeFile b "def b := 1\n"
    copyReports.set #[]
    Ideil.Project.Recovery.startOver  -- the next start: another instance
    let st1 ← initialState #[a, b] "" 60 12
    let some sh ← stepKeys tr { st := st1 } | check "shell: second start" false ""; return
    let some sh ← stepKeys tr sh #[.char 'q'] | check "shell: edit a" false ""; return
    let st := (sh.st.switchTab 1).1
    let some sh ← stepKeys tr { sh with st } #[.char 'w'] | check "shell: edit b" false ""; return
    let some sh ← stepCopies tr sh | check "shell: copies due 4" false ""; return
    check "shell: the tab that can have no copy is named once, with why"
      (sh.st.message == "No recovery copy of b.lean⟨U+0020⟩: its path begins or ends with a blank; \
        a quit asks before discarding its changes") sh.st.message
    let some sh ← stepKeys tr sh #[.ctrl 'q'] | check "shell: the quit asked" false ""; return
    check "shell: the quit asks about that tab alone"
      (sh.st.mode == .confirmQuit && (sh.st.dialog?.map (·.body[0]!)) ==
        some "No recovery copy could be written for b.lean⟨U+0020⟩.")
      s!"{sh.st.dialog?.map (·.body)}"
    let r ← stepKeys tr sh #[.tab, .enter]
    let texts := (← Ideil.Project.Recovery.scan rdir).map fun (_, c) =>
      (c.toOption.map Backup.text).getD "?"
    check "shell: Discard quits; the other tab's copy is kept with its text"
      (r.isNone && texts == #["xyzqdef a := 1\n"]) s!"{texts}"
    -- a start on a file that no longer reads as text keeps that file's copy
    IO.FS.writeBinFile a (ByteArray.mk #[0x63, 0x61, 0x66, 0xe9, 0x0a])
    Ideil.Project.Recovery.startOver
    let st2 ← initialState #[a] "" 60 12
    check "shell: a start on a file that is not text leaves its tab empty and unmodified"
      (st2.cur.doc.loadError.isSome && !st2.cur.doc.dirty) st2.message
    let some sh ← stepKeys tr { st := st2 } | check "shell: third start" false ""; return
    let some sh ← stepCopies tr sh | check "shell: copies due 5" false ""; return
    check "shell: … and its copy is still there after the copies were synced"
      ((← Ideil.Project.Recovery.scan rdir).size == 1) ""
    let r ← stepKeys tr sh #[.ctrl 'q']
    check "shell: … also after a quit" (r.isNone && (← Ideil.Project.Recovery.scan rdir).size == 1)
      ""
  finally
    Ideil.Rt.TestHooks.durableStandIn.set none
    Ideil.Project.Recovery.dirOverride.set saved

/-- The kind and text of each copy in the folder `rdir`, sorted by kind. -/
def copyKinds (rdir : System.FilePath) : IO (Array (String × String)) := do
  let cs := (← Ideil.Project.Recovery.scan rdir).filterMap fun (_, c) =>
    c.toOption.map fun b => (match b.kind with
      | .file => "file" | .untitled => "untitled" | .scratch => "scratch", b.text)
  return cs.qsort (·.1 < ·.1)

/-- Two copies for one path. Each change to the source replaces the earlier bytes even without
a normal quit. A pending write cannot outlive removal of the copy. -/
def copyVersionChecks (check : Check) : IO Unit := withTempDir fun tmp => do
  let saved ← Ideil.Project.Recovery.dirOverride.get
  let rdir := tmp / "recover"
  Ideil.Project.Recovery.dirOverride.set (some rdir)
  copyReports.set #[]
  copyOutcomes.set {}
  try
    let path := (tmp / "a.lean").toString
    let a := { diskTab path "one" true with uid := 1, editGen := 1 }
    let tr ← Stub.new 60 12
    -- Start the write this step. Keep the next step free to queue a replacement or remove it.
    let put (sh : Shell) (d : EditorDoc) : IO Shell := do
      let some next ← stepKeys tr { sh with st := stateWith #[d], recoverDue := some 0,
                                            recoveryMs := 0 }
        | throw (IO.userError "quit during a recovery step")
      return next
    let written (label text : String) : IO Unit := do
      waitRecoveryWrites
      let copies ← copyKinds rdir
      check label (copies == #[("file", text)]) s!"{copies}"
    let sh ← put { st := stateWith #[a] } a
    written "recovery: the first copy has no final newline" "one"
    let b := { a with doc := { a.doc with finalNewline := true } }
    let sh ← put sh b
    written "recovery: the final newline alone changes the copy" "one\n"
    let c := RunEol.withEol b true
    let sh ← put sh c
    written "recovery: the sequence alone changes the copy" "one\r\n"
    let d := { c with uid := 2, buf := Buffer.ofString "two" }
    let sh ← put sh d
    written "recovery: a new tab with the same edit count has its own copy" "two\r\n"
    let e := d.withText (Buffer.ofString "three")
    let sh ← put sh e
    written "recovery: a later edit changes the copy" "three\r\n"
    let f := e.withText (Buffer.ofString "four")
    let sh ← put sh f
    let sh ← put sh (RunEol.withEol f false)
    written "recovery: queued writes finish with the newest bytes" "four\n"
    let sh ← put sh a
    let _ ← put sh (diskTab path "one")
    waitRecoveryWrites
    check "recovery: no late write after the copy was dropped" (← copyKinds rdir).isEmpty ""
  finally
    waitRecoveryWrites
    copyReports.set #[]
    copyOutcomes.set {}
    Ideil.Project.Recovery.dirOverride.set saved

/-- A step of a quit route: a key pressed in one step of the loop, or a change made between steps
(a folder made read-only, a stand-in for a full disk, an edit of the Scratchpad's input). -/
inductive Step where
  /-- One step of the loop with this key pressed. -/
  | key (k : Key)
  /-- A change of the world or of the shell between two steps. -/
  | io (f : Shell → IO Shell)

instance : Coe Key Step := ⟨.key⟩

/-- The input of the Scratchpad of `sh` set to `t` (a change the copies follow). -/
def setInput (t : String) (sh : Shell) : IO Shell :=
  return { sh with st := { sh.st with scratch := { sh.st.scratch with input := t } } }

/-- One quit route on the stub GUI loop, in its own recovery folder under `tmp`: a start on the file
`file` (with `askToSaveOnQuit = on` when `ask`, copies off when `off`), a keystroke in it and the
Scratchpad's input `#eval 6 * 7`, both copies written (copies on), then the steps `steps`. The
value is whether the app quit after the last step, the copies left in the folder, and the shell
after the last step that did not quit. -/
def quitSteps (tr : Stub.Rec) (tmp : System.FilePath) (name : String) (file : System.FilePath)
    (ask : Bool) (steps : Array Step) (off : Bool := false) :
    IO (Bool × Array (String × String) × Option Shell) := do
  let rdir := tmp / s!"recover-{name}"
  Ideil.Project.Recovery.dirOverride.set (some rdir)
  copyReports.set #[]
  copyOutcomes.set {}
  removeFailures.set #[]
  let st0 ← initialState #[file] "" 60 12
  let st0 := { st0 with configSaved := { st0.configSaved with askToSaveOnQuit := some ask } }
  let st0 := if off then { st0 with recoveryOn := false, backupsOn := false } else st0
  let some sh ← stepKeys tr { st := st0 } | return (true, #[], none)
  let some sh ← stepKeys tr sh #[.char 'x'] | return (true, #[], none)
  let sh ← setInput "#eval 6 * 7" sh
  let some sh ← stepKeys tr sh | return (true, #[], none)
  -- both copies written and read back before the steps (copies on)
  let mut sh ← if off then pure sh else keepCopies sh
  for st in steps do
    match st with
    | .io f => sh ← f sh
    | .key k =>
      match ← stepKeys tr sh #[k] with
      | some sh' => sh := sh'
      | none => return (true, ← copyKinds rdir, some sh)
  return (false, ← copyKinds rdir, some sh)

/-- `quitSteps` with keys only: whether the app quit after the last key, and the copies left. -/
def quitRoute (tr : Stub.Rec) (tmp : System.FilePath) (name : String) (file : System.FilePath)
    (ask : Bool) (keys : Array Key) : IO (Bool × Array (String × String)) := do
  let (q, cs, _) ← quitSteps tr tmp name file ask (keys.map Step.key)
  return (q, cs)

/-- The body of the dialog of `sh` (empty when none is open). -/
def dialogBody (sh : Option Shell) : Array String :=
  ((sh.bind (·.st.dialog?)).map (·.body)).getD #[]

/-- The first line of the dialog of `sh`, if one is open. -/
def dialogLine (sh : Option Shell) : String :=
  ((sh.bind (·.st.dialog?)).bind (·.body[0]?)).getD ""

/-- The stand-in for a full disk: every durable write fails at its data step; removals work. -/
def fullDisk (sh : Shell) : IO Shell := do
  Ideil.Rt.TestHooks.durableStandIn.set (some fun s =>
    if s == "data" then throw (IO.userError "stand-in: no space left on device") else pure ())
  return sh

/-- The folders of the instances in the recovery folder `rdir` (`Recovery.Instance.ofName?`). -/
def instanceFolders (rdir : System.FilePath) : IO (Array System.FilePath) := do
  let names ← try Ideil.Rt.IO.listDir rdir catch _ => return #[]
  return names.filterMap fun (n : String) =>
    if (Ideil.Project.Recovery.Instance.ofName? n).isSome then some (rdir / n) else none

/-- The recovery folder of the route `name` under `tmp`, and the folder of each instance in it,
made read-only (`0o500`): copy writes and removals in them fail. -/
def readOnlyFolder (tmp : System.FilePath) (name : String) (sh : Shell) : IO Shell := do
  for d in ← instanceFolders (tmp / s!"recover-{name}") do
    IO.setAccessRights d { user := { read := true, execution := true } }
  IO.setAccessRights (tmp / s!"recover-{name}") { user := { read := true, execution := true } }
  return sh

/-- The recovery folder of the route `name` under `tmp` given its mode back (`0o700`). -/
def writableFolder (tmp : System.FilePath) (name : String) : IO Unit := do
  let rw : IO.AccessRight := { read := true, write := true, execution := true }
  IO.setAccessRights (tmp / s!"recover-{name}") { user := rw }
  for d in ← instanceFolders (tmp / s!"recover-{name}") do IO.setAccessRights d { user := rw }

/-- Which copies each quit route removes (`quitChecked`, `QuitRule`): a quit never removes the copy
of something that it did not save to a file and no quit dialog named; what a dialog acts on is
what it named when it opened; a copy that cannot be removed is told about and not restored. -/
def quitRouteChecks (check : Check) : IO Unit := withTempDir fun tmp => do
  let saved ← Ideil.Project.Recovery.dirOverride.get
  try
    let a := tmp / "a.lean"
    let nameless := tmp / "notes.lean "
    IO.FS.writeFile a "def a := 1\n"
    IO.FS.writeFile nameless "def n := 1\n"
    let tr ← Stub.new 60 12
    let both := #[("file", "xdef a := 1\n"), ("scratch", "#eval 6 * 7")]
    let input := #[("scratch", "#eval 6 * 7")]
    let r ← quitRoute tr tmp "hot" a false #[.ctrl 'q']
    check "quit routes: a hot exit keeps both copies" (r == (true, both)) s!"{r}"
    let r ← quitRoute tr tmp "discard" a true #[.ctrl 'q', .ctrl 'q', .tab, .enter]
    check "quit routes: Discard of the quit dialog removes the file's copy, keeps the input's"
      (r == (true, input)) s!"{r}"
    let disk ← IO.FS.readFile a
    check "quit routes: … and the file on disk is as it was" (disk == "def a := 1\n") disk
    let r ← quitRoute tr tmp "saveall" a true #[.ctrl 'q', .ctrl 's']
    let disk ← IO.FS.readFile a
    check "quit routes: Save All of the quit dialog saves and keeps the input's copy"
      (r == (true, input) && disk == "xdef a := 1\n") s!"{r} {disk}"
    IO.FS.writeFile a "def a := 1\n"
    let r ← quitRoute tr tmp "nocopy" nameless false #[.ctrl 'q', .ctrl 's']
    let disk ← IO.FS.readFile nameless
    check "quit routes: Save All of the no-recovery-copy dialog keeps the input's copy"
      (r == (true, input) && disk == "xdef n := 1\n") s!"{r} {disk}"
    -- a full disk while the dialog is open (writes fail, removals work): the input's newest
    -- edit has no copy, and the dialog named the tab alone
    try
      let (q, cs, sh) ← quitSteps tr tmp "fulldisk" a true
        #[.io (setInput "#eval 6 * 7 + 1"), .key (.ctrl 'q'), .io fullDisk, .key .tab,
          .key .enter]
      check "quit routes: a full disk while the dialog is open: Discard does not quit"
        (!q && dialogLine sh ==
          "The Scratchpad's input has no recovery copy (stand-in: no space left on device).")
        s!"{q} {dialogLine sh}"
      check "quit routes: … and the input's older copy is still there" (cs == both) s!"{cs}"
      let some sh := sh | check "quit routes: the shell" false ""; return
      let r ← stepKeys tr sh #[.ctrl 'q', .tab, .enter]
      check "quit routes: … the input's dialog quits, removing what the two dialogs named"
        (r.isNone && (← copyKinds (tmp / "recover-fulldisk")).isEmpty) ""
    finally
      Ideil.Rt.TestHooks.durableStandIn.set none
    -- the same with a recovery folder that becomes read-only: removals fail too
    IO.FS.writeFile a "def a := 1\n"
    try
      let (q, _, sh) ← quitSteps tr tmp "readonly" a true
        #[.io (setInput "#eval 6 * 7 + 1"), .key (.ctrl 'q'), .io (readOnlyFolder tmp "readonly"),
          .key .tab, .key .enter, .key .tab, .key .enter]
      check "quit routes: a read-only folder: the input's dialog's quit tells the removals failed"
        (!q && dialogBody sh == #["IDEiL could not remove the recovery copies of these 2 items:",
          "  a.lean", "  the Scratchpad's input", "The next start does not restore them."])
        s!"{q} {dialogBody sh}"
      let some sh := sh | check "quit routes: the shell" false ""; return
      let some sh' ← stepKeys tr sh #[.ctrl 'q'] | check "quit routes: the quit key quit" false ""
      check "quit routes: … the quit key does not answer it" (sh'.st.dialog?.isSome) ""
      let r ← stepKeys tr sh #[.enter]
      check "quit routes: … its Quit (Enter) quits" r.isNone ""
      writableFolder tmp "readonly"
      check "quit routes: … the copies are still there before the next start"
        ((← copyKinds (tmp / "recover-readonly")).size == 2) ""
      Ideil.Project.Recovery.startOver
      let (items, _) ← Ideil.Project.Recovery.loadFor (← copyRoot sh.st)
      check "quit routes: … and the next start restores neither discarded text"
        items.isEmpty s!"{items.map (·.backup.text)}"
      check "quit routes: … and removes the marked copies"
        (← copyKinds (tmp / "recover-readonly")).isEmpty ""
    finally
      writableFolder tmp "readonly"
    -- Save All, then the saved file's copy cannot be removed
    IO.FS.writeFile a "def a := 1\n"
    try
      let (q, _, sh) ← quitSteps tr tmp "saveallro" a true
        #[.key (.ctrl 'q'), .io (readOnlyFolder tmp "saveallro"), .key (.ctrl 's')]
      check "quit routes: Save All whose copy cannot be removed tells so"
        (!q && dialogLine sh == "IDEiL could not remove the recovery copies of a.lean.")
        s!"{q} {dialogLine sh}"
      let some sh := sh | check "quit routes: the shell" false ""; return
      discard <| stepKeys tr sh #[.enter]
      writableFolder tmp "saveallro"
      Ideil.Project.Recovery.startOver
      let (items, _) ← Ideil.Project.Recovery.loadFor (← copyRoot sh.st)
      check "quit routes: … and the next start restores the input alone, not the old file text"
        (items.map (·.backup.text) == #["#eval 6 * 7"]) s!"{items.map (·.backup.text)}"
    finally
      writableFolder tmp "saveallro"
    -- copies off: the dialog names the input beside the tab; Save All then asks about it alone
    IO.FS.writeFile a "def a := 1\n"
    discard <| Stub.take tr
    let (q, _, sh) ← quitSteps tr tmp "off" a false #[.key (.ctrl 'q')] (off := true)
    check "quit routes: copies off: the dialog lists the input first, then the tab"
      (!q && dialogBody sh == #["Unsaved changes in these 2 items:", "  the Scratchpad's input",
        "  a.lean"]) s!"{q} {dialogBody sh}"
    let forward (log : Array String) : Nat := (log.filter (· == "bring forward")).size
    check "quit routes: … the window comes forward when the quit dialog opens"
      (forward (← Stub.take tr) == 1) ""
    let some sh := sh | check "quit routes: the shell" false ""; return
    let some sh ← stepKeys tr sh #[.ctrl 's'] | check "quit routes: Save All quit" false ""; return
    let some sh ← stepKeys tr sh | check "quit routes: Save All quit" false ""; return
    check "quit routes: … Save All saves the tab, then asks about the input alone"
      (dialogLine (some sh) ==
        "The Scratchpad's input has no recovery copy (recovery copies are off)." &&
        (← IO.FS.readFile a) == "xdef a := 1\n") (dialogLine (some sh))
    check "quit routes: … and that dialog, opened after the save, brings the window forward too"
      (forward (← Stub.take tr) == 1) ""
    let some sh ← stepKeys tr sh #[.pageDown] | check "quit routes: a key" false ""; return
    check "quit routes: … a key inside the same dialog brings nothing forward again"
      (forward (← Stub.take tr) == 0) ""

    let r ← stepKeys tr sh #[.tab, .enter]
    check "quit routes: … whose Quit (Tab, Enter) quits" r.isNone ""
    -- an input method's composition that did not reach the clean tab before the quit's check:
    -- the quit names the tab instead of ending without a word
    IO.FS.writeFile a "def a := 1\n"
    Ideil.Project.Recovery.dirOverride.set (some (tmp / "recover-compose"))
    copyReports.set #[]
    copyOutcomes.set {}
    let st0 ← initialState #[a] "" 60 12
    let st0 := { st0 with composition := { text := "かな", start := 2 } }
    let some sh ← stepKeys tr { st := st0 } | check "quit routes: compose start" false ""; return
    let r ← stepKeys tr sh #[.ctrl 'q']
    check "quit routes: a composition that is not in the clean tab yet: the quit names the tab"
      (r.isSome && dialogBody r == #["No recovery copy could be written for a.lean.",
        s!"a.lean: {composingWhy}.", "Your changes will be lost if you don't save them."])
      s!"{dialogBody r}"
  finally
    Ideil.Project.Recovery.dirOverride.set saved

/-! ## 5. A start reads the headers of other workspaces' copies only -/

/-- `Recovery.loadFor` reads a copy of another root no further than its header; a copy without a
header is still refused and set aside. -/
def loadChecks (check : Check) : IO Unit := withTempDir fun tmp => do
  let saved ← Ideil.Project.Recovery.dirOverride.get
  let rdir := tmp / "recover"
  Ideil.Project.Recovery.dirOverride.set (some rdir)
  try
    IO.FS.createDirAll rdir
    let mine : Backup := { kind := .scratch, root := "/p", text := "#eval 1" }
    let other : Backup := { kind := .scratch, root := "/elsewhere", text := "#eval 2" }
    -- another root's copy whose text is cut short: only a full read would notice
    IO.FS.writeFile (rdir / "1-other") (other.encode.dropEnd 2).toString
    IO.FS.writeFile (rdir / "2-mine") mine.encode
    IO.FS.writeFile (rdir / "3-junk") "no header at all"
    check "load: the header names the root"
      ((Backup.headerRoot other.encode.toUTF8).toOption == some "/elsewhere") ""
    let (items, bad) ← Ideil.Project.Recovery.loadFor "/p"
    let names := ((← rdir.readDir).map (·.fileName)).qsort (· < ·)
    check "load: the root's copy is read, another root's is left alone, junk is set aside"
      (items.map (·.backup.text) == #["#eval 1"] && bad.size == 1 &&
        names == #["1-other", "2-mine", "3-junk.bad"]) s!"{names} {bad}"
  finally
    Ideil.Project.Recovery.dirOverride.set saved

/-! ## 6. The marker of discarded copies -/

/-- The marker beside the recovery folder: a line with an empty name is dropped; a marker over its
cap is never rewritten (nothing is recorded, so the quit says the copy comes back) and older lines
are never dropped to make room; a file's open message names a marked leftover as discarded, never
as a copy from a crash. -/
def markerChecks (check : Check) : IO Unit := withTempDir fun tmp => do
  let saved ← Ideil.Project.Recovery.dirOverride.get
  let rdir := tmp / "recover"
  Ideil.Project.Recovery.dirOverride.set (some rdir)
  try
    IO.FS.createDirAll rdir
    let proj := tmp / "proj"
    IO.FS.createDirAll proj
    let file := proj / "m.lean"
    IO.FS.writeFile file "def m := 1\n"
    let canon ← Ideil.Project.Recovery.canonicalOf file
    let copy := Ideil.Project.Recovery.pathIn rdir canon
    let b : Backup := { kind := .file, path := canon, root := "/elsewhere", time := 7,
                        text := "def m := 2\n" }
    IO.FS.writeFile copy b.encode
    let marker := Ideil.Project.Recovery.markerOf rdir
    IO.FS.writeFile marker "\t7\t0000000000000000\nkept\t1\t0000000000000000\n"
    let lines ← Ideil.Project.Recovery.readMarker rdir
    check "marker: a line with an empty name is dropped when read"
      (lines == some #["kept\t1\t0000000000000000"]) s!"{lines}"
    -- a marker over its cap: never rewritten, nothing recorded
    let big := String.join (List.replicate (Ideil.Project.Recovery.markerMaxBytes / 10 + 1)
      "abcdefghi\n")
    IO.FS.writeFile marker big
    let ok ← Ideil.Project.Recovery.markDiscarded #[copy]
    check "marker: one over its cap is left as it is, and the copy is not recorded"
      (!ok && (← IO.FS.readFile marker) == big) ""
    -- a marker that the new line would take past its cap: nothing dropped, nothing recorded
    let near := String.join (List.replicate (Ideil.Project.Recovery.markerMaxBytes / 10 - 1)
      "abcdefghi\n")
    IO.FS.writeFile marker near
    let ok2 ← Ideil.Project.Recovery.markDiscarded #[copy]
    check "marker: a line that would take it past its cap is refused, older lines kept"
      (!ok2 && (← IO.FS.readFile marker) == near) ""
    -- recorded: the file's open message names the copy as discarded, not as one from a crash
    IO.FS.removeFile marker
    let ok3 ← Ideil.Project.Recovery.markDiscarded #[copy]
    let (doc, _) ← Document.load file
    let msg ← openMessage doc ""
    check "marker: a marked leftover's open message says a quit discarded it, never a crash"
      (ok3 && (msg.splitOn "that a quit discarded").length > 1 &&
        (msg.splitOn "from a crash").length == 1) msg
  finally
    Ideil.Project.Recovery.dirOverride.set saved

/-- Every check of this file. -/
def run (check : Check) : IO Unit := do
  quitChecks check
  restoreChecks check
  deleteChecks check
  shellChecks check
  copyVersionChecks check
  quitRouteChecks check
  loadChecks check
  markerChecks check

end LeanTests.UnsavedWork
