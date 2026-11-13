/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean.Data.Name

/-!
# Where the auto-blueprint data is kept

The cache directory of `Ideil.Project.AutoBlueprint`, apart from the extractor so that the test
mains can switch it off (`disabled`) without linking Lean's elaborator.

`IDEIL_AUTOBP=<dir>` or `off` (no files: the data stays in memory); unset: `IDEIL_HOME=<dir>` →
`<dir>/autobp/` (`off` → off), else `IDEIL_CONFIG=off` → off, `IDEIL_CONFIG=<file>` →
`<its directory>/autobp/`, else `~/Library/Caches/ideil/autobp/` on macOS
(`$XDG_CACHE_HOME/ideil/autobp/` elsewhere). Under it one folder per project, named by a hash of
the project root's real path (`projectDir`).
-/

namespace Ideil.Project.AutoBlueprint

open Lean System

/-- Set by the test executables: nothing is read from or written to a cache directory. -/
initialize disabled : IO.Ref Bool ← IO.mkRef false

/-- The cache directory (`none`: memory only); see the module docstring. `env` is
`IDEIL_AUTOBP`, `ideilHome` `IDEIL_HOME`, `config` `IDEIL_CONFIG`, `xdg` `XDG_CACHE_HOME`. -/
def dirFor (env config home xdg : Option String) (mac : Bool) (ideilHome : Option String := none) :
    Option FilePath :=
  match env with
  | some "off" => none
  | some d => if d.isEmpty then fallback else some d
  | none => fallback
where
  /-- Without `IDEIL_AUTOBP`: `IDEIL_HOME`'s, else `fromConfig`. -/
  fallback : Option FilePath :=
    match ideilHome with
    | some "off" => none
    | some h => if h.isEmpty then fromConfig else some ((h : FilePath) / "autobp")
    | none => fromConfig
  /-- Without `IDEIL_HOME`: next to `IDEIL_CONFIG`'s file, else `platform`. -/
  fromConfig : Option FilePath :=
    match config with
    | some "off" => none
    | some c => if c.isEmpty then platform else some (((c : FilePath).parent.getD ".") / "autobp")
    | none => platform
  /-- The platform's cache folder. -/
  platform : Option FilePath :=
    if mac then home.map fun h => (h : FilePath) / "Library" / "Caches" / "ideil" / "autobp"
    else match xdg with
      | some x =>
        if x.isEmpty then home.map fun h => (h : FilePath) / ".cache" / "ideil" / "autobp"
        else some ((x : FilePath) / "ideil" / "autobp")
      | none => home.map fun h => (h : FilePath) / ".cache" / "ideil" / "autobp"

/-- The cache directory of this process (`none`: memory only, also when `disabled` is set). -/
def dir : IO (Option FilePath) := do
  if ← disabled.get then return none
  return dirFor (← IO.getEnv "IDEIL_AUTOBP") (← IO.getEnv "IDEIL_CONFIG") (← IO.getEnv "HOME")
    (← IO.getEnv "XDG_CACHE_HOME") System.Platform.isOSX (← IO.getEnv "IDEIL_HOME")

/-- 16 hex digits of `h`. -/
def hex (h : UInt64) : String :=
  let s := String.ofList (Nat.toDigits 16 h.toNat)
  "".pushn '0' (16 - s.length) ++ s

/-- The folder of the project with canonical root `canon` in cache directory `d`. -/
def projectDir (d : FilePath) (canon : String) : FilePath := d / hex (hash canon)

/-- A module's file name in the project folder's `modules/`. -/
def moduleFileName (m : Name) : String := m.toString (escape := false) ++ ".json"

end Ideil.Project.AutoBlueprint
