import Ideil.Rt.IO
import Ideil.UI.ThemeSpec

/-!
# Theme file (WP3-U10a)

`~/.config/ideil/theme.conf` holds a `ThemeSpec` in the text format of `ThemeSpec.toLines`
(`docs/THEMES.md`). `IDEIL_THEME` picks the start theme:

* unset: the file if it exists, else the built-in Dark+;
* `off`: the built-in Dark+, no file is read (the pty harness default);
* `dark` / `light`: that preset (the file, if any, is still offered as "Custom");
* anything else: a path to read instead of the default file (and to save to).

The built-in Dark+ is `none`: each shell then picks its own variant (`State.darkPreset`: the
GUI's chrome, the 16-colour tokens). Read synchronously at launch (`initialState`); saved by
the shell's `Cmd.io (.saveTheme spec)` job.
-/

namespace Ideil.Project.ThemeFile

open Ideil.UI

/-- The file to read and save: `IDEIL_THEME`'s path, else `~/.config/ideil/theme.conf`; `none`
with `IDEIL_THEME=off` or no `HOME`. -/
def pathFor (env home : Option String) : Option System.FilePath :=
  match env with
  | some "off" => none
  | some "light" | some "dark" | some "" | none =>
    home.map fun h => (h : System.FilePath) / ".config" / "ideil" / "theme.conf"
  | some p => some p

def path : IO (Option System.FilePath) :=
  return pathFor (← IO.getEnv "IDEIL_THEME") (← IO.getEnv "HOME")

/-- The spec in `f`, if it can be read. -/
def read? (f : System.FilePath) : IO (Option ThemeSpec) := do
  try
    unless ← Ideil.Rt.IO.fileExists f do return none
    return some (ThemeSpec.ofText (← Ideil.Rt.IO.readFile f))
  catch _ => return none

/-- `(start, custom)` for an `IDEIL_THEME` value: the theme to start with (`none` = the
built-in Dark+) and the file's spec (the "Custom (theme.conf)" entry). -/
def choose (env home : Option String) : IO (Option ThemeSpec × Option ThemeSpec) := do
  let file ← match pathFor env home with
    | some f => read? f
    | none => pure none
  match env with
  | some "off" | some "dark" => return (none, file)
  | some "light" => return (some ThemeSpec.light, file)
  | _ => return (file, file)

/-- `choose` with the process environment. -/
def load : IO (Option ThemeSpec × Option ThemeSpec) := do
  choose (← IO.getEnv "IDEIL_THEME") (← IO.getEnv "HOME")

/-- Write `sp` to the theme file; `false` when there is none (`IDEIL_THEME=off`) or the write
failed. -/
def save (sp : ThemeSpec) : IO Bool := do
  let some f ← path | return false
  try
    if let some d := f.parent then Ideil.Rt.IO.mkdirAll d
    Ideil.Rt.IO.writeFile f sp.complete.toText
    return true
  catch _ => return false

/-- WP3-U10b: the theme editor's Save: `save`, or with `IDEIL_THEME=off` the default file
`~/.config/ideil/theme.conf` (the editor always has somewhere to write). -/
def saveHome (sp : ThemeSpec) : IO Bool := do
  let home ← IO.getEnv "HOME"
  let f? := match pathFor (← IO.getEnv "IDEIL_THEME") home with
    | some f => some f
    | none => pathFor none home
  let some f := f? | return false
  try
    if let some d := f.parent then Ideil.Rt.IO.mkdirAll d
    Ideil.Rt.IO.writeFile f sp.complete.toText
    return true
  catch _ => return false

end Ideil.Project.ThemeFile
