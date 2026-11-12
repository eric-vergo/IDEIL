/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.App.Jobs
import Ideil.UI.Update

/-!
# Shell commands

`runCmds`, which runs the reducer's commands in order until `.quit`: saving, opening files, the
engine hooks, clipboard and title, the disk check, and `Cmd.io` through `runJob`. `requestPaste`
is handled here, as it feeds a paste back through `update`.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

/-- Run one command, except `requestPaste` (see `runCmds`). -/
private def runCmd (hooks : Hooks) (pf : Platform) (sh : Shell) (cmd : Cmd) : IO Shell := do
  let mut sh := sh
  match cmd with
  | .save =>
    try
      match ← sh.st.doc.save sh.st.buf (force := sh.st.overwriteArmed) with
      | .saved doc =>
        sh := { sh with st := sh.st.markSaved doc }
        pf.setRecovery "" ""
        sh ← clearRecovery sh
        for u in ← hooks.onSaved sh.st do
          sh := { sh with st := sh.st.applyEngineUpdate u }
        -- F-3 (QA7-305): the Close Tab dialog's `[Save]` closes the tab once saved
        let (st, cs) := sh.st.closeAfterSaved
        sh := { sh with st }
        if cs.contains .docSwitched then hooks.onDocSwitched sh.st
      | .changedOnDisk =>
        -- M1: `[Overwrite] [Revert] [Cancel]`
        let st := ({ sh.st with message := State.changedOnDiskMessage sh.st }.setOverwriteArmed true)
        sh := { sh with st := st.openDialog (State.overwriteDialog sh.st.cur.tabName) }
    catch e =>
      sh := { sh with st := { sh.st with message := s!"Save failed: {e}" } }
  | .saveAll =>
    -- every dirty, writable tab, with `.save`'s mtime policy (a file changed on disk is skipped)
    let st := sh.st
    let mut failed : Array String := #[]
    let mut saved := 0
    -- round 4 C4: the other editor group's tabs too (its group first, then the focused one)
    let mut other? := st.other?
    if let some g := st.other? then
      let mut odocs := g.docs
      for i in [0:odocs.size] do
        let d := odocs[i]!
        unless d.doc.dirty && !d.readOnly do continue
        if d.untitled then
          failed := failed.push s!"{d.tabName} (untitled: Save names it)"
          continue
        try
          match ← d.doc.save d.buf with
          | .saved doc => odocs := odocs.set! i { d with doc, overwriteArmed := false }; saved := saved + 1
          | .changedOnDisk => failed := failed.push s!"{d.tabName} (changed on disk)"
        catch e => failed := failed.push s!"{d.tabName} ({e})"
      other? := some { g with docs := odocs }
    let mut docs := st.docs
    for i in [0:docs.size] do
      let d := docs[i]!
      unless d.doc.dirty && !d.readOnly do continue
      if d.untitled then  -- F (QA6-507): Save asks for its path
        failed := failed.push s!"{d.tabName} (untitled: Save names it)"
        continue
      try
        match ← d.doc.save d.buf with
        | .saved doc => docs := docs.set! i { d with doc, overwriteArmed := false }; saved := saved + 1
        | .changedOnDisk => failed := failed.push s!"{d.tabName} (changed on disk)"
      catch e => failed := failed.push s!"{d.tabName} ({e})"
    let message := if failed.isEmpty then s!"Saved {saved} file{if saved == 1 then "" else "s"}"
      else s!"Not saved: {", ".intercalate failed.toList}"
    sh := { sh with st := { st with docs, message, other? } }
    sh ← clearRecovery sh
    if st.dirty && !sh.st.dirty then
      pf.setRecovery "" ""
      for u in ← hooks.onSaved sh.st do
        sh := { sh with st := sh.st.applyEngineUpdate u }
  | .openFile path readOnly goto =>
    let st := sh.st
    let before := st.title
    -- P6: the tree and quick open pass absolute paths; tabs may hold relative ones
    let cwd ← IO.currentDir
    -- F-4 (QA6-418): opening a file (no `goto`: not a jump, which recorded already) is a
    -- place in the back history
    -- F-2 (QA7-201): a tab may hold the same file under another spelling (`/tmp` vs
    -- `/private/tmp`, a symlinked folder): compare real paths when the normalised ones differ
    let same ← sameOpenFile cwd st path
    -- round 4 C4: a file open in the other editor group focuses that group
    let st := (st.toGroupWith same).1
    let st ← match st.docs.findIdx? same with
      | some i => pure (st.switchTab i (record := goto.isNone)).1
      | none => do
        -- round 4 C3: an image opens as an image tab (header probe, no text load)
        if Image.isImagePath path then
          let (info?, bytes) ← probeImage path
          let st0 := if goto.isNone && info?.isSome then st.recordNav else st
          let st := (st0.openImageDoc path info? bytes (Document.relativeName cwd path)).1
          let recent ← if info?.isSome && sh.recentOn then
            Ideil.Project.Tree.addRecent st.recent (Path.absOf path cwd) else pure st.recent
          pure { st with recent }
        else
        let (doc, buf) ← Document.load path
        let extra ← openMessage doc ""
        let st0 := if goto.isNone && !State.isBinaryLoad doc then st.recordNav else st
        let st := st0.openDoc ({ buf, doc, readOnly } : EditorDoc).withLang  -- round 4 C1
        let recent ← if sh.recentOn && doc.loadError.isNone then
            Ideil.Project.Tree.addRecent st.recent (Path.absOf path cwd) else pure st.recent
        let st := { st with recent }
        -- F1b (QA4-01): a binary file got no tab; keep `openDoc`'s message
        -- round 4 C3: an SVG is text here; no preview
        let extra := if path.toString.toLower.endsWith ".svg" && doc.loadError.isNone then
          (if extra.isEmpty then "SVG preview is not supported" else s!"{extra}; SVG preview is not supported") else extra
        pure (if extra.isEmpty || State.isBinaryLoad doc then st else st.withMessage extra)
    let st := match goto with
      | some p => (st.setBuf (st.buf.setCursor p)).setAnchor none
      | none => st
    let st := st.takeSessionScroll (Path.absOf path cwd).toString  -- round 4 W2: a restored tab's scroll
    let st := st.takeSessionGroup (Path.absOf path cwd).toString  -- F-3 (QA8-317): its editor group
    -- F-3 (QA8-313): opened by a single press on its Explorer row: the focus stays in the tree
    let st := if st.treeFocusFor == some (Path.absOf path cwd) then { st with focus := .sidebar, treeFocusFor := none }
      else { st with treeFocusFor := none }
    let st := st.ensureVisible
    sh := { sh with st, needFrame := true }
    hooks.onDocSwitched sh.st
    if sh.st.title != before then pf.setTitle sh.st.title
  | .docSwitched => hooks.onDocSwitched sh.st
  | .checkDisk all force => sh ← checkDisk hooks sh all force
  | .openUrl url => openUrl url  -- round 4 C2: a Markdown preview's http(s)/mailto link
  | .quit =>  -- round 5 B8: the terminal's viewer window and the site server go with the editor
    Ideil.Project.Viewer.stop
    Ideil.Project.Serve.stopAll
    sh := { sh with quit := true }
  | .redraw => sh := { sh with prev := none }
  | .docChanged => sh := { sh with changed := true }
  | .restartEngine => hooks.onRestart sh.st
  | .build => hooks.onBuild sh.st
  | .blueprint op => hooks.onBlueprint sh.st op  -- round 4 B1
  | .setClipboard t => pf.setClipboard t
  | .setTitle t => pf.setTitle t
  | .requestPaste => pure ()
  | .io job => sh ← runJob pf sh job
  return sh

/-- Run the reducer's commands in order; stops at `.quit`. `requestPaste` reads the
platform clipboard and feeds it back through `update` as a bracketed paste. -/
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
