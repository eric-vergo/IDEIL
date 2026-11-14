/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.IO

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

**Writes**: every settings file is written whole to `<file>.tmp` and renamed
over the file, so a reader (or a crash) never sees half a file; a file that is a symlink is
written through it (the link's target is replaced, the link stays). Read errors give `none`; the
session file's own corrupt-file rule (moved aside to `.bad`) stays in `Project/Session.lean`.

## References

* `LeanTests/R6B2Helpers.lean`: the tests that pin the per-file rules.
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
  let cwd ← IO.currentDir
  let abs := if p.isAbsolute then p else cwd / p
  let mut d := abs
  let mut rest : List String := []
  for _ in [0:64] do
    if ← d.pathExists then break
    match d.parent, d.fileName with
    | some up, some name => if up == d then break else rest := name :: rest; d := up
    | _, _ => break
  let base ← canonical d.toString
  return rest.foldl (fun (acc n : String) => (System.FilePath.mk acc / n).toString) base

/-- The text of `f`; `none` when it does not exist or cannot be read. -/
def readText? (f : System.FilePath) : IO (Option String) := do
  try
    unless ← Ideil.Rt.IO.fileExists f do return none
    return some (← Ideil.Rt.IO.readFile f)
  catch _ => return none

/-- Write `text` to `f` atomically (the parent created, `<file>.tmp` renamed over the file; a
symlinked file is written through the link); `false` when that failed. -/
def writeText (f : System.FilePath) (text : String) : IO Bool := do
  try
    let f : System.FilePath ←
      if ← Ideil.Rt.IO.fileExists f then pure (← canonical f.toString) else pure f
    if let some d := f.parent then Ideil.Rt.IO.mkdirAll d
    let tmp : System.FilePath := f.toString ++ ".tmp"
    Ideil.Rt.IO.writeFile tmp text
    Ideil.Rt.IO.rename tmp f
    return true
  catch _ => return false

end Ideil.Project.ConfigDir
