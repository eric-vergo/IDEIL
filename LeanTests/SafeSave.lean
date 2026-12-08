/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Document
import Ideil.UI.RunDisk
import Ideil.UI.RunDialog
import LeanTests.Support.TempDir
import LeanTests.Support.Check
import Ideil.UI.App.Commands

/-!
# A save never writes over a file it has not seen

The checked write of a user's file (`Ideil.Rt.IO.writeChecked`, through `Document.save`) and the
decision it follows (`Ideil.Core.SaveStep.decide`), on real files in a temporary folder:

1. **A file that appeared**: a document loaded from a missing path, then a file made there by
   another program: the save reports the conflict and the file keeps its text.
2. **The races**: another program (`TestHooks.saveStandIn`) creates the file between the look and
   the create, or while a new file's text waits beside the path, or writes the file between the
   look and the swap of the names: each is a conflict, and that program's text is what the path
   holds; no temporary file is left. A new file's path is free until its text is complete and
   flushed beside it.
3. **The exchange of the names**, as volumes do it: a real exchange with a file written after the
   last look (moved back), an exchange after which the new text's name holds nothing (the save is
   done), one that is not supported (the last look, then a rename), one that fails otherwise (the
   save fails);
   and saves on FAT32 and exFAT disk images attached in the test's own folder.
4. **Replacing a file**: its permission bits kept, a symbolic link kept as a link with its file
   replaced, a file with two names written in place (both names see the text), a read-only file,
   a folder and a dangling link refused, nothing written.
5. **The answer to the question**: Overwrite replaces exactly the file the conflict found, and a
   file changed once more is asked about again; Save As asks before replacing (`Cmd.saveAs`,
   `RunDisk.replaceDialog`, the dialog's `Replace`).
6. **The property**: for every kind of thing at the path and every record, the writer writes
   exactly when the decision says so, and what it writes is the text (sixty cases over the
   kinds and the records).
7. **The other writers** of a user's file make or move it in one step: the Explorer's New File and
   Rename, the theme export onto a free path never replace a file made there meanwhile.
-/

namespace LeanTests.SafeSave

open Ideil.Core Ideil.UI LeanTests.Support

/-- The text of the file at `p`, or `""` when it cannot be read. -/
private def textOf (p : System.FilePath) : IO String := do
  try IO.FS.readFile p catch _ => pure ""

/-- Run `cmd args`; the exit code. -/
private def sh (cmd : String) (args : Array String) : IO UInt32 := do
  return (← IO.Process.output { cmd, args }).exitCode

/-- The permission bits of `p` as `stat -f %Lp` prints them. -/
private def modeOf (p : System.FilePath) : IO String := do
  let o ← IO.Process.output { cmd := "stat", args := #["-f", "%Lp", p.toString] }
  return o.stdout.trimAscii.toString

/-- The temporary names in `d` a write uses for a file's new text beside it (none may be left). -/
private def leftovers (d : System.FilePath) : IO (Array String) := do
  return ((← d.readDir).map (·.fileName)).filter fun n => n.endsWith ".save" || n.endsWith ".tmp"

/-- Save the text `t` into the document `d` (a buffer of its lines). -/
private def saveText (d : Document) (t : String) (r : Recorded := d.recorded) :
    IO Document.SaveResult :=
  d.save (Buffer.ofString t) r

/-- `k` with the stand-in `f` for another program at the writer's steps. -/
private def withStandIn {α} (f : String → System.FilePath → IO Unit) (k : IO α) : IO α := do
  Ideil.Rt.TestHooks.saveStandIn.set (some f)
  try k finally Ideil.Rt.TestHooks.saveStandIn.set none

/-- Whether `r` is a conflict. -/
private def isConflict : Document.SaveResult → Bool
  | .changedOnDisk _ => true
  | _ => false

/-- 1 and 2: a file that appeared, and the races. -/
def appearedChecks (check : Check) : IO Unit := withTempDir fun tmp => do
  -- the reviewer's case: a tab opened on a missing path, a file made there, Save
  let p := tmp / "new.lean"
  let (d, _) ← Document.load p
  IO.FS.writeFile p "external text\n"
  let r ← saveText d "editor text"
  check "save: a file made at a tab's missing path is a conflict, not overwritten"
    (isConflict r && (← textOf p) == "external text\n") (← textOf p)
  -- nothing there: the save creates it, and records the file it wrote
  let q := tmp / "fresh.lean"
  let (d, _) ← Document.load q
  match ← saveText d "one" with
  | .saved d' =>
    let now ← Ideil.Rt.IO.observe q
    let same := match d'.recorded, now with
      | .file st, .file id => st.matches id && st.node.isSome
      | _, _ => false
    check "save: a missing file is created, and the tab records the file it wrote"
      ((← textOf q) == "one\n" && same) ""
  | _ => check "save: a missing file is created" false ""
  -- the race of the create: the file appears between the look and the create
  let p2 := tmp / "race-create.lean"
  let (d, _) ← Document.load p2
  let r ← withStandIn (fun step _ => do
      if step == "found" then IO.FS.writeFile p2 "made meanwhile\n") (saveText d "editor text")
  check "save race: a file created between the look and the create is kept (conflict)"
    (isConflict r && (← textOf p2) == "made meanwhile\n") (← textOf p2)
  -- a new file's text is complete and on the disk beside the path before the path names it:
  -- at the last moment before the name is given, nothing is at the path yet
  let p6 := tmp / "staged.lean"
  let (d, _) ← Document.load p6
  let seen ← IO.mkRef ("", "")
  let r ← withStandIn (fun step _ => do
      if step == "install" then
        let beside ← leftovers tmp
        let staged ← match (beside[0]? : Option String) with
          | some n => textOf (tmp / (n : System.FilePath))
          | none => pure ""
        let now ← Ideil.Rt.IO.observe p6
        seen.set (toString (now matches .absent), staged))
    (saveText d "complete text")
  check "save: a new file is written and flushed beside its path, and the path is free until \
      the text is complete"
    (!isConflict r && (← seen.get) == ("true", "complete text\n") &&
      (← textOf p6) == "complete text\n" && (← leftovers tmp).isEmpty) s!"{← seen.get}"
  -- the race of the install: another program creates the file after the text is written beside
  -- the path, before the text takes the name
  let p7 := tmp / "race-install.lean"
  let (d, _) ← Document.load p7
  let r ← withStandIn (fun step _ => do
      if step == "install" then IO.FS.writeFile p7 "theirs, made meanwhile\n")
    (saveText d "editor text")
  check "save race: a file created while the new text waits beside the path is kept (conflict), \
      nothing left beside it"
    (isConflict r && (← textOf p7) == "theirs, made meanwhile\n" && (← leftovers tmp).isEmpty)
    s!"{← textOf p7} {← leftovers tmp}"
  -- the race of the replace: another program writes after the look, before the names swap
  let p3 := tmp / "race-swap.lean"
  IO.FS.writeFile p3 "first\n"
  let (d, _) ← Document.load p3
  let r ← withStandIn (fun step _ => do
      if step == "swap" then IO.FS.writeFile p3 "theirs, written last\n") (saveText d "mine")
  check "save race: a file written between the look and the swap is kept (conflict), the names \
      swapped back, nothing left beside it"
    (isConflict r && (← textOf p3) == "theirs, written last\n" && (← leftovers tmp).isEmpty)
    s!"{← textOf p3} {← leftovers tmp}"
  -- and replaced by another file (a rename over it) at the same moment
  let p4 := tmp / "race-rename.lean"
  IO.FS.writeFile p4 "first\n"
  let (d, _) ← Document.load p4
  let r ← withStandIn (fun step _ => do
      if step == "swap" then
        IO.FS.writeFile (tmp / "other") "renamed in\n"
        IO.FS.rename (tmp / "other") p4) (saveText d "mine")
  check "save race: a file renamed over it before the swap is kept (conflict)"
    (isConflict r && (← textOf p4) == "renamed in\n" && (← leftovers tmp).isEmpty)
    (← textOf p4)
  -- the file changed between load and save (the old rule, now by identity)
  let p5 := tmp / "changed.lean"
  IO.FS.writeFile p5 "first\n"
  let (d, _) ← Document.load p5
  IO.FS.writeFile p5 "second, longer\n"
  check "save: a file changed since it was loaded is a conflict"
    (isConflict (← saveText d "mine") && (← textOf p5) == "second, longer\n") ""

/-- `k` with the stand-in `f` for the system's exchange of two names. -/
private def withSwap {α} (f : String → String → IO Unit) (k : IO α) : IO α := do
  Ideil.Rt.TestHooks.swapCall.set (some f)
  try k finally Ideil.Rt.TestHooks.swapCall.set none

/-- Whether the save's record of the file is what is at `p` now. -/
private def recordsPath (r : Document.SaveResult) (p : System.FilePath) : IO Bool := do
  match r, ← Ideil.Rt.IO.observe p with
  | .saved d, .file id => return match d.recorded with
      | .file st => st.matches id
      | _ => false
  | _, _ => return false

/-- 3a: the exchange of the names, as different volumes do it: a real exchange with a program
that writes after the last look, an exchange after which the new text's name holds nothing, one
that is not supported, and one that fails for another reason. -/
def exchangeChecks (check : Check) : IO Unit := withTempDir fun tmp => do
  -- after the last look, before the exchange: the exchange moves that program's file aside, and
  -- the save puts it back
  let p := tmp / "late.lean"
  IO.FS.writeFile p "first\n"
  let (d, _) ← Document.load p
  let r ← withStandIn (fun step _ => do
      if step == "exchange" then IO.FS.writeFile p "theirs, after the last look\n")
    (saveText d "mine")
  check "exchange: a file written after the last look is moved back to its name (conflict)"
    (isConflict r && (← textOf p) == "theirs, after the last look\n" &&
      (← leftovers tmp).isEmpty) s!"{← textOf p} {← leftovers tmp}"
  -- an exchange that reports success and leaves nothing at the new text's name: the save happened
  let q := tmp / "renamed.lean"
  IO.FS.writeFile q "first\n"
  let (d, _) ← Document.load q
  let r ← withSwap (fun a b => IO.FS.rename a b) (saveText d "second")
  check "exchange that leaves nothing at the new text's name: the save is reported done, with the identity of the file at the \
      path, and nothing is left beside it"
    (!isConflict r && (← textOf q) == "second\n" && (← recordsPath r q) &&
      (← leftovers tmp).isEmpty) s!"{← textOf q} {← leftovers tmp}"
  -- an exchange the volume does not support: the last look, then a plain rename
  let u := tmp / "unsupported.lean"
  IO.FS.writeFile u "first\n"
  let (d, _) ← Document.load u
  let r ← withSwap (fun _ _ => throw (IO.Error.unsupportedOperation 45 "not supported"))
    (saveText d "second")
  check "exchange not supported: the save renames after its last look"
    (!isConflict r && (← textOf u) == "second\n" && (← recordsPath r u) &&
      (← leftovers tmp).isEmpty) s!"{← textOf u}"
  -- an exchange that fails for another reason: the save fails, the file keeps its text
  let w := tmp / "denied.lean"
  IO.FS.writeFile w "first\n"
  let (d, _) ← Document.load w
  let failed ← try
      discard <| withSwap (fun _ _ => throw (IO.Error.permissionDenied none 13 "denied"))
        (saveText d "second")
      pure false
    catch _ => pure true
  check "exchange that fails for another reason: the save fails and writes nothing, nothing \
      left beside the file"
    (failed && (← textOf w) == "first\n" && (← leftovers tmp).isEmpty)
    s!"{failed} {← textOf w} {← leftovers tmp}"

/-- `hdiutil` with `args`, at most 60 s; whether it ended with status 0. -/
private def hdiutil (args : Array String) : IO Bool := do
  let o ← try Ideil.Rt.IO.runUngated { cmd := "/usr/bin/hdiutil", args } (timeoutMs? := some 60000)
    catch _ => pure none
  return (o.map (·.exitCode == 0)).getD false

/-- `k` on a new disk image of the file system `fs` ("MS-DOS FAT32", "ExFAT") attached at a folder
inside `t`; the image is detached on every exit. `false`, with a `SKIP` line and `k` not run, when
the image cannot be made or attached. -/
private def withVolume (t : System.FilePath) (fs : String) (k : System.FilePath → IO Unit) :
    IO Bool := do
  let img := t / "vol.dmg"
  let mnt := t / "mnt"
  IO.FS.createDirAll mnt
  unless ← hdiutil #["create", "-quiet", "-size", "40m", "-fs", fs, "-volname", "IDEILTEST",
      "-o", img.toString] do
    IO.println s!"SKIP: save on a {fs} volume: hdiutil cannot make the image (not run)"
    return false
  unless ← hdiutil #["attach", "-quiet", "-nobrowse", "-noautoopen", "-mountpoint", mnt.toString,
      img.toString] do
    IO.println s!"SKIP: save on a {fs} volume: hdiutil cannot attach the image (not run)"
    return false
  try k mnt
  finally
    unless ← hdiutil #["detach", "-quiet", mnt.toString] do
      discard <| hdiutil #["detach", "-quiet", "-force", mnt.toString]
  return true

/-- 3b: saves on FAT32 and exFAT volumes (attached from disk images in the test's own folder): a
save of an existing file, a first save, and a file written before the last look. -/
def volumeChecks (check : Check) : IO Unit := do
  for fs in ["MS-DOS FAT32", "ExFAT"] do
    withTempDir fun t => do
      discard <| withVolume t fs fun m => do
        let p := m / "a.lean"
        IO.FS.writeFile p "first\n"
        let (d, _) ← Document.load p
        let r ← saveText d "second"
        check s!"volume {fs}: a save of a file is done, with the identity of the file at the path"
          (!isConflict r && (← textOf p) == "second\n" && (← recordsPath r p) &&
            (← leftovers m).isEmpty) s!"{← textOf p} {← leftovers m}"
        let q := m / "new.lean"
        let (d, _) ← Document.load q
        let r ← saveText d "fresh"
        check s!"volume {fs}: a first save is done, with the identity of the file at the path"
          (!isConflict r && (← textOf q) == "fresh\n" && (← recordsPath r q) &&
            (← leftovers m).isEmpty) s!"{← textOf q} {← leftovers m}"
        let w := m / "race.lean"
        IO.FS.writeFile w "first\n"
        let (d, _) ← Document.load w
        let r ← withStandIn (fun step _ => do
            if step == "swap" then IO.FS.writeFile w "theirs, before the last look\n")
          (saveText d "mine")
        check s!"volume {fs}: a file written before the last look is kept (conflict)"
          (isConflict r && (← textOf w) == "theirs, before the last look\n" &&
            (← leftovers m).isEmpty) s!"{← textOf w} {← leftovers m}"

/-- 3: what replacing a file keeps, and what is refused. -/
def replaceChecks (check : Check) : IO Unit := withTempDir fun tmp => do
  let p := tmp / "mode.lean"
  IO.FS.writeFile p "first\n"
  discard <| sh "chmod" #["640", p.toString]
  let (d, _) ← Document.load p
  let r ← saveText d "second"
  check "replace: the text written, the permission bits kept, nothing left beside it"
    (!isConflict r && (← textOf p) == "second\n" && (← modeOf p) == "640" &&
      (← leftovers tmp).isEmpty) s!"{← modeOf p} {← leftovers tmp}"
  -- a symbolic link: the link stays, its file gets the text
  let target := tmp / "target.lean"
  let link := tmp / "link.lean"
  IO.FS.writeFile target "first\n"
  discard <| sh "ln" #["-s", target.toString, link.toString]
  let (d, _) ← Document.load link
  let r ← saveText d "through the link"
  check "replace: a symbolic link stays a link, the file it names holds the text"
    (!isConflict r && (← Ideil.Rt.IO.isLink link) && (← textOf target) == "through the link\n")
    (← textOf target)
  -- a file with two names: both see the text (written in place)
  let a := tmp / "a.lean"
  let b := tmp / "b.lean"
  IO.FS.writeFile a "first\n"
  discard <| sh "ln" #[a.toString, b.toString]
  let (d, _) ← Document.load a
  let r ← saveText d "both names"
  check "replace: a file with two names is written in place (both names see the text)"
    (!isConflict r && (← textOf a) == "both names\n" && (← textOf b) == "both names\n") ""
  -- a read-only file: refused, kept
  let ro := tmp / "ro.lean"
  IO.FS.writeFile ro "keep me\n"
  discard <| sh "chmod" #["444", ro.toString]
  let (d, _) ← Document.load ro
  let threw ← try discard (saveText d "x"); pure false catch _ => pure true
  check "replace: a read-only file is refused and kept" (threw && (← textOf ro) == "keep me\n") ""
  discard <| sh "chmod" #["644", ro.toString]
  -- a folder in the file's place, a dangling link at a missing path: refused
  let dirp := tmp / "dir.lean"
  IO.FS.writeFile dirp "first\n"
  let (d, _) ← Document.load dirp
  IO.FS.removeFile dirp
  IO.FS.createDir dirp
  let threw ← try discard (saveText d "x"); pure false catch _ => pure true
  check "replace: a folder in the file's place is refused" (threw && (← dirp.isDir)) ""
  let dangling := tmp / "dangling.lean"
  discard <| sh "ln" #["-s", (tmp / "nowhere").toString, dangling.toString]
  let (d, _) ← Document.load dangling
  let msg ← try discard (saveText d "x"); pure "" catch e => pure (toString e)
  check "save: a dangling link is refused, nothing made where it points"
    (!msg.isEmpty && !(← (tmp / "nowhere").pathExists)) msg
  -- (the load already refuses it; the writer's own reason, for a link made after the load)
  let why ← Ideil.Rt.IO.refusedText dangling (← Ideil.Rt.IO.observe dangling)
  check "save: the writer refuses a dangling link as a symbolic link to nothing"
    (why == "is a symbolic link to nothing") why
  -- a link that names itself (a loop) cannot be followed
  let loop := tmp / "loop.lean"
  discard <| sh "ln" #["-s", loop.toString, loop.toString]
  let why ← Ideil.Rt.IO.refusedText loop (← Ideil.Rt.IO.observe loop)
  check "save: a link that loops is refused as one that cannot be followed"
    (why == "is a symbolic link that cannot be followed") why

/-- 4: the answer to the question. -/
def answerChecks (check : Check) : IO Unit := withTempDir fun tmp => do
  let p := tmp / "answer.lean"
  let (d, _) ← Document.load p
  IO.FS.writeFile p "external\n"
  match ← saveText d "mine" with
  | .changedOnDisk found =>
    -- Overwrite: exactly that file
    let r ← saveText d "mine" (Recorded.ofFound found)
    check "answer: Overwrite replaces the file the question named"
      (!isConflict r && (← textOf p) == "mine\n") (← textOf p)
  | _ => check "answer: the first save is a conflict" false ""
  let q := tmp / "again.lean"
  let (d, _) ← Document.load q
  IO.FS.writeFile q "external\n"
  match ← saveText d "mine" with
  | .changedOnDisk found =>
    IO.FS.writeFile q "changed once more, after the question\n"
    let r ← saveText d "mine" (Recorded.ofFound found)
    check "answer: a file changed after the question is asked about again"
      (isConflict r && (← textOf q) == "changed once more, after the question\n") ""
  | _ => check "answer: the first save is a conflict" false ""
  -- Save As: the reducer asks the shell to save at a path where nothing is expected
  let doc : EditorDoc := { doc := { path := "untitled-1.lean", dirty := true }, untitled := true }
  let s := { State.ofDoc doc 100 30 with pickAccepted? := some "made" }
  let (_, c) := RunDisk.saveUntitled s
  let made : System.FilePath := (State.ofDoc doc 100 30).absPath "made.lean"
  check "Save As: the shell is asked to save where nothing is expected"
    (c == #[.saveAs made .absent]) s!"{repr c}"
  let f : Found := .file { dev := 1, ino := 2, size := 9, mtime := (5, 0) }
  let dlg := RunDisk.replaceDialog "/w/made.lean" f
  let (_, c2) := ((State.ofDoc doc 100 30).openDialog dlg).dialogRun (fun _ s => (s, #[]))
    (.saveAsReplace "/w/made.lean" f)
  check "Save As: the question selects Cancel; Replace saves over exactly the file it named"
    (dlg.sel == 1 && dlg.buttons.map (·.1) == #["Replace", "Cancel"] &&
      (dlg.body[0]?.getD "") == "“made.lean” already exists. Do you want to replace it?" &&
      c2 == #[.saveAs "/w/made.lean" (.file { mtime := (5, 0), node := some (1, 2, 9) })])
    s!"{repr c2}"

/-- 6: the other writers that make or move a user's file in one step: the Explorer's New File
(`createExclusive`), its Rename (`renameExclusive`) and the theme export onto a free path
(`writeDurable` with `exclusive`). -/
def otherWriterChecks (check : Check) : IO Unit := withTempDir fun tmp => do
  let p := tmp / "there.lean"
  IO.FS.writeFile p "keep\n"
  let threw ← try Ideil.Rt.IO.createExclusive p; pure false catch _ => pure true
  check "New File: a name taken (a file made meanwhile) is refused, the file not truncated"
    (threw && (← textOf p) == "keep\n") ""
  let dangling := tmp / "dangling.lean"
  discard <| sh "ln" #["-s", (tmp / "elsewhere").toString, dangling.toString]
  let threw ← try Ideil.Rt.IO.createExclusive dangling; pure false catch _ => pure true
  check "New File: a dangling link is refused, nothing made where it points"
    (threw && !(← (tmp / "elsewhere").pathExists)) ""
  Ideil.Rt.IO.createExclusive (tmp / "new.lean")
  check "New File: a free name is created empty" ((← textOf (tmp / "new.lean")) == "") ""
  let src := tmp / "src.lean"
  IO.FS.writeFile src "moving\n"
  let threw ← try Ideil.Rt.IO.renameExclusive src p; pure false catch _ => pure true
  check "Rename: onto a name taken meanwhile is refused, both files kept"
    (threw && (← textOf p) == "keep\n" && (← textOf src) == "moving\n") ""
  let threw ← try
      discard (Ideil.Rt.IO.writeDurable p "theme\n".toUTF8 (exclusive := true))
      pure false
    catch _ => pure true
  check "theme export: a path that was free and is taken meanwhile is not replaced"
    (threw && (← textOf p) == "keep\n" && (← leftovers tmp).isEmpty) ""

/-- The kinds of thing a random case puts at the path. -/
private inductive Put where
  | nothing | file | folder | dangling
  deriving Inhabited

/-- 5: random cases of what is at the path and what was recorded; the writer writes exactly when
`SaveStep.decide` says so, and what it writes is the text. -/
def propertyChecks (check : Check) (n : Nat := 60) : IO Unit := withTempDir fun tmp => do
  let mut bad : Array String := #[]
  for i in [0:n] do
    let p := tmp / s!"case{i}.lean"
    let put : Put := #[Put.nothing, .file, .folder, .dangling][(i * 7 + i / 3) % 4]!
    match put with
    | .nothing => pure ()
    | .file => IO.FS.writeFile p s!"before {i}\n"
    | .folder => IO.FS.createDir p
    | .dangling => discard <| sh "ln" #["-s", (tmp / s!"gone{i}").toString, p.toString]
    let found ← Ideil.Rt.IO.observe p
    -- the record: nothing, the file as it is, or a file of another time
    let rec_ : Recorded := match i % 3, found with
      | 0, _ => .absent
      | 1, .file id => .file id.stamp
      | _, _ => .file { mtime := (1, 2) }
    let step := SaveStep.decide rec_ found
    let before ← textOf p
    let d : Document := { path := p, existed := !(found matches .absent) }
    let wrote ← try
        match ← d.save (Buffer.ofString s!"after {i}") rec_ with
        | .saved _ => pure true
        | .changedOnDisk _ => pure false
      catch _ => pure false
    let now ← textOf p
    let ok := if step.writes then wrote && now == s!"after {i}\n" else !wrote && now == before
    unless ok do bad := bad.push s!"{i}: {repr found} {repr rec_} {repr step} {wrote}"
  check s!"property: the writer writes exactly when the decision says so ({n} cases)"
    bad.isEmpty s!"{bad}"
  -- the decision over every combination of a small universe
  let ids : List FileId := [
    { dev := 1, ino := 1, size := 1, mtime := (1, 0) },
    { dev := 1, ino := 2, size := 1, mtime := (1, 0) },
    { dev := 1, ino := 1, size := 1, mtime := (2, 0) }]
  let founds := Found.absent :: ids.map .file ++ ids.map .other
  let recs := Recorded.absent :: ids.map (fun i => Recorded.file i.stamp) ++
    ids.map (fun i => Recorded.file { mtime := i.mtime })
  let wrong := recs.flatMap fun r => founds.filterMap fun f =>
    let w := (SaveStep.decide r f).writes
    let safe := f == .absent || (match r, f with
      | .file s, .file id => s.matches id | _, _ => false)
    if w == safe then none else some s!"{repr r} {repr f}"
  check "property: the decision writes only over nothing or the recorded file (every pair)"
    wrong.isEmpty s!"{wrong}"

/-- Save As onto a file another tab holds is refused whatever spelling names it
(`Ideil.UI.openElsewhere`): the same path, a path through a linked folder, another letter case
(the volume ignores case), a hard link; another file is not refused. -/
def openElsewhereChecks (check : Check) : IO Unit := withTempDir fun tmp => do
  let tmp ← IO.FS.realPath tmp
  let real := tmp / "Real.lean"
  IO.FS.writeFile real "x\n"
  IO.FS.writeFile (tmp / "Other.lean") "y\n"
  let ln (args : Array String) : IO Unit :=
    discard <| IO.Process.output { cmd := "/bin/ln", args }
  ln #["-s", tmp.toString, (tmp / "link").toString]
  ln #[real.toString, (tmp / "Hard.lean").toString]
  let other : EditorDoc := { doc := { path := real }, uid := 1 }
  let cur : EditorDoc := { untitled := true, uid := 2 }
  let st : State := { docs := #[other, cur], active := 1 }
  let at_ (p : System.FilePath) : IO Bool := return (← openElsewhere st p).isSome
  -- (whether this volume ignores letter case: the case check is meaningful only there)
  let caseless ← (tmp / "real.lean").pathExists
  check "Save As: a file another tab holds is refused by its path, through a linked folder, in \
      another letter case (a volume that ignores case) and through a hard link; another file is not"
    ((← at_ real) && (← at_ (tmp / "link" / "Real.lean")) &&
      (!caseless || (← at_ (tmp / "real.lean"))) && (← at_ (tmp / "Hard.lean")) &&
      !(← at_ (tmp / "Other.lean")) && !(← at_ (tmp / "New.lean"))) s!"caseless {caseless}"

/-- Every check of this file. -/
def run (check : Check) : IO Unit := do
  appearedChecks check
  replaceChecks check
  exchangeChecks check
  volumeChecks check
  answerChecks check
  otherWriterChecks check
  propertyChecks check
  openElsewhereChecks check

end LeanTests.SafeSave
