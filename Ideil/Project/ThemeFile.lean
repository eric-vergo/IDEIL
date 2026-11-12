/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.IO
import Ideil.UI.ThemeSpec
import Ideil.Project.ConfigDir

/-!
# Theme file

`~/.config/ideil/theme.conf` holds a `ThemeSpec` in the text format of `ThemeSpec.toLines`.
`IDEIL_THEME` picks the start theme:

* unset: the file if it exists, else the built-in default theme;
* `off`: the built-in default theme, no file is read (the pty harness default);
* `dark` / `light`: that preset (the file, if any, is still offered as "Custom");
* anything else: a path to read instead of the default file (and to save to).

The built-in default is `none`: each shell then picks its own variant (`State.darkPreset`: Dark
2026 in the GUI, its terminal variant on a full-colour terminal, Dark+ on a 256-colour one, the
16-colour tokens otherwise). Read synchronously at launch (`initialState`); saved by the shell's
`Cmd.io (.saveTheme spec)` job.

## References

* `docs/THEMES.md`: the theme file format.
-/

namespace Ideil.Project.ThemeFile

open Ideil.UI

/-- The file to read and save: `IDEIL_THEME`'s path, else `theme.conf` in the settings
directory `dir` (`ConfigDir.dir`); `none` with `IDEIL_THEME=off` or no directory. -/
def pathIn (env : Option String) (dir : Option System.FilePath) : Option System.FilePath :=
  ConfigDir.resolveIn env dir "theme.conf" (defaultWords := ["light", "dark"])

/-- `pathIn` in the default directory of `$HOME` (`~/.config/ideil/theme.conf`). -/
def pathFor (env home : Option String) : Option System.FilePath :=
  ConfigDir.resolve env home "theme.conf" (defaultWords := ["light", "dark"])

/-- Set by the test executables: the theme file is never read or written (as
`IDEIL_THEME=off`, and the editor's Save has nowhere to write). -/
initialize disabled : IO.Ref Bool ← IO.mkRef false

/-- `IDEIL_THEME`, or `off` while `disabled`. -/
def themeEnv : IO (Option String) := do
  if ← disabled.get then return some "off"
  IO.getEnv "IDEIL_THEME"

/-- The theme file in use (`none`: off, or `disabled` is set); see `pathFor`. -/
def path : IO (Option System.FilePath) := do
  return pathIn (← themeEnv) (← ConfigDir.dir)

/-- The spec in `f`, if it can be read. -/
def read? (f : System.FilePath) : IO (Option ThemeSpec) := do
  return (← ConfigDir.readText? f).map ThemeSpec.ofText

/-- The message about the theme file's ignored lines, once at launch (`none`:
no file, or every line read). -/
def badLinesReport (env : Option String) (dir : Option System.FilePath) :
    IO (Option String) := do
  let some f := pathIn env dir | return none
  try
    unless ← Ideil.Rt.IO.fileExists f do return none
    let (_, bad) := ThemeSpec.ofTextReport (← Ideil.Rt.IO.readFile f)
    return ThemeSpec.badLinesMessage (f.fileName.getD f.toString) bad
  catch _ => return none

/-- `(start, custom)` for an `IDEIL_THEME` value: the theme to start with (`none` = the
built-in default, which each shell resolves) and the file's spec (the "Custom (theme.conf)"
entry). -/
def choose (env : Option String) (dir : Option System.FilePath) :
    IO (Option ThemeSpec × Option ThemeSpec) := do
  let file ← match pathIn env dir with
    | some f => read? f
    | none => pure none
  match env with
  | some "off" | some "dark" => return (none, file)
  | some "light" => return (some ThemeSpec.light, file)
  | _ => return (file, file)

/-- `choose` with the process environment. -/
def load : IO (Option ThemeSpec × Option ThemeSpec) := do
  choose (← themeEnv) (← ConfigDir.dir)

/-- Write `sp` to the theme file; `false` when there is none (`IDEIL_THEME=off`) or the write
failed. -/
def save (sp : ThemeSpec) : IO (Bool × String) := do
  let some f ← path | return (false, "")
  return (← ConfigDir.writeText f sp.complete.toText, f.toString)

/-- The theme editor's Save: exactly `save` (the file of `path`; with `IDEIL_THEME=off`, or
while `disabled`, nothing is written and the answer is `(false, "")`, which the status line
reports as "Theme not saved (no theme file …)"). It used to fall back to the default file with
`IDEIL_THEME=off`, which wrote the real home of an isolated run. -/
def saveHome (sp : ThemeSpec) : IO (Bool × String) := save sp

end Ideil.Project.ThemeFile
