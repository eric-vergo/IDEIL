/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Document
import Ideil.Project.Recovery
import Ideil.Rt.TestHooks
import Ideil.Rt.SharedRuntime
import Ideil.UI.App.Shell
import Ideil.UI.RunDisk
import Ideil.UI.FileTree
import Ideil.UI.App.ImageStore
import Ideil.UI.ImageManifest

/-!
# Shell file work

What the shell does with files outside the reducer: the crash-recovery copies
(`syncRecovery`, `clearRecovery`, `dropRecoveryOf`; where they live is `Ideil.Project.Recovery`),
the bytes a save writes (`diskText`, `docDiskText`), the message for a file being opened
(`openMessage`), the image probe that fills in an image tab from a task (`readImage`,
`probeImage`, `syncImageProbes`) and the check of its file on disk (`pollImages`), the check of
the open tabs against their files on disk (`checkDisk`),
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
never lands after the removal of its copy. A quit waits for it too.

Every write reads its copy back and records how it ended (`copyOutcomes`, `copyReports`). A quit
that keeps the unsaved buffers skips the question only for the tabs whose current text is in such
a copy; it asks about every other unsaved tab (`uncopied`, `quitKeeping`). A failed write is said
once on the message line and makes `State.backupsOn` false until a write succeeds
(`noteCopyResults`); a tab that can have no copy is named once (`warnUncopiable`). -/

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

/-- How one copy write ended. -/
inductive CopyResult where
  /-- Written durably and read back the same (`Recovery.writeChecked`). -/
  | written
  /-- Not written: the text is over `Backup.maxTextBytes` bytes. -/
  | tooLarge
  /-- The write or its read-back failed, for the reason given (the folder cannot be written, the
  disk is full). -/
  | failed (why : String)
deriving BEq, Inhabited, Repr

/-- The reason for a result other than `written`, as a message says it. -/
def CopyResult.why : CopyResult → String
  | .written => ""
  | .tooLarge => s!"larger than a recovery copy can hold ({Backup.maxTextBytes / 1048576} MiB)"
  | .failed why => why

/-- How the last finished write of each copy ended, by the copy's path: what it was written from
(`WantedCopy.sig`) and the result. Set by the writing tasks; the quit reads it (`uncopied`). -/
initialize copyOutcomes : IO.Ref (Std.HashMap String (UInt64 × CopyResult)) ← IO.mkRef {}

/-- The results of the copy writes that ended since the shell last looked (`noteCopyResults`):
the tab's name (`""`: the scratchpad's input) and the result, in the order the writes ended. -/
initialize copyReports : IO.Ref (Array (String × CopyResult)) ← IO.mkRef #[]

/-- Write the copy `w` (of the tab named `name`, `""` for none) in a task, after the writes before
it, and record how it ended (`copyOutcomes` by the copy's path, `copyReports` by `name`): written
and read back (`Recovery.writeChecked`), a text over `Backup.maxTextBytes` bytes not written, or
the failure. -/
def writeCopyLater (w : WantedCopy) (name : String := "") : IO Unit := do
  -- the task holds only the text it writes (what it holds is made shareable between threads when
  -- the task starts, a pass over all of it), and serializes it itself (`lazyPure`)
  let (p, head, src, sig) := (w.path, w.head, w.src, w.sig)
  let act : IO Unit := do
    let r ← try
        let text ← match src with
          | .buffer buf crlf nl =>
            IO.lazyPure fun _ => Document.fromLf crlf (Document.serialize buf nl)
          | .text t => pure t
        if text.utf8ByteSize > Backup.maxTextBytes then pure CopyResult.tooLarge else
        let time ← Ideil.Project.Recovery.nowSeconds
        Ideil.Project.Recovery.writeChecked p ({ head with text, time }).encode.toUTF8
        pure .written
      catch e => pure (.failed (toString e))
    copyOutcomes.modify (·.insert p.toString (sig, r))
    copyReports.modify (·.push (name, r))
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

/-- How many folders up from an image `imageVerdict` looks for a `manifest.json`. -/
def manifestLevels : Nat := 8

/-- The folders `imageVerdict` reads a `manifest.json` in, nearest first, each with the image's
path relative to it, for the image whose real path has the components `img` (`realPath`: no
symbolic link in it) in the workspace whose real path has the components `root` (empty: none
open): when the image lies in the workspace, its folder and those above it up to the
workspace's top; otherwise its folder and the `manifestLevels` above it. Every folder named is a
prefix of the image's real path, so no link leads the lookup anywhere else. -/
def manifestFolders (img root : List String) : Array (String × String) := Id.run do
  let inside := !root.isEmpty && root.length < img.length && img.take root.length == root
  let most := if inside then img.length - root.length else manifestLevels + 1
  let mut out := #[]
  for up in [1:(min most (manifestLevels + 1)) + 1] do
    if up > img.length then break
    out := out.push ("/" ++ "/".intercalate (img.take (img.length - up)),
      "/".intercalate (img.drop (img.length - up)))
  return out

/-- The source record `src` of the image `path`, whose bytes as read hash to `sha`, with the
verdict of the first `manifest.json` found (`ImageSource.manifestVerdict`): looked for in the
folders `manifestFolders` names for the image's real path and the workspace folder `root`'s real
path. Nothing outside the workspace is read for an image inside it: when the image's path is
inside `root` but its real path is not (a link leads out), no manifest is read at all and the
verdict is `notLooked`; a path that cannot be resolved reads nothing. A manifest is read only as
a regular file (no symbolic link) of at most 16 MiB. `live` is asked before each folder: once it
says `false` (the tab closed) the lookup stops and `src` comes back as it is.
`Ideil.Rt.IO` only; run in a task (`probeImage`). -/
def imageVerdict (path : System.FilePath) (src : ImageSource) (sha : String)
    (live : IO Bool := pure true) (root : String := "") : IO ImageSource := do
  let cwd ← IO.currentDir
  let abs := if path.isAbsolute then path else cwd / path
  let comps (p : System.FilePath) := p.components.filter (!·.isEmpty)
  -- (the test build's `trustHole` named `image` reads by the lexical path, with no bound at the
  -- folder's top: the detector of the `hostile` flow)
  let hole ← Ideil.Rt.TestHooks.holeOpen "image"
  let folders ← if hole then pure (manifestFolders (comps abs) []) else do
    let some img ← Ideil.Project.ConfigDir.realPath? abs.toString | return src
    let rootReal ← if root.isEmpty then pure none
      else Ideil.Project.ConfigDir.realPath? root
    let rootComps := (rootReal.map fun r => comps r).getD []
    let lexRoot := comps root
    let lexInside := !lexRoot.isEmpty && lexRoot.length < (comps abs).length &&
      (comps abs).take lexRoot.length == lexRoot
    let inside := !rootComps.isEmpty && rootComps.length < (comps img).length &&
      (comps img).take rootComps.length == rootComps
    if lexInside && !inside then return { src with verdict := .notLooked }
    pure (manifestFolders (comps img) (if inside then rootComps else []))
  for (dir, rel) in folders do
    unless ← live do return src
    match ← Ideil.Rt.IO.readControl (System.FilePath.mk dir / "manifest.json")
        (16 * 1024 * 1024) with
    | .ok m => return { src with verdict := ImageSource.manifestVerdict m rel sha src }
    | _ => pure ()
  return src

/-- PILean's address of a figure's page below a site's root (its adapters' `pageSlug`): the
declaration's name when it has only ASCII letters, digits, `.`, `_` and `-` (a leading `.` made
`_`), else that name with every other character `_`, cut to 100 characters, then `-` and the
first 12 digits of the name's SHA-256. -/
def figurePageSlug (decl : String) : String :=
  let clean := String.ofList (decl.toList.map fun c =>
    if c.toNat < 128 && (c.isAlphanum || c == '.' || c == '_' || c == '-') then c else '_')
  let cut := (clean.take 100).toString
  let cut := if cut.startsWith "." then "_" ++ (cut.drop 1).toString else cut
  if cut == decl then cut else s!"{cut}-{(Ideil.Rt.sha256Bytes decl.toUTF8).take 12}"

/-- The page of the figure `decl` on the built blueprint site in `site` (`Figures/<slug>/`,
relative to it), when that site has it as a regular file (`Ideil.Rt.IO.readControl` of its
first bytes, never the whole page: a link or a folder is no page). -/
def figurePage? (site : String) (decl : String) : IO (Option String) := do
  if site.isEmpty then return none
  let rel := s!"Figures/{figurePageSlug decl}/index.html"
  match ← Ideil.Rt.IO.readControl (System.FilePath.mk site / rel) 64 (truncate := true) with
  | .ok _ => return some rel
  | _ => return none

/-- What a probe read: the tab's information and the bytes (`ImageStore`). -/
structure ImageRead where
  /-- The header's information, the hash and the source record with its verdict. -/
  info : ImageInfo
  /-- The file's bytes, as hashed. -/
  bytes : ByteArray

/-- An image file read once, whole (at most `ImageSource.maxInput` bytes, by
`Ideil.Rt.IO.readUser`, so a FIFO, a device, a directory, a link loop or a huge file answers at
once): its header (`Image.probe?` over the first `Image.probeBytes`), its size, the SHA-256 of
those bytes, its source record with the manifest's verdict about those bytes (`imageVerdict`),
the page of the figure on the workspace's built blueprint site `site` when it has one
(`figurePage?`), and the bytes themselves; or the sentence that says why no picture is shown
("x.png is not a
readable image", "x.png is not a regular file …", "x.png is too large to show …": a header over
`Image.withinBudget` is refused before anything is decoded). `live` stops the manifest lookup
when the tab is gone. Run in a task (`startImageProbe`), never on the main loop.
`Ideil.Rt.IO` only. -/
def readImage (path : System.FilePath) (live : IO Bool := pure true) (root : String := "")
    (site : String := "") : IO (Except String ImageRead) := do
  let name := path.fileName.getD path.toString
  match ← Ideil.Rt.IO.readUser path ImageSource.maxInput with
  | .absent => return .error s!"{name} does not exist"
  | .refused r => return .error s!"{name} {r.text}"
  | .ok bytes st =>
    let head := bytes.extract 0 Image.probeBytes
    let some (w, h, format) := Image.probe? head
      | return .error s!"{name} is not a readable image"
    if !Image.withinBudget w h then
      return .error s!"{name} is too large to show ({w}×{h} pixels; at most \
        {Image.maxSide} on a side and {Image.maxPixels / 1048576} Mpx in all)"
    let sha := Ideil.Rt.sha256Bytes bytes
    let source ← match ImageSource.read? head with
      | some src =>
        let src ← imageVerdict path src sha live root
        pure (some { src with figurePage := ← figurePage? site src.decl })
      | none => pure none
    return .ok { info := { w, h, format, bytes := st.size, source, sha }, bytes }

/-- `readImage` without the bytes: what an image tab shows of the file `path`. -/
def probeImage (path : System.FilePath) (live : IO Bool := pure true) (root : String := "") :
    IO (Except String ImageInfo) :=
  return (← readImage path live root).map (·.info)

/-- The image probes started and not yet answered, by probe number, each with the flag its task
reads (`false`: the tab is gone, the task stops and its answer is dropped). -/
initialize imageProbes : IO.Ref (Array (Nat × IO.Ref Bool)) ← IO.mkRef #[]

/-- The last probe number handed out (`nextImageProbe`). -/
initialize imageProbeLast : IO.Ref Nat ← IO.mkRef 0

/-- A new probe number for an image tab that is still being checked (`ImageInfo.checking`). -/
def nextImageProbe : IO Nat := imageProbeLast.modifyGet fun n => (n + 1, n + 1)

/-- The image tabs of `st` (both editor groups) that wait for their probe: number and path. -/
def checkingImages (st : State) : Array (Nat × System.FilePath) :=
  st.allDocs.filterMap fun d => match d.kind with
    | .image i => i.checking.map (·, d.doc.path)
    | _ => none

/-- How a file looked on disk when its image was last read: its size and modification time in
nanoseconds (`0, 0`: no such file). -/
def imageStampOf (path : System.FilePath) : IO (Nat × Nat) := do
  try
    let st ← Ideil.Rt.IO.stat path
    return (st.size, st.mtimeSec * 1000000000 + st.mtimeNsec)
  catch _ => return (0, 0)

/-- The stamp (`imageStampOf`) of each image file as its last probe read it, by path. -/
initialize imageStamps : IO.Ref (Array (String × Nat × Nat)) ← IO.mkRef #[]

/-- Start the probe `id` of the image `path` in a task (`readImage`); its answer is
`AppMsg.imageProbed`. In the GUI the bytes go to `ImageStore` under the tab's key, so the picture
drawn is the bytes the answer is about. The file's stamp is recorded first (`imageStamps`), so a
change during or after the read is seen by `pollImages`. -/
def startImageProbe (sh : Shell) (id : Nat) (path : System.FilePath) : IO Shell := do
  let flag ← IO.mkRef true
  imageProbes.modify (·.push (id, flag))
  let gui := sh.st.isGui
  let t ← IO.asTask (prio := .dedicated) do
    let stamp ← imageStampOf path
    imageStamps.modify fun a => (a.filter (·.1 != path.toString)).push (path.toString, stamp)
    let r ← readImage path flag.get sh.st.tree.root.toString
      (if sh.st.blueprint.outExists then sh.st.blueprint.outDir else "")
    if gui then
      if let .ok rd := r then
        if let some k := rd.info.textureKey then ImageStore.put k id rd.bytes
    return Event.app (match r with
      | .ok rd => .imageProbed id path (some rd.info) ""
      | .error why => .imageProbed id path none why)
  return { sh with jobs := sh.jobs.push t }

/-- How often the open image tabs' files are compared with their stamps (`pollImages`), in
milliseconds: `RunDisk.pollMs`, as for text files. -/
def imagePollMs : Nat := 2000

/-- When `pollImages` last started a comparison (monotonic milliseconds). -/
initialize imagePollLast : IO.Ref Nat ← IO.mkRef 0

/-- The image tabs of `st` that show a file's answer (both groups): their paths. -/
def shownImages (st : State) : Array System.FilePath :=
  st.allDocs.filterMap fun d => match d.kind with
    | .image i => if i.checking.isNone then some d.doc.path else none
    | _ => none

/-- Every `imagePollMs`, compare the shown image tabs' files with the stamps their probes
recorded, in a task (`stat` only: nothing is read); a file whose size or modification time
changed (or that vanished or appeared) gets a new probe number, and the answer
`AppMsg.imagesChanged` makes its tab wait for that probe: the picture, the source line and the
verdict go until the file is read again. Linear in the number of image tabs. -/
def pollImages (sh : Shell) : IO Shell := do
  let paths := shownImages sh.st
  if paths.isEmpty then return sh
  let now ← IO.monoMsNow
  if now < (← imagePollLast.get) + imagePollMs then return sh
  imagePollLast.set now
  let t ← IO.asTask (prio := .dedicated) do
    let stamps ← imageStamps.get
    let mut changed : Array (System.FilePath × Nat) := #[]
    for p in paths do
      let some (_, was) := stamps.find? (·.1 == p.toString) | continue
      if (← imageStampOf p) != was then changed := changed.push (p, ← nextImageProbe)
    return Event.app (.imagesChanged changed)
  return { sh with jobs := sh.jobs.push t }

/-- Keep the image probes in step with the tabs, once a tick: a tab that waits for a probe not
started yet (opened by a command, the command line, the session or a changed file) gets one
(`startImageProbe`); a probe whose tab is gone is told to stop and forgotten (its answer, if any,
is dropped by `State.imageProbedMsg`); the image bytes and stamps no tab or probe names any more
are dropped; the shown tabs' files are compared with their stamps (`pollImages`). The work is
linear in the number of tabs. -/
def syncImageProbes (sh : Shell) : IO Shell := do
  let running ← imageProbes.get
  let waiting := checkingImages sh.st
  let keys := sh.st.allDocs.filterMap fun d => match d.kind with
    | .image i => i.textureKey
    | _ => none
  ImageStore.retain keys (running.map (·.1))
  let paths := sh.st.allDocs.filterMap fun d =>
    if d.kind.isImage then some d.doc.path.toString else none
  if !(← imageStamps.get).isEmpty then imageStamps.modify (·.filter (paths.contains ·.1))
  let sh ← pollImages sh
  if waiting.isEmpty && running.isEmpty then return sh
  let mut sh := sh
  for (id, flag) in running do
    unless waiting.any (·.1 == id) do flag.set false
  imageProbes.set (running.filter fun (id, _) => waiting.any (·.1 == id))
  for (id, p) in waiting do
    unless running.any (·.1 == id) do sh ← startImageProbe sh id p
  return sh

/-- Open `url` with the system's handler (`/usr/bin/open` on macOS, `xdg-open`
elsewhere) through `Ideil.Rt.IO`; the child is reaped by a task. In the test build the
`openUrl` hook names another program (`Ideil.Rt.TestHooks`). -/
def openUrl (url : String) : IO Unit := do
  try
    let system := if System.Platform.isOSX then "/usr/bin/open" else "xdg-open"
    let cmd := ((← Ideil.Rt.TestHooks.get .openUrl).filter (!·.isEmpty)).getD system
    let c ← Ideil.Rt.IO.spawnUngated { cmd, args := #[url], stdout := .null, stderr := .null }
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

/-- An unsaved tab that gets no recovery copy, or whose copy is not current: its tab's name, why,
and the copy's path when it has one (an older copy may be there). -/
structure Uncopied where
  /-- The tab's name. -/
  name : String
  /-- Why it has no current copy, as a message says it. -/
  why : String
  /-- Where its copy is kept (`none`: it has no copy's name). -/
  copy : Option System.FilePath := none
deriving Inhabited, Repr

/-- What the unsaved buffers need (`copyPlan`): the copies that should exist now, each with the
name of its tab (`""` for the scratchpad's input line), and the unsaved tabs that can have none. -/
structure CopyPlan where
  /-- The copies, with their tab's name. -/
  wanted : Array (WantedCopy × String) := #[]
  /-- The unsaved tabs that get no copy. -/
  skipped : Array Uncopied := #[]

/-- `plan` with the unsaved tab `u` among those that get no copy. -/
def CopyPlan.skip (plan : CopyPlan) (u : Uncopied) : CopyPlan :=
  { plan with skipped := plan.skipped.push u }

/-- Whether tab `d` holds unsaved changes the quit must keep or ask about: modified and writable,
and not a File ▸ New File tab still empty (it holds nothing to keep). -/
def unsavedDoc (d : EditorDoc) : Bool :=
  d.doc.dirty && !d.readOnly && !(d.isUntitled && d.buf.lines == #[""])

/-- The copies the unsaved buffers of `st` should have now (module doc), and the unsaved tabs that
get none: every unsaved text tab of both editor groups that was loaded (a file's by its path, an
untitled one's by its name) whose path or name can name a copy, and the scratchpad's input line
when it is not empty and not code a page put there (`ScratchState.fromPage`). Without a recovery
directory nothing is wanted and nothing listed. -/
def copyPlan (st : State) : IO CopyPlan := do
  let some dir ← Ideil.Project.Recovery.dir | return {}
  let root ← copyRoot st
  let mut out : CopyPlan := {}
  let groups : Array (Nat × Array EditorDoc) :=
    #[(if st.isSplit then st.activeGroup else 0, st.docs)] ++
      ((st.other?.map fun g => #[(1 - st.activeGroup, g.docs)]).getD #[])
  for (group, docs) in groups do
    for h : index in [0:docs.size] do
      let d := docs[index]
      unless unsavedDoc d do continue
      let name := d.tabName
      if d.kind != .text then
        out := out.skip { name, why := "it is not a text tab" }
        continue
      if d.doc.loadError.isSome then
        out := out.skip { name, why := "the file could not be read, so its tab cannot be saved" }
        continue
      let c := d.buf.cur
      let src := CopySource.buffer d.buf d.doc.crlf d.doc.finalNewline
      let sig := hash (d.editGen, group, index, root, d.doc.path.toString)
      let head : Backup := { kind := .file, root, group, index, line := c.line, col := c.col }
      if d.isUntitled then
        let tab := d.doc.path.toString
        if !Backup.goodTabName tab then
          out := out.skip { name, why := "its name cannot name a recovery copy" }
          continue
        let w : WantedCopy := { path := dir / Ideil.Project.Recovery.untitledName root tab,
                                head := { head with kind := .untitled, path := tab }, src, sig }
        out := { out with wanted := out.wanted.push (w, name) }
      else
        let path := (Path.normPath (st.absPath d.doc.path)).toString
        let some p ← Ideil.Project.Recovery.path? d.doc.path | continue
        unless Backup.goodAbsPath path do
          out := out.skip { name, why := Backup.pathTrouble path, copy := some p }
          continue
        let w : WantedCopy :=
          { path := p, head := { head with path, mtime := d.doc.mtime }, src, sig }
        out := { out with wanted := out.wanted.push (w, name) }
  -- code a page's link put there (not edited since) is not the user's text: no copy keeps it
  let input := if st.scratch.fromPage then "" else st.scratch.input
  unless input.isEmpty do
    let w : WantedCopy := { path := dir / Ideil.Project.Recovery.scratchName root,
                            head := { kind := .scratch, root }, src := .text input,
                            sig := hash (input, root) }
    out := { out with wanted := out.wanted.push (w, "") }
  return out

/-- The copies the unsaved buffers of `st` should have now (`copyPlan`). -/
def wantedCopies (st : State) : IO (Array WantedCopy) := do
  return (← copyPlan st).wanted.map (·.1)

/-- Whether the last finished write of `w`'s copy wrote what `w` holds now and read it back. -/
def copyCurrent (outs : Std.HashMap String (UInt64 × CopyResult)) (w : WantedCopy) : Bool :=
  outs[w.path.toString]? == some (w.sig, .written)

/-- The unsaved tabs of `st` whose current text is in no copy written durably and read back
(`copyOutcomes`), with why: the tabs that can have no copy (`copyPlan`), and those whose last copy
write failed, was refused or wrote an older text; the Scratchpad's input too, by
`State.scratchInputName`, when its copy is not current (a page's code has none and is not named).
Call it after the writes were waited for (`keepCopies`). -/
def uncopied (st : State) : IO (Array Uncopied) := do
  let plan ← copyPlan st
  let outs ← copyOutcomes.get
  let mut out := plan.skipped
  for (w, name) in plan.wanted do
    if copyCurrent outs w then continue
    let why := match outs[w.path.toString]? with
      | some (_, .written) | none => "no copy of its current text was written"
      | some (_, r) => r.why
    let name := if w.head.kind == .scratch then State.scratchInputName else name
    out := out.push { name, why, copy := some w.path }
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
    copyOutcomes.modify (·.erase p.toString)
  return { sh with recoverWritten := kept,
                   recoverSigs := sh.recoverSigs.filter fun (p, _) => kept.contains p }

/-- The message line's words for an unsaved tab that has no recovery copy. -/
def copyWarning (u : Uncopied) : String :=
  s!"No recovery copy of {u.name}: {u.why}; a quit asks before discarding its changes"

/-- Say once on the message line, for each unsaved tab of `skipped` not named before
(`Shell.copyWarned`), that it gets no recovery copy and why (`copyWarning`). -/
def warnUncopiable (sh : Shell) (skipped : Array Uncopied) : Shell := Id.run do
  let mut sh := sh
  for u in skipped do
    if sh.copyWarned.contains u.name then continue
    sh := { sh with copyWarned := sh.copyWarned.push u.name, needFrame := true,
                    st := sh.st.withMessage (copyWarning u) }
  return sh

/-- Take the results of the copy writes that ended since the last look (`copyReports`).
`State.backupsOn` follows them: after a failed write copies cannot be written now, so a quit asks;
after a written one they can again. The first failure is said once on the message line (once more
after a write succeeded in between), and a buffer too large for a copy is named once
(`warnUncopiable`). -/
def noteCopyResults (sh : Shell) : IO Shell := do
  let reps ← copyReports.modifyGet fun r => (r, #[])
  if reps.isEmpty then return sh
  let mut sh := sh
  for (name, r) in reps do
    match r with
    | .written =>
      sh := { sh with st := { sh.st with backupsOn := true },
                      copyWarned := sh.copyWarned.filter (· != "") }
    | .failed why =>
      sh := { sh with st := { sh.st with backupsOn := false } }
      unless sh.copyWarned.contains "" do
        let why := (why.splitOn "\n").headD why
        sh := { sh with copyWarned := sh.copyWarned.push "", needFrame := true,
                        st := sh.st.withMessage s!"Recovery copies cannot be written ({why}); \
                          a quit asks before discarding unsaved changes" }
    | .tooLarge =>
      unless name.isEmpty do sh := warnUncopiable sh #[{ name, why := r.why }]
  return sh

/-- When due (`force`: now), write the recovery copy of every unsaved buffer (`wantedCopies`)
whose source changed since its last copy, by tasks (`writeCopyLater`; both shells; covers SIGKILL
and a power cut, which no signal handler sees), and remove the copies nothing wants any more
(`clearRecovery`). -/
def syncRecovery (sh : Shell) (now : Nat) (force : Bool := false) : IO Shell := do
  let some due := sh.recoverDue | return sh
  if now < due && !force then return sh
  let mut sh := { sh with recoverDue := none, recoverSince := none }
  if ← recoveryOff then return sh
  let plan ← copyPlan sh.st
  sh := warnUncopiable sh plan.skipped
  let outs ← copyOutcomes.get
  for (w, name) in plan.wanted do
    -- a write of this source already handed on is not repeated, unless it ended without a copy
    let failed := match outs[w.path.toString]? with
      | some (sig, r) => sig == w.sig && r != .written
      | none => false
    if sh.recoverSigs.contains (w.path, w.sig) && !failed then continue
    try
      writeCopyLater w name
      sh := { sh with recoverSigs := (sh.recoverSigs.filter (·.1 != w.path)).push (w.path, w.sig),
                      recoverWritten :=
                        if sh.recoverWritten.contains w.path then sh.recoverWritten
                        else sh.recoverWritten.push w.path }
    catch _ => pure ()
  clearRecovery sh

/-- Before a quit that keeps the unsaved buffers (a quit signal, or `State.quitKeeps`): every
unsaved buffer's copy written now and on the disk before the process ends, the results noted
(`noteCopyResults`). -/
def keepCopies (sh : Shell) : IO Shell := do
  let sh ← syncRecovery { sh with recoverDue := some 0 } 0 (force := true)
  waitRecoveryWrites
  noteCopyResults sh

/-- The quit that keeps the unsaved buffers (`State.quitKeeps`, not a signal's): every copy
written first (`keepCopies`). When an unsaved tab's current text is then in no copy written and
read back (`uncopied`), the quit does not happen the first time: the result is the shell with the
quit dialog naming those tabs (`State.uncopiedQuit`) and `false`. Asked once
(`State.quitUncopiedAsked`), the quit goes on: the older copies of those tabs are removed (their
changes are discarded, as the dialog said) and the result is `true`. -/
def quitKeeping (sh : Shell) : IO (Shell × Bool) := do
  let sh ← keepCopies sh
  let missing ← uncopied sh.st
  if missing.isEmpty then return (sh, true)
  if !sh.st.quitUncopiedAsked then
    let st := sh.st.uncopiedQuit (missing.map fun u => (u.name, u.why))
    return ({ sh with st, needFrame := true }, false)
  for u in missing do
    if let some p := u.copy then
      try Ideil.Rt.IO.remove p catch _ => pure ()
  return (sh, true)

/-- Schedule the copies after a change of an unsaved buffer at `now` (ms): `recoveryMs` after it,
at most `recoveryMaxMs` after the first change not copied yet. -/
def scheduleRecovery (sh : Shell) (now : Nat) : Shell :=
  let since := sh.recoverSince.getD now
  { sh with recoverSince := some since,
            recoverDue := some (min (now + sh.recoveryMs) (since + sh.recoveryMaxMs)) }

/-- Compare the open tabs (`all`) or the active one with their files on disk
(`RunDisk.decide`): reload unmodified tabs whose file changed, show the notice once for a
modified one, keep the text of a tab whose file is gone as unsaved changes; `force` reloads the
active tab even when modified (Revert File). A reloaded active tab is sent to the engine at
once (so an audit that follows sees the new text); a reloaded tab that is not shown has a new
text generation, so its check mark says "changed since its last check" until it is shown. A
file that changed and can no longer be read leaves its tab with its text as unsaved changes
(`RunDisk.failedDoc`) at a new generation, with the reason said once (`RunDisk.failedText`), so no
mark of the text before stays. -/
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
    let now ← try Ideil.Rt.IO.observe d.doc.path catch _ => pure .absent
    match RunDisk.decide d now (force && i == st.active && pass == 0) with
    | .keep => pure ()
    | .notice =>
      notices := notices.push (RunDisk.noticeText d)
      let t := match now with | .file id | .other id => some id.mtime | .absent => none
      st := { st with docs := st.docs.set! i { d with diskNoticed := t } }
    | .gone =>
      notices := notices.push (RunDisk.goneText d)
      st := { st with docs := st.docs.set! i (RunDisk.goneDoc d) }
    | .reload =>
      -- a read that fails keeps the tab's text, says why once, and makes the next save ask; the
      -- text is a new version (`EditorDoc.withText`), so no mark of the file's text stays on it
      let failed (why : String) : Array String × State :=
        (notices.push (RunDisk.failedText d why),
          { st with docs := st.docs.set! i ((RunDisk.failedDoc d now why).withText d.buf) })
      try
        let (doc, buf) ← Document.load d.doc.path
        match doc.loadError with
        | none =>
          st := { st with docs := st.docs.set! i (RunDisk.reloadDoc d doc buf) }
          reloaded := reloaded.push d.tabName
          if i == st.active && pass == 0 then changedActive := true
        | some why => (notices, st) := failed why
      catch e => (notices, st) := failed (toString e)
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
