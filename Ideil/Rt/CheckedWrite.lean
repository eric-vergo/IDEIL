/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.SaveCheck
import Ideil.Rt.IO

/-!
# The checked write of a user's file

`writeChecked` is the one function that writes a file the user edits (`Document.save`: Save, Save
All, the save of a quit or a close, Save As, Replace in Files). It looks at the path
(`observe`), lets `Ideil.Core.SaveStep.decide` judge what it found against what the tab recorded,
and then:

* **create**: the file is created exclusively (`open` with `O_CREAT | O_EXCL`), so a file another
  program made since the look is never written over: the save reports a conflict instead;
* **replace**: the new text is written to a fresh file beside the file (a symbolic link is
  followed to the file it names, which the link keeps naming), with the file's permission bits,
  ACL and extended attributes, flushed to the disk, and the two names are swapped in one step
  (`renamex_np` with `RENAME_SWAP`). The file that the swap moved aside is then compared with the
  identity found at the look: when it is another one (a program wrote between the look and the
  swap) the names are swapped back and the save reports a conflict, so that program's text stays
  at the path. A volume that cannot swap gets a second look immediately before a plain rename.
  A file with more than one name (a hard link), or one in a folder IDEiL cannot create a file in,
  is written in place instead, through a descriptor whose file is checked against the identity
  first; a file IDEiL may not write is refused;
* **conflict** and **refuse**: nothing is written.

The new file's identity, read from its own descriptor, is what the tab records next, so a change
another program makes after the save is seen as one.
-/

namespace Ideil.Rt.IO

open Ideil.Core

/-- The C binding of an exclusive create (`c/ideil_save.c`): `open(2)` for writing with
`O_CREAT | O_EXCL` and permission bits `mode` (less the umask); fails when the name is taken by
anything, a dangling symbolic link included. -/
@[extern "ideil_sys_open_excl"] opaque sysOpenExcl (path : @& String) (mode : UInt32) : IO UInt64
/-- The C binding of `open(2)` for writing in place: no create, no truncation. -/
@[extern "ideil_sys_open_in_place"] opaque sysOpenInPlace (path : @& String) : IO UInt64
/-- The C binding of `ftruncate(2)`. -/
@[extern "ideil_sys_ftruncate"] opaque sysFtruncate (fd len : UInt64) : IO Unit
/-- The C binding that puts the permission bits, ACL and extended attributes of the file `src`
on the descriptor `dst` (not its times, not its owner). -/
@[extern "ideil_fd_copy_meta"] opaque sysCopyMeta (src : @& String) (dst : UInt64) : IO Unit
/-- The C binding of an atomic exchange of the names `a` and `b` (both must exist). -/
@[extern "ideil_sys_rename_swap"] opaque sysRenameSwap (a b : @& String) : IO Unit
/-- The C binding of `realpath(3)`. -/
@[extern "ideil_sys_realpath"] opaque sysRealPath (p : @& String) : IO String
/-- The C binding of `access(2)` with `W_OK`. -/
@[extern "ideil_sys_writable"] opaque sysWritable (p : @& String) : IO Bool

/-- The identity of the file `s` describes. -/
def Stat.fileId (s : Stat) : FileId :=
  { dev := s.dev, ino := s.ino, size := s.size, mtime := (s.mtimeSec, s.mtimeNsec) }

/-- What is at `p` now (`Found`): a regular file, a symbolic link to one included, is `file`;
nothing at all is `absent`; anything else (a folder, a device, a dangling or looping link, a path
that cannot be looked at) is `other`. -/
def observe (p : System.FilePath) : IO Found := do
  try
    let s ← stat p
    return if s.kind == .file then .file s.fileId else .other s.fileId
  catch _ =>
    try return .other (← lstat p).fileId
    catch e =>
      match e with
      | .noFileOrDirectory .. => return .absent
      | _ => return .other default

/-- The outcome of `writeChecked`. -/
inductive WriteOutcome where
  /-- Written; the identity of the file that now holds the text. -/
  | written (id : FileId)
  /-- Nothing was written: a regular file the caller did not record is at the path (`found`). -/
  | conflict (found : Found)
  /-- Nothing was written, for the reason `why` (a phrase: "is a directory"). -/
  | refused (why : String)
  deriving Repr, BEq, Inhabited

/-- The test's stand-in for another program at a step of `writeChecked`
(`TestHooks.saveStandIn`). -/
private def standIn (step : String) (p : System.FilePath) : IO Unit := do
  if let some k ← TestHooks.saveStandIn.get then k step p

/-- Why `writeChecked` refuses a path whose look found `f`. -/
def refusedText (p : System.FilePath) (f : Found) : IO String := do
  if ← isDir p then return "is a directory"
  if ← isLink p then
    return if (← observe p) matches .absent then "is a symbolic link to nothing" else
      "is a symbolic link that cannot be followed"
  return match f with
    | .other id => if id == default then "cannot be looked at" else "is not a regular file"
    | _ => "is not a regular file"

private builtin_initialize sideSeq : IO.Ref Nat ← IO.mkRef 0

/-- A fresh name beside `target` for its new text: `.<name>.<n>.save`, created exclusively with
mode 0600 (`sysOpenExcl`), with a new `n` on a clash; the name and the open descriptor. -/
private def openBeside (target : System.FilePath) : IO (System.FilePath × Fd) := do
  let dir := (target.parent.filter (!·.toString.isEmpty)).getD "."
  let name := String.ofList ((target.fileName.getD "file").toList.take 120)
  let mut last : Option IO.Error := none
  for _ in [0:16] do
    let n ← sideSeq.modifyGet fun n => (n, n + 1)
    let tmp := dir / s!".{name}.{← monoNanos}-{n}.save"
    try return (tmp, ⟨← sysOpenExcl tmp.toString 0o600⟩)
    catch e =>
      match e with
      | .alreadyExists .. => last := some e
      | _ => throw e
  throw (last.getD (IO.userError s!"no free name beside {target}"))

/-- Flush the entries of the folder of `p` to the disk (a create or a rename into it). -/
private def flushDirOf (p : System.FilePath) : IO Unit := do
  let dir := (p.parent.filter (!·.toString.isEmpty)).getD "."
  try withFd (Fd.openRead dir) (·.flushToDisk) catch _ => pure ()

/-- Create `p` with `b` (`SaveStep.create`). A name taken since the look is a conflict with what
is there now; a write that fails removes the file it created. -/
private def createNew (p : System.FilePath) (b : ByteArray) : IO WriteOutcome := do
  let fd ← try pure (some (← sysOpenExcl p.toString 0o644)) catch e =>
    match e with
    | .alreadyExists .. => pure none
    | _ => throw e
  let some fd := fd | do
    let now ← observe p
    if now matches .file _ then return .conflict now
    return .refused (← refusedText p now)
  let f : Fd := ⟨fd⟩
  let mine ← f.stat
  try
    f.writeAll b
    f.flushToDisk
    let st ← f.stat
    f.close
    flushDirOf p
    return .written st.fileId
  catch e =>
    f.close
    -- the file this create made, and only that one, goes again
    try
      let now ← lstat p
      if now.dev == mine.dev && now.ino == mine.ino then discard <| sysUnlink p.toString
    catch _ => pure ()
    throw e

/-- Write `b` into the file `target` itself (a file with several names, or in a folder no file
can be created in), through a descriptor whose file is first checked to be `id`. -/
private def writeInPlace (target : System.FilePath) (b : ByteArray) (id : FileId) :
    IO WriteOutcome := do
  let f : Fd := ⟨← sysOpenInPlace target.toString⟩
  try
    let st ← f.stat
    if st.kind != .file || st.fileId != id then
      return .conflict (if st.kind == .file then .file st.fileId else .other st.fileId)
    standIn "inPlace" target
    discard <| f.seek 0
    f.writeAll b
    sysFtruncate f.fd b.size.toUInt64
    f.flushToDisk
    return .written (← f.stat).fileId
  finally f.close

/-- Replace the file `id` at `p` with `b` (`SaveStep.replace`; module doc). -/
private def replaceKnown (p : System.FilePath) (b : ByteArray) (id : FileId) :
    IO WriteOutcome := do
  -- a symbolic link keeps naming the file: its file is the one replaced
  let target : System.FilePath ←
    if ← isLink p then pure (← sysRealPath p.toString) else pure p
  unless ← sysWritable target.toString do return .refused "is read-only"
  let st ← stat target
  if st.fileId != id then return .conflict (← observe target)
  if st.nlink > 1 then return ← writeInPlace target b id
  let side ← try pure (some (← openBeside target)) catch e =>
    match e with
    | .permissionDenied .. => pure none
    | _ => throw e
  let some (tmp, f) := side | writeInPlace target b id
  let drop : IO Unit := try discard <| sysUnlink tmp.toString catch _ => pure ()
  let newId ← try
      f.writeAll b
      sysCopyMeta target.toString f.fd
      f.flushToDisk
      pure (← f.stat).fileId
    catch e => f.close; drop; throw e
  f.close
  try standIn "swap" target catch e => drop; throw e
  let swapped ← try sysRenameSwap tmp.toString target.toString; pure true catch _ => pure false
  if swapped then
    -- what the swap moved aside: the file of the look, or one written since
    let old ← observe tmp
    if old == .file id then
      drop
      flushDirOf target
      return .written newId
    try sysRenameSwap tmp.toString target.toString
    catch e =>
      throw (IO.userError s!"{target} changed while it was saved, and putting it back failed \
        ({e}): the text found there is kept as {tmp}")
    drop
    return .conflict old
  -- a volume that cannot swap names: a second look, then the rename
  let now ← observe target
  if now != .file id then drop; return .conflict now
  try rename tmp target catch e => drop; throw e
  flushDirOf target
  return .written newId

/-- Write `b` to the user's file `p`, which the caller recorded as `r` (module doc): created when
nothing is there, replaced when the recorded file is there, else nothing is written and the
outcome says what was found. Throws when the system refuses a step (the file then keeps its old
contents, except in place, where a failed write can leave it partly written). -/
def writeChecked (p : System.FilePath) (b : ByteArray) (r : Recorded) : IO WriteOutcome := do
  let found ← observe p
  standIn "found" p
  match SaveStep.decide r found with
  | .refuse => return .refused (← refusedText p found)
  | .conflict => return .conflict found
  | .create => createNew p b
  | .replace id => replaceKnown p b id

end Ideil.Rt.IO
