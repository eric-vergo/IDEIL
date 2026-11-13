/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Where IDEiL keeps a cache

The rule IDEiL's caches share (the auto-blueprint's `IDEIL_AUTOBP`, the Library's
`IDEIL_LIBRARY`): the cache's own variable `<dir>` or `off` (no files); unset: `IDEIL_HOME=<dir>` →
`<dir>/<sub>/` (`off` → off), else `IDEIL_CONFIG=off` → off, `IDEIL_CONFIG=<file>` →
`<its directory>/<sub>/`, else `~/Library/Caches/ideil/<sub>/` on macOS
(`$XDG_CACHE_HOME/ideil/<sub>/` elsewhere). So a run with a scratch `IDEIL_HOME` or config file
keeps its caches beside them, and only a user's own run reaches the platform's cache folder.
-/

namespace Ideil.Project.CacheDir

open System

/-- The cache directory named `sub` (`none`: no files); see the module docstring. `env` is the
cache's own variable, `ideilHome` `IDEIL_HOME`, `config` `IDEIL_CONFIG`, `xdg` `XDG_CACHE_HOME`. -/
def dirFor (sub : String) (env config home xdg : Option String) (mac : Bool)
    (ideilHome : Option String := none) : Option FilePath :=
  match env with
  | some "off" => none
  | some d => if d.isEmpty then fallback else some d
  | none => fallback
where
  /-- Without the cache's own variable: `IDEIL_HOME`'s, else `fromConfig`. -/
  fallback : Option FilePath :=
    match ideilHome with
    | some "off" => none
    | some h => if h.isEmpty then fromConfig else some ((h : FilePath) / sub)
    | none => fromConfig
  /-- Without `IDEIL_HOME`: next to `IDEIL_CONFIG`'s file, else `platform`. -/
  fromConfig : Option FilePath :=
    match config with
    | some "off" => none
    | some c => if c.isEmpty then platform else some (((c : FilePath).parent.getD ".") / sub)
    | none => platform
  /-- The platform's cache folder. -/
  platform : Option FilePath :=
    if mac then home.map fun h => (h : FilePath) / "Library" / "Caches" / "ideil" / sub
    else match xdg with
      | some x =>
        if x.isEmpty then home.map fun h => (h : FilePath) / ".cache" / "ideil" / sub
        else some ((x : FilePath) / "ideil" / sub)
      | none => home.map fun h => (h : FilePath) / ".cache" / "ideil" / sub

end Ideil.Project.CacheDir
