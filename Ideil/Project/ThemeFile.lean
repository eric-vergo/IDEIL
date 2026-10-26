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

/-- F (QA6-506): set by the test executables: the theme file is never read or written (as
`IDEIL_THEME=off`, and the editor's Save has nowhere to write). -/
initialize disabled : IO.Ref Bool ← IO.mkRef false

/-- `IDEIL_THEME`, or `off` while `disabled`. -/
def themeEnv : IO (Option String) := do
  if ← disabled.get then return some "off"
  IO.getEnv "IDEIL_THEME"

def path : IO (Option System.FilePath) := do
  return pathFor (← themeEnv) (← IO.getEnv "HOME")

/-- The spec in `f`, if it can be read. -/
def read? (f : System.FilePath) : IO (Option ThemeSpec) := do
  try
    unless ← Ideil.Rt.IO.fileExists f do return none
    return some (ThemeSpec.ofText (← Ideil.Rt.IO.readFile f))
  catch _ => return none

/-- F-4 (QA6-413): the message about the theme file's ignored lines, once at launch (`none`:
no file, or every line read). -/
def badLinesReport (env home : Option String) : IO (Option String) := do
  let some f := pathFor env home | return none
  try
    unless ← Ideil.Rt.IO.fileExists f do return none
    let (_, bad) := ThemeSpec.ofTextReport (← Ideil.Rt.IO.readFile f)
    return ThemeSpec.badLinesMessage (f.fileName.getD f.toString) bad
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
  choose (← themeEnv) (← IO.getEnv "HOME")

/-- Write `sp` to the theme file; `false` when there is none (`IDEIL_THEME=off`) or the write
failed. -/
def save (sp : ThemeSpec) : IO (Bool × String) := do
  let some f ← path | return (false, "")
  try
    if let some d := f.parent then Ideil.Rt.IO.mkdirAll d
    Ideil.Rt.IO.writeFile f sp.complete.toText
    return (true, f.toString)
  catch _ => return (false, f.toString)

/-- WP3-U10b: the theme editor's Save: `save`, or with `IDEIL_THEME=off` the default file
`~/.config/ideil/theme.conf` (the editor always has somewhere to write). -/
def saveHome (sp : ThemeSpec) : IO (Bool × String) := do
  if ← disabled.get then return (false, "")
  let home ← IO.getEnv "HOME"
  let f? := match pathFor (← IO.getEnv "IDEIL_THEME") home with
    | some f => some f
    | none => pathFor none home
  let some f := f? | return (false, "")
  try
    if let some d := f.parent then Ideil.Rt.IO.mkdirAll d
    Ideil.Rt.IO.writeFile f sp.complete.toText
    return (true, f.toString)
  catch _ => return (false, f.toString)

end Ideil.Project.ThemeFile
