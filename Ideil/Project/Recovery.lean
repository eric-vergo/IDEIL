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

These write the crash-recovery copy of a modified tab:

* the `syncRecovery` of the shell, one second after the last change. When changes continue, it
  writes at most three seconds after the first change not yet copied (`Ideil.UI.scheduleRecovery`);
* the signal handler of the terminal.

The copy is kept in the settings directory, never next to the file of the user:
`<settings dir>/recover/<name>`. The directory is created with mode 0700. Each copy is written with
mode 0600, and never through a symbolic link. Thus a copy cannot be committed, synchronized or read
by a different user with the project, and `.gitignore` has no effect.

After a crash, IDEiL finds a copy again by its name alone, which the canonical path of the file
decides (`fileName`). The name has these parts:

* 16 hex digits of the 64-bit FNV-1a hash of the path (`fnv1a64`). Its definition fixes it, so a
  later IDEiL finds the copies of an earlier one.
* `-`;
* the name of the file itself, with each character outside `A–Z a–z 0–9 . _ -` replaced by `_`
  (at most 64 of them).

An example is `3f9a…c2-Basic.lean`. The hash keeps two files of the same name apart. The name is
there for a person who looks in the folder. When the file opens again, IDEiL calculates the same
name. Thus the open message and File ▸ Restore from Recovery Copy find the copy. A save of the file
removes it.

With no settings directory (`IDEIL_HOME=off`, or no `HOME`), the copies go to the per-user
temporary folder instead (`tempDir`): `<folder>/ideil-recover/`. The folder is `$TMPDIR` when that
is a directory of this user that no other person can write. Else it is the per-user folder that the
system names (`confstr`), never the shared `/tmp` (`userTempDir`, in `c/ideil_errlog.c`). There,
IDEiL also checks that the directory belongs to this user and is not a symbolic link (`privateDir`),
before it uses it. A directory that fails the check means no copies. Such copies survive a crash,
but not a restart of the machine. The test mains set `dirOverride` to a scratch folder. The
terminal test harness gives each start without a settings folder its own `TMPDIR`.

## The pure parts

`dirIn`, `tempDirIn`, `dirFrom`, `fileName` and `pathIn` are pure. Each path `pathIn d canon` is
`d / n` for a single component `n` that starts with a hex digit and holds no `/`. Thus it is never
`.` or `..`.
-/

namespace Ideil.Project.Recovery

/-- The recovery directory inside the settings directory `home` (`none`: no settings directory,
so no recovery copies). -/
def dirIn (home : Option System.FilePath) : Option System.FilePath :=
  home.map (· / "recover")

/-- The recovery directory inside the per-user temporary folder `base`. -/
def tempDirIn (base : System.FilePath) : System.FilePath :=
  base / "ideil-recover"

/-- The recovery directory for the settings directory `home`, else `temp`. When there is a settings
directory, it is the one of that directory (`dirIn`). Else it is the recovery directory in the
per-user temporary folder, as `tempDir` gives it. `dir` asks for it only when there is no settings
directory. -/
def dirFrom (home temp : Option System.FilePath) : Option System.FilePath :=
  match dirIn home with
  | some d => some d
  | none => temp

/-- The 64-bit FNV-1a hash of `s`'s UTF-8 bytes. -/
def fnv1a64 (s : String) : UInt64 :=
  s.toUTF8.foldl (fun h b => (h ^^^ b.toUInt64) * 0x100000001b3) 0xcbf29ce484222325

/-- True if `c` is kept as it is in the readable part of the name of a copy. Such a character is an
ASCII letter or digit, `.`, `_` or `-`. -/
def nameChar (c : Char) : Bool :=
  (c.isAlphanum && c.toNat < 128) || c == '.' || c == '_' || c == '-'

/-- The longest readable part of a copy's name. -/
def maxNameChars : Nat := 64

/-- The name of the recovery copy of the file whose canonical path is `canon`. It is 16 hex digits
of `fnv1a64 canon`, then `-`, then at most `maxNameChars` characters of its last component. In that
component, each character outside `nameChar` is replaced by `_`. -/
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

/-- The per-user temporary folder, resolved to its real path. It is `$TMPDIR` when that is a
directory of this user that neither its group nor others can write. Else it is the per-user folder
that `confstr` names. The result is `none` when neither is such a folder (the shared `/tmp` never
is). -/
def userTempDir : IO (Option System.FilePath) := do
  let d ← userTempDirRaw
  return if d.isEmpty then none else some d

/-- `c/ideil_errlog.c`: make `p` a private directory of this user (see `privateDir`). -/
@[extern "ideil_private_dir"] private opaque privateDirRaw (p : @& String) (create : Bool) : IO Bool

/-- True if `d` is a private directory of this user. IDEiL opens it, but does not follow a link at
`d`. It makes sure that it is a directory owned by this user, and then sets its mode to 0700. With
`create`, IDEiL first creates a missing `d` (mode 0700). -/
def privateDir (d : System.FilePath) (create : Bool := false) : IO Bool :=
  privateDirRaw d.toString create

/-- The recovery directory in the per-user temporary folder (`tempDirIn` of `userTempDir`). The
result is `none` when there is no such folder. It is also `none` when something other than a private
directory of this user (`privateDir`) is at its name. -/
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

/-- True if `d` is the recovery directory in the per-user temporary folder (`tempDirIn` of
`userTempDir`). -/
def inTemp (d : System.FilePath) : IO Bool := do
  return (← userTempDir).map tempDirIn == some d

/-- The canonical spelling of `p` that names its copy. It is absolute (a relative `p` is taken from
the current directory) and normalized, then its real path when it has one (`ConfigDir.canonical`).
-/
def canonicalOf (p : System.FilePath) : IO String := do
  let abs := Ideil.Core.Path.absOf p (← IO.currentDir)
  ConfigDir.canonical abs.toString

/-- The copies that `path?` calculated, by the path of the file as given. The terminal gives the
path of the copy to its signal handler on each edit. The shell calculates the copy of each unsaved
tab on each write. This cache stops the resolution of the same path each time. -/
initialize pathCache : IO.Ref (Std.HashMap String System.FilePath) ← IO.mkRef {}

/-- Where the recovery copy of the file `p` is kept (`none`: no recovery directory). -/
def path? (p : System.FilePath) : IO (Option System.FilePath) := do
  let some d ← dir | return none
  if let some r := (← pathCache.get)[p.toString]? then
    if r.parent == some d then return some r
  let r := pathIn d (← canonicalOf p)
  pathCache.modify fun m => (if m.size > 4096 then {} else m).insert p.toString r
  return some r

/-- Creates the recovery directory `d` (and its parents) for this user only, with mode 0700. The
directory in the per-user temporary folder (`inTemp`) must also be a directory of this user and not
a link (`privateDir`). Else this fails. -/
def ensureDir (d : System.FilePath) : IO Unit := do
  if ← inTemp d then
    unless ← privateDir d (create := true) do
      throw <| IO.userError s!"{d}: not a private directory of this user"
    return
  if let some parent := d.parent then Ideil.Rt.IO.mkdirAll parent
  unless ← Ideil.Rt.IO.isDir d do
    try Ideil.Rt.IO.mkdir d 0o700 catch e => unless ← Ideil.Rt.IO.isDir d do throw e

/-- Writes `text` as the recovery copy `rp`, so that it survives a power cut after this returns.
These are the steps:

1. The directory is created for this user only.
2. The file is written with mode 0600, never through a symbolic link, to a temporary name.
3. The file is flushed to the disk and renamed into place (`Rt.IO.writeDurable`). -/
def write (rp : System.FilePath) (text : String) : IO Unit := do
  if let some d := rp.parent then ensureDir d
  discard <| Ideil.Rt.IO.writeDurable rp text.toUTF8

/-- Writes the copy `bytes` as `rp`, as `write` does, then reads it back. This fails unless the file
now holds exactly `bytes`, and they decode as a copy (`Backup.decode`). Thus IDEiL never counts as
kept a copy that the next start refuses. -/
def writeChecked (rp : System.FilePath) (bytes : ByteArray) : IO Unit := do
  if let some d := rp.parent then ensureDir d
  discard <| Ideil.Rt.IO.writeDurable rp bytes
  let back ← Ideil.Rt.IO.readBytes rp
  unless back == bytes do throw (IO.userError "the copy read back differs from what was written")
  if let .error why := Ideil.UI.Backup.decode back then
    throw (IO.userError s!"the copy does not read back as a copy ({why})")

/-- Does a check that copies can be written in the recovery directory `d` now. IDEiL creates `d` for
this user when it is missing (`ensureDir`), then creates and removes a file in it. The result is
`none` when copies can be written. Else it is the reason (a folder that cannot be written, a file at
its name, a full disk). -/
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

A tab that was never saved has no file to name its copy after. Its copy is named after the
workspace root and the name of the tab (`untitledName`). The copy of the scratchpad is named after
the root (`scratchName`). Both go through the same `fileName`. Thus they are also single
components that start with a hex digit, and IDEiL never builds them from the text of the buffer. -/

/-- The copy's name of the untitled tab `name` in the workspace root `root`. -/
def untitledName (root name : String) : String :=
  fileName s!"untitled:{root}\x00/{name}"

/-- The copy's name of the scratchpad's input line in the workspace root `root`. -/
def scratchName (root : String) : String :=
  fileName s!"scratchpad:{root}\x00/scratchpad"

/-! ## Reading copies back -/

/-- True if `n` names a copy in the recovery directory. Such a name is not the temporary file of a
write, and not a copy set aside because it cannot be read. -/
def isCopyName (n : String) : Bool :=
  !n.startsWith "." && !n.endsWith ".tmp" && !n.endsWith ".bad"

/-- The first bytes of the file `p`, up to the header of a copy and the blank line after it
(`Backup.maxHeaderBytes` and two more). `Ideil.Rt.IO.readUser` reads them (a regular file only,
opened without blocking). This fails for anything else. -/
def readHead (p : System.FilePath) : IO ByteArray := do
  match ← Ideil.Rt.IO.readUser p (Ideil.UI.Backup.maxHeaderBytes + 2) (truncate := true) with
  | .ok b _ => return b
  | .absent => throw <| IO.userError s!"{p}: no such file or directory"
  | .refused r => throw <| IO.userError s!"{p} {r.text}"

/-- The copy `p` read back, or the reason why it is refused. The reasons are these:

* a link;
* something that is not a regular file;
* a file larger than a copy can be;
* a read error;
* a refused header (`Backup.headerRoot`) or a refused text (`Backup.decode`).

With `root? = some r`, IDEiL reads only the header of a copy of a different workspace root, and
the answer is `.ok none`. Never throws. -/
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

/-- The `n`-th name that a copy `p` set aside can take: `<p>.bad`, then `<p>.2.bad`, `<p>.3.bad`, ….
Each ends in `.bad`, so IDEiL does not read any of them as a copy (`isCopyName`). -/
def asideName (p : System.FilePath) (n : Nat) : System.FilePath :=
  if n ≤ 1 then p.toString ++ ".bad" else p.toString ++ s!".{n}.bad"

/-- The most names `setAside` tries. -/
def asideTries : Nat := 100

/-- Sets the copy `p` aside, under the first free `asideName`, by an exclusive rename. IDEiL keeps
it for the user to examine, and does not read it again. A copy set aside before is never replaced.
If no name is free, the copy stays where it is. IDEiL refuses it again at the next start, and never
removes it. -/
def setAside (p : System.FilePath) : IO Unit := do
  for n in [1:asideTries + 1] do
    try Ideil.Rt.IO.renameExclusive p (asideName p n); return
    catch _ => continue

/-- The age (seconds) at which a start removes a temporary file of the write of a copy
(`.<copy>.<clock>-<n>.tmp`, `Rt.IO.durableTemp`). Such a file is the write of a process that
crashed or was killed when it wrote. The name of a copy itself never starts with a dot
(`isCopyName`). Thus IDEiL never takes the copy of a file whose name ends in `.tmp` for such a file.
-/
def staleTempSeconds : Nat := 600

/-- Removes the temporary file `p` of the write of a copy when it is older than `staleTempSeconds`
(`now`, seconds after 1970). A younger file can be a write in progress of a different IDEiL. -/
def dropStaleTemp (p : System.FilePath) (now : Nat) : IO Unit := do
  try
    let st ← Ideil.Rt.IO.lstat p
    if st.kind == .file && st.mtimeSec + staleTempSeconds < now then Ideil.Rt.IO.remove p
  catch _ => pure ()

/-- Seconds after 1970, now. -/
def nowSeconds : IO Nat := do
  return (← Std.Time.Timestamp.now).toSecondsSinceUnixEpoch.val.toNat

/-- The local time `t` (seconds after 1970) in the words of the restore notice: `14:32` when it is
the day of `now`, else `12 Nov 14:32`. -/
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

/-- The copy `p`, when it belongs to a workspace root that does not exist now (a folder deleted or
moved after the copy). This is the copy of a file or of an untitled tab, read and decoded. The
result is `none` for any other copy: its root exists, it has none, it is that of the scratchpad,
or it cannot be read. Never throws. -/
def orphan? (p : System.FilePath) : IO (Option Ideil.UI.Backup) := do
  try
    let .ok r := Ideil.UI.Backup.headerRoot (← readHead p) | return none
    if r.isEmpty || (← Ideil.Rt.IO.fileExists r) then return none
    match ← readCopy p with
    | .ok (some b) => return if b.kind == .scratch then none else some b
    | _ => return none
  catch _ => return none

/-! ## Copies the user discarded that could not be removed

A quit removes the copies of the changes the user discarded, and a save removes the copy of the
saved file. When such a removal fails (a folder that cannot be changed, a disk error), the copy is
still there, and the next start would restore it: text the user discarded, or an older text over the
saved file. So the quit records each such copy in the marker beside the recovery directory
(`markerOf`), and the next start neither restores a copy the marker names nor keeps it when it can
remove it (`loadFor`). The marker names a copy by its file name, its `time` and the hash of its
text, so a later copy at the same name is restored as usual. -/

/-- The marker of discarded copies of the recovery directory `d`: `<d>.discarded`, beside it, so
that it can be written when the directory itself cannot be changed. -/
def markerOf (d : System.FilePath) : System.FilePath := ⟨d.toString ++ ".discarded"⟩

/-- The largest marker read back, in bytes. -/
def markerMaxBytes : Nat := 1048576

/-- The line of the marker that names the copy `b` kept under the file name `name`: the name, the
copy's `time` and 16 hex digits of the FNV-1a hash of its text, separated by tabs. -/
def markLine (name : String) (b : Ideil.UI.Backup) : String :=
  s!"{name}\t{b.time}\t{Ideil.Core.Hex.hexLower (fnv1a64 b.text).toNat 16}"

/-- The lines of the marker of the recovery directory `d` (empty when there is none, or it cannot
be read as a regular file of at most `markerMaxBytes`). -/
def readMarker (d : System.FilePath) : IO (Array String) := do
  let t ← Ideil.Rt.IO.readControlText (markerOf d) markerMaxBytes
  return ((t.splitOn "\n").filter (!·.isEmpty)).toArray

/-- Writes `lines` as the marker of `d` durably (`Rt.IO.writeDurable`), or removes the marker when
`lines` is empty. True when that succeeded. -/
def writeMarker (d : System.FilePath) (lines : Array String) : IO Bool := do
  try
    if lines.isEmpty then
      if ← Ideil.Rt.IO.fileExists (markerOf d) then Ideil.Rt.IO.remove (markerOf d)
    else
      let text := "\n".intercalate lines.toList ++ "\n"
      discard <| Ideil.Rt.IO.writeDurable (markerOf d) text.toUTF8
    return true
  catch _ => return false

/-- Records in the marker each copy of `paths` that is still there, so that the next start does
not restore it (the user discarded its text, or its file was saved). True when the marker now
names every such copy that can be read. A copy that cannot be read is not named: the next start
sets it aside anyway. False when the marker could not be written. -/
def markDiscarded (paths : Array System.FilePath) : IO Bool := do
  let some d ← dir | return false
  let mut lines ← readMarker d
  for p in paths do
    if let .ok (some b) ← readCopy p then
      let l := markLine (p.fileName.getD "") b
      unless lines.contains l do lines := lines.push l
  writeMarker d lines

/-- The copies of the workspace root `root` (canonical, or `""` for no folder) in the recovery
directory of this process, ready to restore (`State.applyBackups`). Each comes with its file as it
is on disk now. The result also has the refused copies (`readCopy`) set aside (`setAside`), with
their reasons. Of a copy of a different root, IDEiL reads only the header (`readCopy` with the
root). Thus a start does not read the texts of the copies of other workspaces.

A window without a folder (`root = ""`) also takes the file and untitled copies of roots that do
not exist now (`orphan?`). VS Code also restores the backups of a folder that is gone in an empty
window. Such a copy is shown, with its notice, so that it does not stay in the folder forever. It
goes after its tab is saved, or closed without a save. -/
def loadFor (root : String) : IO (Array Ideil.UI.RestoreItem × Array String) := do
  let some d ← dir | return (#[], #[])
  let temp ← inTemp d
  let now ← nowSeconds
  let mut items := #[]
  let mut refused := #[]
  let names ← try Ideil.Rt.IO.listDir d catch _ => return (#[], #[])
  let marked ← readMarker d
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
    -- a copy the user discarded (or whose file was saved) that a quit could not remove
    if !marked.isEmpty && marked.contains (markLine n b) then
      try Ideil.Rt.IO.remove p catch _ => pure ()
      continue
    let (disk, diskMtime) ← if b.kind != .file then pure (none, none) else
      try
        if !(← Ideil.Rt.IO.fileExists b.path) then pure (none, none) else
        let m ← Ideil.Core.Document.mtimeOf b.path
        pure (some (← Ideil.Rt.IO.readFile b.path), m)
      catch _ => pure (none, ← try Ideil.Core.Document.mtimeOf b.path catch _ => pure none)
    items := items.push
      { backup := b, copy := p.toString, disk, diskMtime, stamp := ← stampOf b.time now, temp }
  -- the marker keeps only the lines of copies that are still there
  unless marked.isEmpty do
    let left ← marked.filterM fun l => do
      Ideil.Rt.IO.fileExists (d / ((l.splitOn "\t").headD ""))
    if left.size != marked.size then discard <| writeMarker d left
  return (items, refused)

end Ideil.Project.Recovery
