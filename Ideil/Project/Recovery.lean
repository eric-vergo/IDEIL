/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Hex
import Ideil.Core.Path
import Ideil.Project.ConfigDir

/-!
# Where crash-recovery copies live

A modified tab's crash-recovery copy (written by the shell's `syncRecovery` two seconds after an
edit, and by the terminal's signal handler) is kept in the settings directory, never beside the
user's file: `<settings dir>/recover/<name>`, the directory created with mode 0700 and each copy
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

/-- The recovery directory for the settings directory `home` and the per-user temporary folder
`temp`: the settings directory's (`dirIn`), else the temporary folder's (`tempDirIn`), else none. -/
def dirFrom (home temp : Option System.FilePath) : Option System.FilePath :=
  match dirIn home with
  | some d => some d
  | none => temp.map tempDirIn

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
directory (`ConfigDir.dir`) and, when there is none, the per-user temporary folder (`tempDir`). -/
def dir : IO (Option System.FilePath) := do
  if let some d := ← dirOverride.get then return some d
  let home ← ConfigDir.dir
  if home.isSome then return dirIn home
  tempDir

/-- Whether `d` is the recovery directory in the per-user temporary folder (`tempDirIn` of
`userTempDir`). -/
def inTemp (d : System.FilePath) : IO Bool := do
  return (← userTempDir).map tempDirIn == some d

/-- The canonical spelling of `p` that names its copy: absolute (a relative `p` taken against the
current directory), normalised, then its real path when it has one (`ConfigDir.canonical`). -/
def canonicalOf (p : System.FilePath) : IO String := do
  let abs := Ideil.Core.Path.absOf p (← IO.currentDir)
  ConfigDir.canonical abs.toString

/-- The last `(file, copy)` pair `path?` computed: the terminal hands the copy's path to its
signal handler on every edit, and this keeps that from resolving the same path each time. -/
initialize lastPath : IO.Ref (Option (System.FilePath × System.FilePath)) ← IO.mkRef none

/-- Where the recovery copy of the file `p` is kept (`none`: no recovery directory). -/
def path? (p : System.FilePath) : IO (Option System.FilePath) := do
  let some d ← dir | return none
  if let some (q, r) := ← lastPath.get then
    if q == p && r.parent == some d then return some r
  let r := pathIn d (← canonicalOf p)
  lastPath.set (some (p, r))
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

/-- Write `text` as the recovery copy `rp`: its directory created for this user only, the file
with mode 0600 and never through a symbolic link (`Rt.IO.writePrivate`). -/
def write (rp : System.FilePath) (text : String) : IO Unit := do
  if let some d := rp.parent then ensureDir d
  Ideil.Rt.IO.writePrivate rp text

end Ideil.Project.Recovery
