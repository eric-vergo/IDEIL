/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Std.Time
import Std.Data.HashMap
import Ideil.Core.Hex
import Ideil.Core.Path
import Ideil.Project.Document
import Ideil.Project.ConfigDir
import Ideil.UI.BackupText

/-!
# Where crash-recovery copies live

A modified tab's crash-recovery copy is written by the shell's `syncRecovery` one second after the
last change, and at most three seconds after the first change not copied yet while changes keep
coming (`Ideil.UI.scheduleRecovery`), and by the terminal's signal handler. It is kept in the
settings directory, never beside the user's file: `<settings dir>/recover/<name>`, the directory
created with mode 0700 and each copy
written with mode 0600 and never through a symbolic link. So a copy cannot be committed, synced
or read by another user with the project, and `.gitignore` plays no part.

A copy is found again after a crash by its name alone, which the file's canonical path decides
(`fileName`): 16 hex digits of the path's 64-bit FNV-1a hash (`fnv1a64`, fixed by its
definition, so a later IDEiL finds the copies of an earlier one), `-`, and the file's own name with
every character outside `A–Z a–z 0–9 . _ -` replaced by `_` (at most 64 of them), e.g.
`3f9a…c2-Basic.lean`. The
hash keeps two files of the same name apart; the name is there for a person looking in the
folder. Opening the file again computes the same name, so the open message and File ▸ Restore
from Recovery Copy find the copy; a save of the file removes it.

With no settings directory (`IDEIL_HOME=off`, or no `HOME`) the copies go to the per-user
temporary folder instead (`tempDir`): `<folder>/ideil-recover/`, where the folder is `$TMPDIR` when
that is a directory of this user that nobody else may write, else the per-user folder the system
names (`confstr`), never the shared `/tmp` (`userTempDir`, in `c/ideil_errlog.c`). There the
directory is also checked to be this user's own and not a symbolic link (`privateDir`) before it is
used, and a directory that fails the check means no copies. Such copies survive a crash, not a
restart of the machine. The test mains point `dirOverride` at a scratch folder; the terminal test
harness gives each launch without a settings folder its own `TMPDIR`.

## The pure parts

`dirIn`, `tempDirIn`, `dirFrom`, `fileName` and `pathIn` are pure: every path `pathIn d canon` is
`d / n` for a single component `n` that starts with a hex digit and holds no `/` (so it is never
`.` or `..`).
-/

namespace Ideil.Project.Recovery

/-- The recovery directory inside the settings directory `home` (`none`: no settings directory,
so no recovery copies). -/
def dirIn (home : Option System.FilePath) : Option System.FilePath :=
  home.map (· / "recover")

/-- The recovery directory inside the per-user temporary folder `base`. -/
def tempDirIn (base : System.FilePath) : System.FilePath :=
  base / "ideil-recover"

/-- The recovery directory for the settings directory `home`, else `temp`: the settings
directory's (`dirIn`) when there is one, else the recovery directory in the per-user temporary
folder as `tempDir` answers it (`dir` asks it only when there is no settings directory). -/
def dirFrom (home temp : Option System.FilePath) : Option System.FilePath :=
  match dirIn home with
  | some d => some d
  | none => temp

/-- The 64-bit FNV-1a hash of `s`'s UTF-8 bytes. -/
def fnv1a64 (s : String) : UInt64 :=
  s.toUTF8.foldl (fun h b => (h ^^^ b.toUInt64) * 0x100000001b3) 0xcbf29ce484222325

/-- Whether `c` is kept as it is in the readable part of a copy's name: an ASCII letter or digit,
`.`, `_` or `-`. -/
def nameChar (c : Char) : Bool :=
  (c.isAlphanum && c.toNat < 128) || c == '.' || c == '_' || c == '-'

/-- The longest readable part of a copy's name. -/
def maxNameChars : Nat := 64

/-- The name of the recovery copy of the file whose canonical path is `canon`: 16 hex digits of
`fnv1a64 canon`, `-`, and at most `maxNameChars` characters of its last component with every
character outside `nameChar` replaced by `_`. -/
def fileName (canon : String) : String :=
  let last := (canon.splitOn "/").getLast?.getD ""
  let safe := (last.toList.take maxNameChars).map fun c => if nameChar c then c else '_'
  Ideil.Core.Hex.hexLower (fnv1a64 canon).toNat 16 ++ "-" ++ String.ofList safe

/-- The recovery copy of the file with canonical path `canon` in the recovery directory `d`. -/
def pathIn (d : System.FilePath) (canon : String) : System.FilePath :=
  d / fileName canon

/-- Set by the test mains: the recovery directory instead of the settings directory's. -/
initialize dirOverride : IO.Ref (Option System.FilePath) ← IO.mkRef none

/-- `c/ideil_errlog.c`: the per-user temporary folder's real path, `""` when there is none. -/
@[extern "ideil_user_temp_dir"] private opaque userTempDirRaw : IO String

/-- The per-user temporary folder, resolved to its real path: `$TMPDIR` when it is a directory of
this user that neither its group nor others may write, else the per-user folder `confstr` names;
`none` when neither is (the shared `/tmp` never is). -/
def userTempDir : IO (Option System.FilePath) := do
  let d ← userTempDirRaw
  return if d.isEmpty then none else some d

/-- `c/ideil_errlog.c`: make `p` a private directory of this user (see `privateDir`). -/
@[extern "ideil_private_dir"] private opaque privateDirRaw (p : @& String) (create : Bool) : IO Bool

/-- Whether `d` is a private directory of this user: opened without following a link at `d`, a
directory owned by this user, its mode then set to 0700. With `create`, a missing `d` is created
first (mode 0700). -/
def privateDir (d : System.FilePath) (create : Bool := false) : IO Bool :=
  privateDirRaw d.toString create

/-- The recovery directory in the per-user temporary folder (`tempDirIn` of `userTempDir`), or
`none` when there is no such folder or something other than a private directory of this user
(`privateDir`) is at its name. -/
def tempDir : IO (Option System.FilePath) := do
  let some base ← userTempDir | return none
  let d := tempDirIn base
  if (← Ideil.Rt.IO.fileExists d) && !(← privateDir d) then return none
  return some d

/-- This process's recovery directory: `dirOverride` when set, else `dirFrom` the settings
directory (`ConfigDir.dir`) and, asked only when there is none, the per-user temporary folder's
(`tempDir`). -/
def dir : IO (Option System.FilePath) := do
  if let some d := ← dirOverride.get then return some d
  let home ← ConfigDir.dir
  let temp ← if home.isSome then pure none else tempDir
  return dirFrom home temp

/-- Whether `d` is the recovery directory in the per-user temporary folder (`tempDirIn` of
`userTempDir`). -/
def inTemp (d : System.FilePath) : IO Bool := do
  return (← userTempDir).map tempDirIn == some d

/-- The canonical spelling of `p` that names its copy: absolute (a relative `p` taken against the
current directory), normalised, then its real path when it has one (`ConfigDir.canonical`). -/
def canonicalOf (p : System.FilePath) : IO String := do
  let abs := Ideil.Core.Path.absOf p (← IO.currentDir)
  ConfigDir.canonical abs.toString

/-- The copies `path?` computed, by the file's path as given: the terminal hands the copy's path to
its signal handler on every edit and the shell computes every unsaved tab's copy on each write, and
this keeps that from resolving the same path each time. -/
initialize pathCache : IO.Ref (Std.HashMap String System.FilePath) ← IO.mkRef {}

/-- Where the recovery copy of the file `p` is kept (`none`: no recovery directory). -/
def path? (p : System.FilePath) : IO (Option System.FilePath) := do
  let some d ← dir | return none
  if let some r := (← pathCache.get)[p.toString]? then
    if r.parent == some d then return some r
  let r := pathIn d (← canonicalOf p)
  pathCache.modify fun m => (if m.size > 4096 then {} else m).insert p.toString r
  return some r

/-- Create the recovery directory `d` (and its parents) for this user only: mode 0700. The one in
the per-user temporary folder (`inTemp`) must also be a directory of this user and not a link
(`privateDir`); otherwise this fails. -/
def ensureDir (d : System.FilePath) : IO Unit := do
  if ← inTemp d then
    unless ← privateDir d (create := true) do
      throw <| IO.userError s!"{d}: not a private directory of this user"
    return
  if let some parent := d.parent then Ideil.Rt.IO.mkdirAll parent
  unless ← Ideil.Rt.IO.isDir d do
    try Ideil.Rt.IO.mkdir d 0o700 catch e => unless ← Ideil.Rt.IO.isDir d do throw e

/-- Write `text` as the recovery copy `rp` so that it survives a power cut once this returns: its
directory created for this user only, the file with mode 0600, never through a symbolic link, and
written to a temporary name, flushed to the disk and renamed into place (`Rt.IO.writeDurable`). -/
def write (rp : System.FilePath) (text : String) : IO Unit := do
  if let some d := rp.parent then ensureDir d
  discard <| Ideil.Rt.IO.writeDurable rp text.toUTF8

/-- Write the copy `bytes` as `rp` as `write` does, then read it back: this fails unless the file
now holds exactly `bytes` and they decode as a copy (`Backup.decode`), so a copy the next start
would refuse is never counted as kept. -/
def writeChecked (rp : System.FilePath) (bytes : ByteArray) : IO Unit := do
  if let some d := rp.parent then ensureDir d
  discard <| Ideil.Rt.IO.writeDurable rp bytes
  let back ← Ideil.Rt.IO.readBytes rp
  unless back == bytes do throw (IO.userError "the copy read back differs from what was written")
  if let .error why := Ideil.UI.Backup.decode back then
    throw (IO.userError s!"the copy does not read back as a copy ({why})")

/-- Whether copies can be written in the recovery directory `d` now: `d` is created for this user
when it is missing (`ensureDir`), and a file is created and removed in it. `none` when they can,
else why not (a folder that cannot be written, a file at its name, a full disk). -/
def probe (d : System.FilePath) : IO (Option String) := do
  try
    ensureDir d
    let p := d / ".probe"
    -- a leftover probe (or a link at its name: `remove` unlinks it, never what it names) goes first
    try Ideil.Rt.IO.remove p catch _ => pure ()
    Ideil.Rt.IO.writePrivate p ""
    Ideil.Rt.IO.remove p
    return none
  catch e => return some (toString e)

/-! ## Untitled tabs and the scratchpad

A tab that was never saved has no file to name its copy after: its copy is named after the
workspace root and the tab's name (`untitledName`), the scratchpad's after the root
(`scratchName`), through the same `fileName` (so they are single components starting with a hex
digit too, and never built from the buffer's text). -/

/-- The copy's name of the untitled tab `name` in the workspace root `root`. -/
def untitledName (root name : String) : String :=
  fileName s!"untitled:{root}\x00/{name}"

/-- The copy's name of the scratchpad's input line in the workspace root `root`. -/
def scratchName (root : String) : String :=
  fileName s!"scratchpad:{root}\x00/scratchpad"

/-! ## Reading copies back -/

/-- Whether `n` names a copy in the recovery directory (not a write's temporary file, nor a copy
set aside as unreadable). -/
def isCopyName (n : String) : Bool :=
  !n.startsWith "." && !n.endsWith ".tmp" && !n.endsWith ".bad"

/-- The first bytes of the file `p`, up to a copy's header and the blank line after it
(`Backup.maxHeaderBytes` and two more), read by `Ideil.Rt.IO.readUser` (a regular file only,
opened without blocking); fails for anything else. -/
def readHead (p : System.FilePath) : IO ByteArray := do
  match ← Ideil.Rt.IO.readUser p (Ideil.UI.Backup.maxHeaderBytes + 2) (truncate := true) with
  | .ok b _ => return b
  | .absent => throw <| IO.userError s!"{p}: no such file or directory"
  | .refused r => throw <| IO.userError s!"{p} {r.text}"

/-- The copy `p` read back, or the reason it is refused: a link, something that is not a regular
file, a file larger than a copy can be, a read error, a header (`Backup.headerRoot`) or a text
(`Backup.decode`) refused. With `root? = some r` only the header of a copy of another workspace
root is read, and the answer is `.ok none`. Never throws. -/
def readCopy (p : System.FilePath) (root? : Option String := none) :
    IO (Except String (Option Ideil.UI.Backup)) := do
  try
    let st ← Ideil.Rt.IO.lstat p
    if st.kind != .file then return .error "not a regular file"
    if st.size > Ideil.UI.Backup.maxHeaderBytes + Ideil.UI.Backup.maxTextBytes then
      return .error "larger than a recovery copy can be"
    if let some root := root? then
      match Ideil.UI.Backup.headerRoot (← readHead p) with
      | .error why => return .error why
      | .ok r => if r != root then return .ok none
    return (Ideil.UI.Backup.decode (← Ideil.Rt.IO.readBytes p)).map some
  catch e => return .error s!"cannot be read: {e}"

/-- The copies in `d`, each read and decoded (`readCopy`), or the reason it is refused. Never
throws. -/
def scan (d : System.FilePath) : IO (Array (System.FilePath × Except String Ideil.UI.Backup)) := do
  let names ← try Ideil.Rt.IO.listDir d catch _ => return #[]
  let mut out := #[]
  for n in names do
    unless isCopyName n do continue
    let p := d / n
    let r ← readCopy p
    out := out.push (p, r.bind fun b? => match b? with
      | some b => .ok b
      | none => .error "no copy")
  return out

/-- The `n`-th name a copy `p` set aside may take: `<p>.bad`, then `<p>.2.bad`, `<p>.3.bad`, …
(each ends in `.bad`, so none is read as a copy: `isCopyName`). -/
def asideName (p : System.FilePath) (n : Nat) : System.FilePath :=
  if n ≤ 1 then p.toString ++ ".bad" else p.toString ++ s!".{n}.bad"

/-- The most names `setAside` tries. -/
def asideTries : Nat := 100

/-- Set the copy `p` aside under the first free `asideName` (it is kept for the user to look at,
and not read again), by an exclusive rename: a copy set aside before is never replaced. When no
name can be taken the copy stays where it is (it is refused again at the next start, and never
removed). -/
def setAside (p : System.FilePath) : IO Unit := do
  for n in [1:asideTries + 1] do
    try Ideil.Rt.IO.renameExclusive p (asideName p n); return
    catch _ => continue

/-- How old (seconds) a temporary file of a copy's write (`.<copy>.<clock>-<n>.tmp`,
`Rt.IO.durableTemp`) is before a start removes it: the write of a process that crashed or was
killed while it wrote. A copy's own name never starts with a dot (`isCopyName`), so a copy of a
file whose name ends in `.tmp` is never taken for one. -/
def staleTempSeconds : Nat := 600

/-- Remove the temporary file `p` of a copy's write when it is older than `staleTempSeconds`
(`now`, seconds since 1970); a younger one may be another IDEiL's write in progress. -/
def dropStaleTemp (p : System.FilePath) (now : Nat) : IO Unit := do
  try
    let st ← Ideil.Rt.IO.lstat p
    if st.kind == .file && st.mtimeSec + staleTempSeconds < now then Ideil.Rt.IO.remove p
  catch _ => pure ()

/-- Seconds since 1970, now. -/
def nowSeconds : IO Nat := do
  return (← Std.Time.Timestamp.now).toSecondsSinceUnixEpoch.val.toNat

/-- The local time `t` (seconds since 1970) as the restore notice says it: `14:32` when it is the
day of `now`, else `12 Nov 14:32`. -/
def stampOf (t now : Nat) : IO String := do
  try
    let rules ← Std.Time.Database.defaultGetLocalZoneRules
    let wall (x : Nat) :=
      let ts := Std.Time.Timestamp.ofSecondsSinceUnixEpoch ⟨Int.ofNat x⟩
      let off := (rules.findLocalTimeTypeForTimestamp ts).getTimeZone.offset
      Std.Time.PlainDateTime.ofWallTime (Std.Time.WallTime.ofTimestamp ts off)
    let d := wall t
    let n := wall now
    let two (k : Nat) : String := if k < 10 then s!"0{k}" else toString k
    let hm := s!"{two d.hour.val.toNat}:{two d.minute.val.toNat}"
    if d.year == n.year && d.month.val == n.month.val && d.day.val == n.day.val then return hm
    let months := #["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov",
      "Dec"]
    return s!"{d.day.val} {months[d.month.val.toNat - 1]!} {hm}"
  catch _ => return "an earlier session"

/-- The copy `p` when it belongs to a workspace root that no longer exists (a folder deleted or
moved since): a file's or an untitled tab's copy, read and decoded; `none` for any other (its root
exists, it has none, it is the scratchpad's, or it cannot be read). Never throws. -/
def orphan? (p : System.FilePath) : IO (Option Ideil.UI.Backup) := do
  try
    let .ok r := Ideil.UI.Backup.headerRoot (← readHead p) | return none
    if r.isEmpty || (← Ideil.Rt.IO.fileExists r) then return none
    match ← readCopy p with
    | .ok (some b) => return if b.kind == .scratch then none else some b
    | _ => return none
  catch _ => return none

/-- The copies of the workspace root `root` (canonical; `""`: no folder) in this process's recovery
directory, ready to restore (`State.applyBackups`): each with its file as it is on disk now, and
the copies refused (`readCopy`), set aside (`setAside`), with their reasons. Of a copy of another
root only the header is read (`readCopy` with the root), so a start does not read the texts of the
copies other workspaces keep. A window without a folder (`root = ""`) also takes the file and
untitled copies of roots that no longer exist (`orphan?`), as VS Code restores the backups of a
folder that is gone in an empty window: such a copy is shown, with its notice, instead of staying
in the folder for good, and it goes once its tab is saved or closed without saving. -/
def loadFor (root : String) : IO (Array Ideil.UI.RestoreItem × Array String) := do
  let some d ← dir | return (#[], #[])
  let temp ← inTemp d
  let now ← nowSeconds
  let mut items := #[]
  let mut refused := #[]
  let names ← try Ideil.Rt.IO.listDir d catch _ => return (#[], #[])
  for n in names do
    -- the temporary file of a write that never finished
    -- (only a dot name: a copy's own name never starts with a dot, whatever its file is called)
    if n.startsWith "." && n.endsWith ".tmp" then dropStaleTemp (d / n) now
    unless isCopyName n do continue
    let p := d / n
    -- the header alone first: a copy of another workspace is not read further
    let b ← match ← readCopy p (some root) with
      | .error why =>
        setAside p
        refused := refused.push s!"{n}: {why}"
        continue
      | .ok none =>
        if !root.isEmpty then continue
        match ← orphan? p with
        | some b => pure b
        | none => continue
      | .ok (some b) => pure b
    let (disk, diskMtime) ← if b.kind != .file then pure (none, none) else
      try
        if !(← Ideil.Rt.IO.fileExists b.path) then pure (none, none) else
        let m ← Ideil.Core.Document.mtimeOf b.path
        pure (some (← Ideil.Rt.IO.readFile b.path), m)
      catch _ => pure (none, ← try Ideil.Core.Document.mtimeOf b.path catch _ => pure none)
    items := items.push
      { backup := b, copy := p.toString, disk, diskMtime, stamp := ← stampOf b.time now, temp }
  return (items, refused)

end Ideil.Project.Recovery
