/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Document
import Ideil.Project.Recovery
import Ideil.Rt.TestHooks
import Ideil.UI.App.Shell
import Ideil.UI.RunDisk

/-!
# Shell file work

What the shell does with files outside the reducer: the crash-recovery copies
(`syncRecovery`, `clearRecovery`, `dropRecoveryOf`; where they live is `Ideil.Project.Recovery`),
the bytes a save writes (`diskText`,
`docDiskText`), the message and image probe for a file being opened (`openMessage`,
`probeImage`), the check of the open tabs against their files on disk (`checkDisk`),
`sameOpenFile` (a tab that holds the same file under another spelling), and `openUrl`, which
hands a URL to the system's handler.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

/-! ### Recovery copies, written by a task

Every unsaved buffer has a recovery copy (`Ideil.Project.Recovery`; the format is
`Ideil.UI.Backup`): a file's tab, a File ▸ New File tab never saved, the scratchpad's input line
(`wantedCopies`). The copies are written `recoveryMs` (1 s) after the last change of an unsaved
buffer, and at most `recoveryMaxMs` (3 s) after the first change not copied yet while changes keep
coming; a copy is written again only when what it is written from changed (`WantedCopy.sig`).

The writes never run on the main thread: each is a task (`writeCopyLater`) that serializes the
buffer and writes the copy durably (`Recovery.write`: a temporary name, flushed to the disk, renamed
into place). The writes form one chain (`recoveryWrites`): each starts when the one before it
ended, so copies land in the order they were made, and every removal of a copy, and the read of
File ▸ Restore from Recovery Copy, waits for the chain first (`waitRecoveryWrites`), so a write
never lands after the removal of its copy. A quit waits for it too. -/

/-- The bytes a save of tab `d` would write. -/
def docDiskText (d : EditorDoc) : String :=
  Document.fromLf d.doc.crlf (Document.serialize d.buf d.doc.finalNewline)

/-- Above this many lines a tab's text for the terminal's crash handler is serialized in a task,
not in the frame. -/
def recoveryTaskLines : Nat := 10000

/-- The last recovery-copy write still running in a task, if any (the chain's end). -/
initialize recoveryWrites : IO.Ref (Option (Task (Except IO.Error Unit))) ← IO.mkRef none

/-- Wait until every recovery copy handed to a task is written. -/
def waitRecoveryWrites : IO Unit := do
  if let some t ← recoveryWrites.get then
    discard <| IO.wait t
    recoveryWrites.set none

/-- What a copy's text comes from: a tab's buffer (serialized by the writing task) or a text. -/
inductive CopySource where
  /-- A tab's lines, its line endings and final newline. -/
  | buffer (buf : Buffer) (crlf finalNewline : Bool)
  /-- A text (the scratchpad's input). -/
  | text (t : String)

/-- A copy that should exist now: where it is kept, its header (the text comes from `src`), and
what it is written from (`sig`: the tab's text version and place, or the input's hash). -/
structure WantedCopy where
  /-- Where the copy is kept. -/
  path : System.FilePath
  /-- The header (`Backup.text` empty). -/
  head : Backup
  /-- The text's source. -/
  src : CopySource
  /-- What the copy is written from. -/
  sig : UInt64

/-- Write the copy `w` in a task, after the writes before it (a text over `Backup.maxTextBytes`
bytes is not written). -/
def writeCopyLater (w : WantedCopy) : IO Unit := do
  -- the task holds only the text it writes (what it holds is made shareable between threads when
  -- the task starts, a pass over all of it), and serializes it itself (`lazyPure`)
  let (p, head, src) := (w.path, w.head, w.src)
  let act : IO Unit := do
    try
      let text ← match src with
        | .buffer buf crlf nl =>
          IO.lazyPure fun _ => Document.fromLf crlf (Document.serialize buf nl)
        | .text t => pure t
      if text.utf8ByteSize ≤ Backup.maxTextBytes then
        let time ← Ideil.Project.Recovery.nowSeconds
        Ideil.Project.Recovery.write p ({ head with text, time }).encode
    catch _ => pure ()
  let t ← match ← recoveryWrites.get with
    | some prev => IO.bindTask prev fun _ => IO.asTask act
    | none => IO.asTask act
  recoveryWrites.set (some t)

/-- Write the recovery copy `p` of tab `d` (its header `head`) in a task (`writeCopyLater`). -/
def writeRecoveryLater (p : System.FilePath) (d : EditorDoc) (head : Backup := { kind := .file }) :
    IO Unit :=
  writeCopyLater { path := p, head, src := .buffer d.buf d.doc.crlf d.doc.finalNewline, sig := 0 }

/-- After `p` was saved: its recovery copy goes, whoever wrote it (this session's, or an earlier
session's that File ▸ Restore from Recovery Copy brought back): the saved file is newer, and a
stale copy would be offered over it next time. -/
def dropRecoveryOf (p : System.FilePath) : IO Unit := do
  let some r ← Ideil.Project.Recovery.path? p | return
  waitRecoveryWrites
  if ← Ideil.Rt.IO.fileExists r then
    try Ideil.Rt.IO.remove r catch _ => pure ()

/-- The bytes a save would write. -/
def diskText (s : State) : String :=
  Document.fromLf s.doc.crlf (Document.serialize s.buf s.doc.finalNewline)

/-- An image file's header (`Image.probe?` over its first `Image.probeBytes`) and its
size on disk; `(none, 0)` when it cannot be read. `Ideil.Rt.IO` only. -/
def probeImage (path : System.FilePath) : IO (Option ImageInfo × Nat) := do
  try
    let size := (← Ideil.Rt.IO.stat path).size
    let head ← Ideil.Rt.IO.withFd (Ideil.Rt.IO.Fd.openRead path) fun f => do
      let mut acc := ByteArray.empty
      for _ in [0:64] do
        if acc.size ≥ Image.probeBytes then break
        let chunk ← f.readSome (Image.probeBytes - acc.size)
        if chunk.isEmpty then break
        acc := acc ++ chunk
      return acc
    return ((Image.probe? head).map fun (w, h, format) => { w, h, format, bytes := size }, size)
  catch _ => return (none, 0)

/-- Open `url` with the system's handler (`/usr/bin/open` on macOS, `xdg-open`
elsewhere) through `Ideil.Rt.IO`; the child is reaped by a task. In the test build the
`openUrl` hook names another program (`Ideil.Rt.TestHooks`). -/
def openUrl (url : String) : IO Unit := do
  try
    let system := if System.Platform.isOSX then "/usr/bin/open" else "xdg-open"
    let cmd := ((← Ideil.Rt.TestHooks.get .openUrl).filter (!·.isEmpty)).getD system
    let c ← Ideil.Rt.IO.spawn { cmd, args := #[url], stdout := .null, stderr := .null }
    discard <| IO.asTask (do discard <| c.wait)
  catch _ => pure ()

/-- Message shown on open: load error, leftover recovery copy (with the copy's path; not one of
`restoring`, the copies a start restores by itself), then `extra`. -/
def openMessage (doc : Document) (extra : String) (restoring : Array String := #[]) :
    IO String := do
  let mut parts : Array String := #[]
  if let some e := doc.loadError then
    parts := parts.push s!"Cannot open {doc.displayName}: {e}. Empty buffer; saving is disabled"
  if let some rp ← Ideil.Project.Recovery.path? doc.path then
    if !restoring.contains rp.toString && (← Ideil.Rt.IO.fileExists rp) then
      let temp ← match rp.parent with
        | some d => Ideil.Project.Recovery.inTemp d
        | none => pure false
      let place := if temp then s!"{rp}, in the temporary folder until a restart" else rp.toString
      parts := parts.push
        ("Recovery copy from a crash: File: Restore from Recovery Copy loads it, a save drops it" ++
          s!" (the copy: {place})")
  unless extra.isEmpty do parts := parts.push extra
  return "; ".intercalate parts.toList

/-- Whether recovery copies are switched off for this run (`IDEIL_RECOVERY=off`: the test
harnesses, which kill apps on the repository's own files). -/
def recoveryOff : IO Bool := return (← IO.getEnv "IDEIL_RECOVERY") == some "off"

/-- The workspace root as a copy's header names it: its canonical spelling (`""`: no folder). -/
def copyRoot (st : State) : IO String := do
  let r := st.tree.root.toString
  if r.isEmpty then return "" else Ideil.Project.ConfigDir.canonical r

/-- The copies the unsaved buffers of `st` should have now (module doc): every unsaved text tab of
both editor groups that is writable and was loaded (a file's by its path, an untitled one's by its
name), and the scratchpad's input line when it is not empty. -/
def wantedCopies (st : State) : IO (Array WantedCopy) := do
  let some dir ← Ideil.Project.Recovery.dir | return #[]
  let root ← copyRoot st
  let mut out := #[]
  let groups : Array (Nat × Array EditorDoc) :=
    #[(if st.isSplit then st.activeGroup else 0, st.docs)] ++
      ((st.other?.map fun g => #[(1 - st.activeGroup, g.docs)]).getD #[])
  for (group, docs) in groups do
    for h : index in [0:docs.size] do
      let d := docs[index]
      unless d.doc.dirty && !d.readOnly && d.kind == .text && d.doc.loadError.isNone do continue
      let c := d.buf.cur
      let src := CopySource.buffer d.buf d.doc.crlf d.doc.finalNewline
      let sig := hash (d.editGen, group, index, root, d.doc.path.toString)
      let head : Backup := { kind := .file, root, group, index, line := c.line, col := c.col }
      if d.isUntitled then
        let name := d.doc.path.toString
        -- an empty new tab holds nothing to keep
        if d.buf.lines == #[""] || !Backup.goodTabName name then continue
        out := out.push { path := dir / Ideil.Project.Recovery.untitledName root name,
                          head := { head with kind := .untitled, path := name }, src, sig }
      else
        let path := (Path.normPath (st.absPath d.doc.path)).toString
        unless Backup.goodAbsPath path do continue
        let some p ← Ideil.Project.Recovery.path? d.doc.path | continue
        out := out.push { path := p, head := { head with path, mtime := d.doc.mtime }, src, sig }
  let input := st.scratch.input
  unless input.isEmpty do
    out := out.push { path := dir / Ideil.Project.Recovery.scratchName root,
                      head := { kind := .scratch, root }, src := .text input,
                      sig := hash (input, root) }
  return out

/-- A fingerprint of the unsaved buffers of `st` (which tabs are unsaved, and the scratchpad's
input): `afterTick` schedules the copies when it changes. -/
def unsavedKey (st : State) : UInt64 :=
  st.allDocs.foldl (init := hash st.scratch.input) fun h d =>
    if d.doc.dirty then mixHash h (hash d.doc.path.toString) else h

/-- Remove the recovery copies this shell owns (it wrote them, or restored them:
`State.restoredCopies`) that no unsaved buffer wants any more (`all`: every one, on a quit that
discards the unsaved buffers). -/
def clearRecovery (sh : Shell) (all : Bool := false) : IO Shell := do
  let restored := sh.st.restoredCopies
  let sh := if restored.isEmpty then sh else
    { sh with st := { sh.st with restoredCopies := #[] },
              recoverWritten := sh.recoverWritten ++
                ((restored.map System.FilePath.mk).filter (!sh.recoverWritten.contains ·)) }
  if sh.recoverWritten.isEmpty then return sh
  let keep ← if all then pure #[] else do pure ((← wantedCopies sh.st).map (·.path))
  let (kept, gone) := sh.recoverWritten.partition keep.contains
  -- a copy a task is still writing is removed once written
  unless gone.isEmpty do waitRecoveryWrites
  for p in gone do
    try Ideil.Rt.IO.remove p catch _ => pure ()
  return { sh with recoverWritten := kept,
                   recoverSigs := sh.recoverSigs.filter fun (p, _) => kept.contains p }

/-- When due (`force`: now), write the recovery copy of every unsaved buffer (`wantedCopies`)
whose source changed since its last copy, by tasks (`writeCopyLater`; both shells; covers SIGKILL
and a power cut, which no signal handler sees), and remove the copies nothing wants any more
(`clearRecovery`). -/
def syncRecovery (sh : Shell) (now : Nat) (force : Bool := false) : IO Shell := do
  let some due := sh.recoverDue | return sh
  if now < due && !force then return sh
  let mut sh := { sh with recoverDue := none, recoverSince := none }
  if ← recoveryOff then return sh
  for w in ← wantedCopies sh.st do
    if sh.recoverSigs.contains (w.path, w.sig) then continue
    try
      writeCopyLater w
      sh := { sh with recoverSigs := (sh.recoverSigs.filter (·.1 != w.path)).push (w.path, w.sig),
                      recoverWritten :=
                        if sh.recoverWritten.contains w.path then sh.recoverWritten
                        else sh.recoverWritten.push w.path }
    catch _ => pure ()
  clearRecovery sh

/-- Schedule the copies after a change of an unsaved buffer at `now` (ms): `recoveryMs` after it,
at most `recoveryMaxMs` after the first change not copied yet. -/
def scheduleRecovery (sh : Shell) (now : Nat) : Shell :=
  let since := sh.recoverSince.getD now
  { sh with recoverSince := some since,
            recoverDue := some (min (now + sh.recoveryMs) (since + sh.recoveryMaxMs)) }

/-- Compare the open tabs (`all`) or the active one with their files on disk
(`RunDisk.decide`): reload unmodified tabs whose file changed, show the notice once for a
modified one; `force` reloads the active tab even when modified (Revert File). A reloaded
active tab is sent to the engine at once (so an audit that follows sees the new text). -/
def checkDisk (hooks : Hooks) (sh : Shell) (all force : Bool) : IO Shell := do
  let mut st := sh.st
  let mut changedActive := false
  let mut notices : Array String := #[]
  let mut reloaded : Array String := #[]
  -- with `all` the other editor group's tabs too (a second pass on the swapped state)
  for pass in [0:(if all && st.isSplit then 2 else 1)] do
   if pass == 1 then st := st.swapped
   for i in [0:st.docs.size] do
    unless all || i == st.active do continue
    let d := st.docs[i]!
    let now ← try Document.mtimeOf d.doc.path catch _ => pure none
    match RunDisk.decide d now (force && i == st.active && pass == 0) with
    | .keep => pure ()
    | .notice =>
      notices := notices.push (RunDisk.noticeText d)
      st := { st with docs := st.docs.set! i { d with diskNoticed := now } }
    | .reload =>
      try
        let (doc, buf) ← Document.load d.doc.path
        if doc.loadError.isNone then
          st := { st with docs := st.docs.set! i (RunDisk.reloadDoc d doc buf) }
          reloaded := reloaded.push d.tabName
          if i == st.active && pass == 0 then changedActive := true
      catch _ => pure ()
   if pass == 1 then st := st.swapped
  if !reloaded.isEmpty then
    st := { (st.setGit fun g => { g with want := true }) with
      message := s!"Reloaded from disk: {", ".intercalate reloaded.toList}" }
  if let some n := notices.back? then st := st.withMessage n
  let now ← IO.monoMsNow
  let sh := { sh with st, needFrame := sh.needFrame || !reloaded.isEmpty || !notices.isEmpty,
                      diskCheckAt := now, diskCheckFor := (st.active, st.doc.path.toString) }
  if changedActive then hooks.onDocChanged sh.st
  return sh

/-- The predicate "tab `d` shows `path`": the normalised spellings agree, or
their real paths do (`/tmp/x` and `/private/tmp/x`; a symlinked folder). The real paths are
computed once here (IO), so the reducer's predicate stays pure. -/
def sameOpenFile (cwd : System.FilePath) (st : State) (path : System.FilePath) :
    IO (EditorDoc → Bool) := do
  let abs := Path.absOf path cwd
  let realOr (p : System.FilePath) : IO System.FilePath := try IO.FS.realPath p catch _ => pure p
  let rp ← realOr abs
  let mut aliases : Array System.FilePath := #[]
  for d in st.allDocs do
    let a := Path.absOf d.doc.path cwd
    if a != abs && (← realOr a) == rp then aliases := aliases.push d.doc.path
  return fun d => Path.absOf d.doc.path cwd == abs || aliases.contains d.doc.path

end Ideil.UI
