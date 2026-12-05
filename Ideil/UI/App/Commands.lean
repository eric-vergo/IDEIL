/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.App.Jobs
import Ideil.UI.Update

/-!
# Shell commands

`runCmds` runs the commands of the reducer in order until `.quit`. The commands are these:

* save and open files;
* the engine hooks;
* clipboard and title;
* the disk check;
* `Cmd.io`, through `runJob`.

`requestPaste` is handled here, because it feeds a paste back through `update`.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

/-- The active tab changed. This tells the engine (`Hooks.onDocSwitched`) and makes its poll due in
this tick (`afterTick`). Thus the frame after the switch shows the engine item of the new tab. It
does not show the item of the tab that the user left (a `✓` for a file that has no worker yet). -/
private def docSwitched (hooks : Hooks) (sh : Shell) : IO Shell := do
  hooks.onDocSwitched sh.st
  return { sh with lastPoll := 0 }

/-- The shell after the active tab was saved as `doc`. The tab is marked saved, its recovery copy is
dropped and the engine is told. If the `[Save]` of the Close Tab dialog started the save, the tab
closes. -/
private def afterSaved (hooks : Hooks) (pf : Platform) (sh : Shell) (doc : Document) :
    IO Shell := do
  -- (a crash-handler text still being serialized is for the text before the save)
  let mut sh := { sh with st := sh.st.markSaved doc, crashText := none, crashTextStale := false }
  pf.setRecovery "" ""
  sh ← clearRecovery sh
  dropRecoveryOf doc.path
  for u in ← hooks.onSaved sh.st do
    sh := { sh with st := sh.st.applyEngineUpdate u }
  -- the Close Tab dialog's `[Save]` closes the tab once saved
  let (st, cs) := sh.st.closeAfterSaved
  sh := { sh with st }
  if cs.contains .docSwitched then sh ← docSwitched hooks sh
  return sh

/-- The open tab, other than the active tab, whose file `p` names, found by the file itself. The
match is by one of these:

* the real path (each link resolved, `ConfigDir.canonicalPath`);
* when `p` names an existing file, the same device and inode. This is one file under a different
  spelling, a different letter case on a volume that ignores case, or a hard link.

The value is `none` when no other tab has the file. -/
def openElsewhere (st : State) (p : System.FilePath) : IO (Option String) := do
  let key ← Ideil.Project.ConfigDir.canonicalPath p
  let id? := match ← (try some <$> Ideil.Rt.IO.stat p catch _ => pure none) with
    | some x => if x.kind == Ideil.Rt.IO.Kind.file then some (x.dev, x.ino) else none
    | none => none
  let me := st.cur.uid
  for d in st.allDocs do
    if d.uid == me || d.untitled then continue
    let q := st.absPath d.doc.path
    if (← Ideil.Project.ConfigDir.canonicalPath q) == key then return some d.tabName
    if let some id := id? then
      if let some y ← (try some <$> Ideil.Rt.IO.stat q catch _ => pure none) then
        if y.kind == Ideil.Rt.IO.Kind.file && (y.dev, y.ino) == id then return some d.tabName
  return none

/-- The reason of a failed save for the message of Save All: the text of the error `e`, without
the document's name `name` (`Document.displayName`) before it and the `; nothing was written`
after it. -/
def saveFailReason (name : String) (e : IO.Error) : String :=
  let t := toString e
  let t := if t.startsWith (name ++ " ") then (t.drop (name.length + 1)).copy else t
  if t.endsWith "; nothing was written" then (t.dropEnd "; nothing was written".length).copy else t

/-- `Cmd.quit`: ends the editor. A quit that keeps the unsaved buffers writes their copies first,
and asks instead about the tabs whose current text is in no copy (`quitKeeping`). A quit that
discards the unsaved changes the quit dialog named writes the copies it keeps first (the
Scratchpad's input, `quitDiscarding`). A signal's quit never waits. The viewer window of the
terminal, the site servers and a running Library download end with the editor. -/
private def quitNow (sh : Shell) : IO Shell := do
  let (sh, go) ← if sh.sigQuit then pure (sh, true)
    else if sh.st.quitKeeps then quitKeeping sh else quitDiscarding sh
  if !go then return sh
  Ideil.Project.Viewer.stop
  Ideil.Project.Serve.stopAll
  -- a running Library download: git and what it started end, its partial folder goes
  Ideil.Project.Library.stopAll
  return { sh with quit := true }

/-- Runs one command, except `requestPaste` (see `runCmds`). -/
private def runCmd (hooks : Hooks) (pf : Platform) (sh : Shell) (cmd : Cmd) : IO Shell := do
  let mut sh := sh
  match cmd with
  | .save =>
    -- only a text tab is a file (a diff tab carries its file's path, but not its text); the
    -- dialogs that end in a save (Overwrite, the close prompt) reach this for any active tab
    if !(sh.st.cur.kind matches .text) || sh.st.readOnly then
      sh := { sh with st := { sh.st with message := s!"Not saved: {sh.st.cur.tabName} is not a \
        file you can edit" } }
      return sh
    -- an untitled tab has no file yet (the Close Tab dialog's `[Save]` reaches this): Save asks
    -- for its path first, as its Ctrl-S does
    if sh.st.cur.untitled then
      return { sh with st := (RunDisk.saveUntitled { sh.st with pickAccepted? := none }).1 }
    try
      -- an armed overwrite replaces the file the conflict found, and only that one
      let d := sh.st.cur
      let recorded := match d.overwriteArmed, d.conflictFound with
        | true, some f => Recorded.ofFound f
        | _, _ => d.doc.recorded
      match ← d.doc.save d.buf recorded with
      | .saved doc => sh ← afterSaved hooks pf sh doc
      | .changedOnDisk found =>
        -- `[Overwrite] [Revert] [Cancel]`
        let st :=
          ({ sh.st with message := State.changedOnDiskMessage sh.st }.setOverwriteArmed true)
        let st := st.modifyDoc fun d => { d with conflictFound := some found }
        sh := { sh with st := st.openDialog (State.overwriteDialog sh.st.cur.tabName) }
    catch e =>
      sh := { sh with st := { sh.st with message := s!"Save failed: {e}" } }
  | .saveAs p recorded =>
    -- the untitled tab takes the name only once the file is written
    if !(sh.st.cur.kind matches .text) || !sh.st.cur.untitled || sh.st.readOnly then
      return sh
    -- a file another tab holds, under any spelling of its path, is not written over from here
    if let some other ← openElsewhere sh.st p then
      return { sh with st := sh.st.withMessage s!"{p} is open in another tab ({other})" }
    let named := RunDisk.adoptPath sh.st p
    try
      match ← named.doc.save named.buf recorded with
      | .saved doc =>
        sh ← afterSaved hooks pf { sh with st := named } doc
        -- the tab has another path: the engine follows it
        sh ← docSwitched hooks sh
      | .changedOnDisk found =>
        let st := sh.st.withMessage s!"{p.fileName.getD p.toString} exists already"
        sh := { sh with st := st.openDialog (RunDisk.replaceDialog p found) }
    catch e =>
      sh := { sh with st := { sh.st with message := s!"Save failed: {e}" } }
  | .saveAll =>
    -- every dirty, writable tab, with `.save`'s mtime policy (a file changed on disk is skipped)
    let st := sh.st
    let mut failed : Array (String × String) := #[]
    let mut saved := 0
    -- the other editor group's tabs too (its group first, then the focused one)
    let mut other? := st.other?
    if let some g := st.other? then
      let mut odocs := g.docs
      for i in [0:odocs.size] do
        let d := odocs[i]!
        unless d.doc.dirty && !d.readOnly && d.kind matches .text do continue
        if d.untitled then
          failed := failed.push (d.tabName, "untitled: Save names it")
          continue
        try
          match ← d.doc.save d.buf with
          | .saved doc =>
            odocs := odocs.set! i { d with doc, overwriteArmed := false }
            saved := saved + 1
            dropRecoveryOf doc.path
          | .changedOnDisk _ => failed := failed.push (d.tabName, "changed on disk")
        catch e => failed := failed.push (d.tabName, saveFailReason d.doc.displayName e)
      other? := some { g with docs := odocs }
    let mut docs := st.docs
    for i in [0:docs.size] do
      let d := docs[i]!
      unless d.doc.dirty && !d.readOnly && d.kind matches .text do continue
      if d.untitled then  -- Save asks for its path
        failed := failed.push (d.tabName, "untitled: Save names it")
        continue
      try
        match ← d.doc.save d.buf with
        | .saved doc =>
          docs := docs.set! i { d with doc, overwriteArmed := false }
          saved := saved + 1
          dropRecoveryOf doc.path
        | .changedOnDisk _ => failed := failed.push (d.tabName, "changed on disk")
      catch e => failed := failed.push (d.tabName, saveFailReason d.doc.displayName e)
    let message := if failed.isEmpty then s!"Saved {saved} file{if saved == 1 then "" else "s"}"
      else s!"Not saved: {", ".intercalate (failed.toList.map fun (n, why) => s!"{n} ({why})")}"
    sh := { sh with st := { st with docs, message, other? }, saveAllFailed := failed }
    sh ← clearRecovery sh
    if st.dirty && !sh.st.dirty then
      sh := { sh with crashText := none, crashTextStale := false }
      pf.setRecovery "" ""
      for u in ← hooks.onSaved sh.st do
        sh := { sh with st := sh.st.applyEngineUpdate u }
  | .openFile path readOnly goto =>
    let st := sh.st
    let before := st.title
    -- the tree and quick open pass absolute paths; tabs may hold relative ones
    let cwd ← IO.currentDir
    -- opening a file (no `goto`: not a jump, which recorded already) is a
    -- place in the back history
    -- a tab may hold the same file under another spelling (`/tmp` vs
    -- `/private/tmp`, a symlinked folder): compare real paths when the normalised ones differ
    let same ← sameOpenFile cwd st path
    -- a file open in the other editor group focuses that group
    let st := (st.toGroupWith same).1
    let st ← match st.docs.findIdx? same with
      | some i => pure (st.switchTab i (record := goto.isNone)).1
      | none => do
        -- an image opens as an image tab that waits for its probe (a task reads the header:
        -- `syncImageProbes`; nothing is read here, the file may be a FIFO or a device)
        if Image.isImagePath path then
          let st0 := if goto.isNone then st.recordNav else st
          let id ← nextImageProbe
          let st := (st0.openImageChecking path id (Document.relativeName cwd path)).1
          -- (a `stat` does not block on a FIFO; only an existing regular file is recorded)
          let regular ← try pure ((← Ideil.Rt.IO.stat path).kind == .file) catch _ => pure false
          let recent ← if regular && sh.recentOn then
            Ideil.Project.Tree.addRecent st.recent (Path.absOf path cwd) else pure st.recent
          pure { st with recent }
        else
        let (doc, buf) ← Document.load path
        let extra ← openMessage doc ""
        let st0 := if goto.isNone && !State.isBinaryLoad doc then st.recordNav else st
        let st := st0.openDoc ({ buf, doc, readOnly } : EditorDoc).withLang
        let recent ← if sh.recentOn && doc.loadError.isNone then
            Ideil.Project.Tree.addRecent st.recent (Path.absOf path cwd) else pure st.recent
        let st := { st with recent }
        -- a binary file got no tab; keep `openDoc`'s message
        -- an SVG is text here; no preview
        let extra := if path.toString.toLower.endsWith ".svg" && doc.loadError.isNone then
          (if extra.isEmpty then "SVG preview is not supported" else
            s!"{extra}; SVG preview is not supported") else extra
        pure (if extra.isEmpty || State.isBinaryLoad doc then st else st.withMessage extra)
    let st := match goto with
      | some p => (st.setBuf (st.buf.setCursor p)).setAnchor none
      | none => st
    -- a restored tab's scroll
    let st := st.takeSessionScroll (Path.absOf path cwd).toString
    let st := st.takeSessionGroup (Path.absOf path cwd).toString  -- its editor group
    -- opened by a single press on its Explorer row: the focus stays in the tree
    let st := if st.treeFocusFor == some (Path.absOf path cwd) then
      { st with focus := .sidebar, treeFocusFor := none }
      else { st with treeFocusFor := none }
    let st := st.ensureVisible
    sh := { sh with st, needFrame := true }
    sh ← docSwitched hooks sh
    if sh.st.title != before then pf.setTitle sh.st.title
  | .docSwitched => sh ← docSwitched hooks sh
  | .checkDisk all force => sh ← checkDisk hooks sh all force
  | .openUrl url => openUrl url  -- a Markdown preview's http(s)/mailto link
  | .quitIfSaved =>
    -- the Save All of a quit question: quit when it left nothing unsaved, else stay open and say
    -- what was not saved (`Cmd.saveAll` ran just before)
    -- (the Scratchpad's input that a quit would lose cannot be saved: it keeps IDEiL open too)
    let input := if sh.st.scratchUnkept then #[(State.scratchInputName, "cannot be saved")] else #[]
    let left := (sh.st.allDocs.filter fun d => d.doc.dirty && !d.readOnly).size + input.size
    if left > 0 then
      sh := { sh with st :=
        sh.st.withMessage (State.notSavedQuitText (sh.saveAllFailed ++ input) left) }
    -- every tab is saved: what is left with a copy (the Scratchpad's input) is kept, as by a hot
    -- exit, and its copy is checked again
    else sh ← quitNow { sh with st := { sh.st with quitKeeps := sh.st.backupsOn,
                                                   quitUncopiedAsked := false } }
  | .quit => sh ← quitNow sh
  | .redraw => sh := { sh with prev := none }
  | .docChanged => sh := { sh with changed := true }
  | .restartEngine => hooks.onRestart sh.st
  | .build => hooks.onBuild sh.st
  | .blueprint op => hooks.onBlueprint sh.st op
  | .setClipboard t => pf.setClipboard t
  | .setTitle t => pf.setTitle t
  | .requestPaste => pure ()
  | .io job => sh ← runJob pf sh job
  return sh

/-- Runs the commands of the reducer in order, and stops at `.quit`. `requestPaste` reads the
clipboard of the platform and feeds it back through `update` as a bracketed paste. -/
def runCmds (hooks : Hooks) (pf : Platform) (sh : Shell) (cmds : Array Cmd) : IO Shell := do
  let mut sh := sh
  for cmd in cmds do
    if sh.quit then break
    match cmd with
    | .requestPaste =>
      -- the platform clipboard, else the internal one (the terminal cannot read its clipboard)
      let t? := match ← pf.getClipboard with
        | some t => some t
        | none => if sh.st.clipboard.isEmpty then none else some sh.st.clipboard
      if let some t := t? then
        let (st, cs) := update sh.st (.key (.paste t))
        sh := { sh with st }
        for c in cs do
          unless sh.quit do sh ← runCmd hooks pf sh c
    | c => sh ← runCmd hooks pf sh c
  return sh

end Ideil.UI
