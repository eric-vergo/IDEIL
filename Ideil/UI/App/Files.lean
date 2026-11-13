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

/-! ### Recovery copies of large tabs, written by a task

A tab over `recoveryTaskLines` lines takes longer to serialize and write than a frame (about 12 ms
for 500,000 lines, 7 MB), so its copy is written by a task: the copy on disk is the previous one
until the task ends. The writes form one chain (`recoveryWrites`): each starts when the one before
it ended, so copies land in the order they were made, and every removal of a copy, and the read of
File ▸ Restore from Recovery Copy, waits for the chain first (`waitRecoveryWrites`), so a write
never lands after the removal of its copy. A quit waits for it too. -/

/-- The bytes a save of tab `d` would write. -/
def docDiskText (d : EditorDoc) : String :=
  Document.fromLf d.doc.crlf (Document.serialize d.buf d.doc.finalNewline)

/-- Above this many lines a tab's text for the recovery copy and the crash handler is serialized
in a task, not in the frame. -/
def recoveryTaskLines : Nat := 10000

/-- The last recovery-copy write still running in a task, if any (the chain's end). -/
initialize recoveryWrites : IO.Ref (Option (Task (Except IO.Error Unit))) ← IO.mkRef none

/-- Wait until every recovery copy handed to a task is written. -/
def waitRecoveryWrites : IO Unit := do
  if let some t ← recoveryWrites.get then
    discard <| IO.wait t
    recoveryWrites.set none

/-- Write the recovery copy `p` of tab `d` in a task, after the writes before it. -/
def writeRecoveryLater (p : System.FilePath) (d : EditorDoc) : IO Unit := do
  -- the task holds only the text it writes (what it holds is made shareable between threads when
  -- the task starts, a pass over all of it), and serializes it itself (`lazyPure`)
  let (buf, crlf, nl) := (d.buf, d.doc.crlf, d.doc.finalNewline)
  let act : IO Unit := do
    try
      Ideil.Project.Recovery.write p
        (← IO.lazyPure fun _ => Document.fromLf crlf (Document.serialize buf nl))
    catch _ => pure ()
  let t ← match ← recoveryWrites.get with
    | some prev => IO.bindTask prev fun _ => IO.asTask act
    | none => IO.asTask act
  recoveryWrites.set (some t)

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

/-- Message shown on open: load error, leftover recovery copy (with the copy's path), then
`extra`. -/
def openMessage (doc : Document) (extra : String) : IO String := do
  let mut parts : Array String := #[]
  if let some e := doc.loadError then
    parts := parts.push s!"Cannot open {doc.displayName}: {e}. Empty buffer; saving is disabled"
  if let some rp ← Ideil.Project.Recovery.path? doc.path then
    if ← Ideil.Rt.IO.fileExists rp then
      let temp ← match rp.parent with
        | some d => Ideil.Project.Recovery.inTemp d
        | none => pure false
      let place := if temp then s!"{rp}, in the temporary folder until a restart" else rp.toString
      parts := parts.push
        ("Recovery copy from a crash: File: Restore from Recovery Copy loads it, a save drops it" ++
          s!" (the copy: {place})")
  unless extra.isEmpty do parts := parts.push extra
  return "; ".intercalate parts.toList

/-- Remove the recovery files this shell wrote whose tab is clean now (`all`: every
one, on quit). -/
def clearRecovery (sh : Shell) (all : Bool := false) : IO Shell := do
  if sh.recoverWritten.isEmpty then return sh
  let mut dirtyCopies := #[]
  for d in sh.st.allDocs do
    if d.doc.dirty then
      if let some rp ← Ideil.Project.Recovery.path? d.doc.path then
        dirtyCopies := dirtyCopies.push rp
  let (keep, gone) := sh.recoverWritten.partition fun p => dirtyCopies.contains p && !all
  -- a copy a task is still writing is removed once written
  unless gone.isEmpty do waitRecoveryWrites
  for p in gone do
    try Ideil.Rt.IO.remove p catch _ => pure ()
  return { sh with recoverWritten := keep }

/-- When due, write the recovery copy (`Ideil.Project.Recovery`) of every dirty tab with a path
(both shells; covers SIGKILL, which the terminal's signal handler cannot), and drop the ones of
tabs that are clean again. A tab over `recoveryTaskLines` lines gets its copy from a task
(`writeRecoveryLater`). -/
def syncRecovery (sh : Shell) (now : Nat) : IO Shell := do
  let some due := sh.recoverDue | return sh
  if now < due then return sh
  let mut sh := { sh with recoverDue := none }
  if (← IO.getEnv "IDEIL_RECOVERY") == some "off" then return sh
  for d in sh.st.allDocs do  -- both editor groups
    -- never for a read-only tab (library sources under `.lake/`, outside the root)
    unless d.doc.dirty && !d.readOnly && !d.untitled && !d.doc.path.toString.isEmpty &&
      d.doc.loadError.isNone do continue
    let some p ← Ideil.Project.Recovery.path? d.doc.path | continue
    try
      if d.buf.lines.size > recoveryTaskLines then writeRecoveryLater p d
      else Ideil.Project.Recovery.write p (docDiskText d)
      unless sh.recoverWritten.contains p do
        sh :=
          { sh with recoverWritten := sh.recoverWritten.push p }
    catch _ => pure ()
  clearRecovery sh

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
