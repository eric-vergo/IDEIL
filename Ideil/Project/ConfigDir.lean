/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.IO

/-!
# Settings-file plumbing

The settings files under `~/.config/ideil/` (`config`, `commands`, `scratch`, `theme.conf`,
`sessions/`, `recent`, `projects`) each take an `IDEIL_*` override, can be switched `off`, and are
read and written the same way. Each owning module keeps its own API (`Config.load`,
`Session.save`, …) and its `disabled` ref (set by the test mains); the shared parts live here.

**The per-file rules** (pinned by tests; do not unify them):

| File | Variable | `off` | empty value | other words |
|---|---|---|---|---|
| `config` | `IDEIL_CONFIG` | none | the default path | — |
| `commands` | (beside `config`) | with `config` | with `config` | — |
| `scratch` | `IDEIL_SCRATCH_HISTORY` | none | the default path | — |
| `sessions/` | `IDEIL_SESSION` | none | the default path | — |
| `theme.conf` | `IDEIL_THEME` | none | the default path | `light`, `dark`: the default path |
| `recent` | `IDEIL_RECENT` | none | **off** | — |
| `projects` | (beside `recent`) | with `recent` | **off** | — |
| blueprint cache | `IDEIL_BLUEPRINT_CACHE` | none | see below | — |

The blueprint cache directory (`BlueprintCache.dirFor`) for an empty value is `IDEIL_CONFIG`'s
sibling `blueprint-cache/`, else the platform cache directory.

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

/-- The settings file `name` for an override value `env` and `$HOME` (`none`: off, or no `HOME`
for the default): `off` is off; an empty value is the default path (`emptyIsOff`: off instead);
a value in `defaultWords` is the default path; anything else is the path itself. -/
def resolve (env home : Option String) (name : String) (emptyIsOff : Bool := false)
    (defaultWords : List String := []) : Option System.FilePath :=
  let dflt := home.map fun h => configHome h / name
  match env with
  | some "off" => none
  | some v => if v.isEmpty then (if emptyIsOff then none else dflt)
              else if defaultWords.contains v then dflt else some v
  | none => dflt

/-- `p`'s real path (`realpath(3)`: symlinks resolved, `/tmp/…` and `/private/tmp/…` one
spelling), or `p` as given when that fails (a path that does not exist). -/
def canonical (p : String) : IO String := do
  try return (← IO.FS.realPath p).toString catch _ => return p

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
