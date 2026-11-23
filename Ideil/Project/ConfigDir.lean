/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.IO
import Std.Sync.Mutex

/-!
# Settings-file plumbing

The settings files (in the default settings directory `~/.config/ideil/`: `config`, `commands`,
`scratch`, `theme.conf`, `sessions/`, `recent`, `projects`) each take an `IDEIL_*` override, can
be switched `off`, and are read and written the same way. Each owning module keeps its own API
(`Config.load`, `Session.save`, …) and its `disabled` ref (set by the test mains); the shared
parts live here.

**One settings directory.** Every per-user file derives from one directory (`dir`, `dirFor`):

1. `IDEIL_HOME=<dir>`: that directory; `IDEIL_HOME=off`: none (no per-user file at all, unless
   its own variable names a path);
2. else `IDEIL_CONFIG=<file>` (a path): that file's directory, so an isolated config takes every
   other file with it (`IDEIL_CONFIG=/tmp/x/config` → `/tmp/x/theme.conf`, `/tmp/x/sessions/`, …);
3. else `~/.config/ideil` (`$HOME`; no `HOME`, or an empty or relative one: none, so nothing is
   written under the working directory; `noDirWhy` says which).

Each file's own variable still overrides its path (a path) or switches it off (`off`):

**The per-file rules** (pinned by tests; do not unify them):

| File | Variable | `off` | empty value | other words |
|---|---|---|---|---|
| `config` | `IDEIL_CONFIG` | none | the directory's | — |
| `commands` | (beside `config`) | with `config` | with `config` | — |
| `scratch` | `IDEIL_SCRATCH_HISTORY` | none | the directory's | — |
| `sessions/` | `IDEIL_SESSION` | none | the directory's | — |
| `theme.conf` | `IDEIL_THEME` | none | the directory's | `light`, `dark`: the directory's |
| `recent` | `IDEIL_RECENT` | none | **off** | — |
| `projects` | (beside `recent`) | with `recent` | **off** | — |
| blueprint cache | `IDEIL_BLUEPRINT_CACHE` | none | see below | — |

`IDEIL_CONFIG=off` switches only the config file (and `commands`) off; the directory is then
`IDEIL_HOME`'s or `~/.config/ideil`. The pure `pathFor env home` functions of the owners are the
rules for the default directory (`$HOME/.config/ideil`); `pathIn env dir` takes the directory.

The blueprint cache directory (`BlueprintCache.dirFor`) is `<dir>/blueprint-cache` when the
settings directory was moved (rule 1 or 2), else the platform cache directory.

File **names on disk** are fixed by the owners: `Session.fileName` (the unpadded hex of the root
string's hash, no extension) and `BlueprintCache.fileIn` (16 hex digits of another hash, `.json`)
name existing users' files and must not change.

**Reads** go through one bounded reader (`read`, `readText?`): a symbolic link is resolved first
(a settings file kept as a link to a file elsewhere works), then only a regular file is read,
opened without blocking and never past its kind's size cap (`smallCap`, `sessionCap`, `themeCap`,
`dataCap`), and it must be UTF-8 text. What is refused (a FIFO, a device such as `/dev/zero`, a
folder, a file over its cap, bytes that are not UTF-8) reads as no file, so the defaults are used,
and a settings file says why once per run on the message line (`note`, `takeNotes`); the session
file's own corrupt-file rule (moved aside to `.bad`) stays in `Project/Session.lean`.

**Writes** (`writeText`): every settings file is written whole to a temporary file of a name no
other write uses, beside it (`tempFor`), flushed to the disk, and renamed over the file, so a
reader (or a crash, or a power cut) never sees half a file; on a failure the temporary file is
removed. Writes are serialised inside the process (`writeLock`), so two saves of one file never
interleave, and a temporary file left by a process that was killed is removed by the next write
beside it (`sweepTemps`). A file that is a symbolic link is written through it (the link's target is
replaced, the link stays).

## References

* `LeanTests/SharedHelpers.lean`: the tests that pin the per-file rules.
-/

namespace Ideil.Project.ConfigDir

/-- `~/.config/ideil` for the home directory `home`. -/
def configHome (home : System.FilePath) : System.FilePath := home / ".config" / "ideil"

/-- The settings directory for `IDEIL_HOME`, `IDEIL_CONFIG` and `$HOME` (`none`: no per-user
files); see the module doc. -/
def dirFor (ideilHome config home : Option String) : Option System.FilePath :=
  match ideilHome with
  | some "off" => none
  | some v => if v.isEmpty then fromConfig else some v
  | none => fromConfig
where
  /-- Rule 2, else rule 3. -/
  fromConfig : Option System.FilePath :=
    match config with
    | some c =>
      if c.isEmpty || c == "off" then home.map configHome
      else some ((c : System.FilePath).parent.getD ".")
    | none => home.map configHome

/-- The settings directory of this process (`dirFor` of the environment). -/
def dir : IO (Option System.FilePath) := do
  return dirFor (← IO.getEnv "IDEIL_HOME") (← IO.getEnv "IDEIL_CONFIG") (← Ideil.Rt.IO.homeDir?)

/-- Why this process has no settings directory (`dir` is `none`), as the messages of the features
that need one say it; `none` when it has one. -/
def noDirWhy : IO (Option String) := do
  if (← dir).isSome then return none
  if (← IO.getEnv "IDEIL_HOME") == some "off" then return some "IDEIL_HOME=off"
  return some <| match ← IO.getEnv "HOME" with
    | none => "HOME is not set"
    | some "" => "HOME is empty"
    | some _ => "HOME is not an absolute path"

/-- The settings file `name` for an override value `env` in the settings directory `dir`
(`none`: off, or no directory): `off` is off; an empty value is `dir / name` (`emptyIsOff`: off
instead); a value in `defaultWords` is `dir / name`; anything else is the path itself. -/
def resolveIn (env : Option String) (dir : Option System.FilePath) (name : String)
    (emptyIsOff : Bool := false) (defaultWords : List String := []) : Option System.FilePath :=
  let dflt := dir.map (· / name)
  match env with
  | some "off" => none
  | some v => if v.isEmpty then (if emptyIsOff then none else dflt)
              else if defaultWords.contains v then dflt else some v
  | none => dflt

/-- `resolveIn` in the default directory `~/.config/ideil` of `$HOME` (`home`). -/
def resolve (env home : Option String) (name : String) (emptyIsOff : Bool := false)
    (defaultWords : List String := []) : Option System.FilePath :=
  resolveIn env (home.map configHome) name emptyIsOff defaultWords

/-- `p`'s real path (`realpath(3)`: every symbolic link along it resolved, `/tmp/…` and
`/private/tmp/…` one spelling); `none` when that fails (nothing at `p`, a dangling link, a link
cycle). -/
def realPath? (p : String) : IO (Option String) := do
  try return some (← IO.FS.realPath p).toString catch _ => return none

/-- `p`'s real path (`realPath?`), or `p` as given when that fails (a path that does not
exist). -/
def canonical (p : String) : IO String := do
  return (← realPath? p).getD p

/-- The canonical spelling of a path that may not exist yet: absolute (a relative `p` taken from
the current directory), every symbolic link resolved (`realpath(3)`), so `/tmp/x` and
`/private/tmp/x` are one path; a path that does not exist (a new file not saved) is its nearest
existing ancestor's real path followed by the rest, so a folder's spelling is a prefix of its new
files' whichever spelling named them. The one such spelling for the trust records
(`Ideil.Project.Trust.canonical`). -/
def canonicalPath (p : System.FilePath) : IO String := do
  -- (the current directory is asked for only by a relative path, and a path that leads somewhere
  -- is resolved in one call: this runs for every open tab several times a second)
  let abs ← if p.isAbsolute then pure p else pure ((← IO.currentDir) / p)
  if let some r ← realPath? abs.toString then return r
  let mut d := abs
  let mut rest : List String := []
  for _ in [0:64] do
    if ← d.pathExists then break
    match d.parent, d.fileName with
    | some up, some name => if up == d then break else rest := name :: rest; d := up
    | _, _ => break
  let base ← canonical d.toString
  return rest.foldl (fun (acc n : String) => (System.FilePath.mk acc / n).toString) base

/-! ### Reading -/

/-- The size cap of the small settings files (bytes): `config`, `commands`, `scratch`, `recent`,
`projects` and the trust records, each a few kilobytes at most. -/
def smallCap : Nat := 1024 * 1024

/-- The size cap of a session file (bytes): a few hundred bytes per open tab. -/
def sessionCap : Nat := 4 * 1024 * 1024

/-- The size cap of the theme file (bytes): its slot lines and up to 4096 `#@` recipe lines of at
most 512 characters (`ThemeFile.maxRecipeLines`, `ThemeFile.maxRecipeLine`) take at most about
2 MiB. -/
def themeCap : Nat := 4 * 1024 * 1024

/-- The size cap of `readText?` by default (bytes): the data files IDEiL writes and reads back
(the auto-blueprint index and module data, a generated site's files) and the project files read
through it (`lake-manifest.json`, a lakefile). -/
def dataCap : Nat := 64 * 1024 * 1024

/-- What `read` found at a path. -/
inductive Found where
  /-- Nothing is there (or a symbolic link that leads nowhere). -/
  | absent
  /-- Something is there that is not read (`why`, a phrase such as "it is not a regular file"):
  not a regular file, or larger than the cap. -/
  | refused (why : String)
  /-- A regular file within the cap whose bytes are not UTF-8 text (`why` says where). -/
  | notText (why : String)
  /-- The file's text. -/
  | ok (text : String)
  deriving Inhabited

/-- `n` bytes as a short size: `4 MiB`, `512 KiB`, `100 bytes`. -/
def sizeText (n : Nat) : String :=
  if n ≥ 1048576 && n % 1048576 == 0 then s!"{n / 1048576} MiB"
  else if n ≥ 1024 && n % 1024 == 0 then s!"{n / 1024} KiB"
  else s!"{n} bytes"

/-- Read the file `f` so that whatever is at that path cannot stall or exhaust the reader: a
symbolic link is resolved first (`realPath?`; one that leads nowhere is `absent`), then only a
regular file is read (`Rt.IO.readControl`: decided without following a link and again on the open
descriptor, opened without blocking, at most `cap` bytes read), and its bytes must be UTF-8. -/
def read (f : System.FilePath) (cap : Nat) : IO Found := do
  let some real ← realPath? f.toString | return .absent
  let some st ← (try some <$> Ideil.Rt.IO.lstat real catch _ => pure none) | return .absent
  match st.kind with
  | .dir => return .refused "it is a folder"
  | .other => return .refused "it is not a regular file (a FIFO, a device or a socket)"
  | .link => return .refused "it is a symbolic link that changed while it was read"
  | .file =>
    if st.size > cap then return .refused s!"it is larger than {sizeText cap}"
    match ← Ideil.Rt.IO.readControl real cap with
    | .absent => return .absent
    | .refused _ => return .refused s!"it is larger than {sizeText cap} or not a regular file"
    | .ok b =>
      match String.fromUTF8? b with
      | some t => return .ok t
      | none =>
        let at_ := Ideil.Rt.IO.firstInvalidUtf8 b
        return .notText s!"it is not UTF-8 text (invalid byte at offset {at_})"

/-- The notes of the run (`note`): the paths noted so far, and the messages not yet shown. -/
initialize notes : IO.Ref (Array String × Array String) ← IO.mkRef (#[], #[])

/-- Keep `msg` about the file `f` for the message line (`takeNotes`), once per path per run. -/
def note (f : System.FilePath) (msg : String) : IO Unit :=
  notes.modify fun (seen, msgs) =>
    if seen.contains f.toString then (seen, msgs) else (seen.push f.toString, msgs.push msg)

/-- The notes not shown yet, which this call clears; the shells put them on the message line (at
launch, and on the tick after a later read was refused). -/
def takeNotes : IO (Array String) :=
  notes.modifyGet fun (seen, msgs) => (msgs, (seen, #[]))

/-- The message about a settings file `f` that was not read (`why`), ending with what is used
instead (`fallback`): `theme.conf not read: it is larger than 4 MiB; the default theme is used`. -/
def notReadMessage (f : System.FilePath) (why fallback : String) : String :=
  s!"{f.fileName.getD f.toString} not read: {why}; {fallback}"

/-- The text of `f` through the bounded reader (`read`, at most `cap` bytes); `none` when there is
nothing there or it is refused. With a `fallback` (what is used instead, for a settings file) a
refusal is noted for the message line once (`note`, `notReadMessage`). -/
def readText? (f : System.FilePath) (cap : Nat := dataCap) (fallback : String := "") :
    IO (Option String) := do
  match ← read f cap with
  | .ok t => return some t
  | .absent => return none
  | .refused why | .notText why =>
    unless fallback.isEmpty do note f (notReadMessage f why fallback)
    return none

/-! ### Writing -/

/-- Serialises the settings writes of this process (`writeText`), so two saves of one file (two
jobs, or a job and a synchronous save) never interleave their temporary files and renames. -/
initialize writeLock : Std.Mutex Unit ← Std.Mutex.new ()

/-- This process's id (`getpid(2)`), for the temporary names of its writes (`tempFor`). -/
def selfPid : IO Nat := return (← IO.Process.getPID).toNat

/-- A counter that makes every temporary name of this process new (`tempFor`). -/
initialize tempSeq : IO.Ref Nat ← IO.mkRef 0

/-- The temporary file a write of `f` uses: beside it, named after it with this process's id and a
counter, `<file>.<pid>-<n>.tmp`, so no other write (of this process or another) uses the same
name. -/
def tempFor (f : System.FilePath) : IO System.FilePath := do
  let n ← tempSeq.modifyGet fun n => (n, n + 1)
  return f.toString ++ s!".{← selfPid}-{n}.tmp"

/-- The process id in a temporary name of `f`'s (`tempFor`), if `name` is one. -/
def tempPid? (f : System.FilePath) (name : String) : Option Nat := do
  let base ← f.fileName
  guard (name.startsWith (base ++ ".") && name.endsWith ".tmp")
  let mid := ((name.drop (base.length + 1)).dropEnd 4).toString
  match mid.splitOn "-" with
  | [pid, n] =>
    guard (!pid.isEmpty && !n.isEmpty && pid.all Char.isDigit && n.all Char.isDigit)
    pid.toNat?
  | _ => none

/-- Remove the temporary files of `f`'s writes (`tempFor`) left by processes that are gone (a
process killed during a save); those of running processes are left alone. Errors are ignored. -/
def sweepTemps (f : System.FilePath) : IO Unit := do
  let some d := f.parent | return
  let d : System.FilePath := if d.toString.isEmpty then "." else d
  let names ← try Ideil.Rt.IO.listDir d catch _ => return
  for n in names do
    let some pid := tempPid? f n | continue
    if pid == (← selfPid) then continue
    -- `kill(pid, 0)` fails for a process that is gone
    let alive ← try (discard <| Ideil.Rt.IO.sysKill pid.toUInt64 0); pure true
      catch _ => pure false
    unless alive do
      try Ideil.Rt.IO.remove (d / n) catch _ => pure ()

/-- Write `text` to `f` safely: the parent created, the text written to a fresh temporary file
beside it (`tempFor`, mode 0600, never through a link), flushed to the disk and renamed over the
file (`Rt.IO.writeDurable`); on a failure the temporary file is removed and `f` keeps its old
contents. A symlinked file is written through the link. Writes are serialised in the process
(`writeLock`), and stale temporary files of killed processes are swept (`sweepTemps`). `false` when
the write failed. -/
def writeText (f : System.FilePath) (text : String) : IO Bool := do
  writeLock.atomically do
    try
      let f : System.FilePath ←
        if ← Ideil.Rt.IO.fileExists f then pure (← canonical f.toString) else pure f
      if let some d := f.parent then Ideil.Rt.IO.mkdirAll d
      sweepTemps f
      discard <| Ideil.Rt.IO.writeDurable f text.toUTF8 (some (← tempFor f))
      return true
    catch _ => return false

end Ideil.Project.ConfigDir
