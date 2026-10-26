import Ideil.Rt.IO
import Ideil.UI.Config

/-!
# UI config file (WP3-U9)

`~/.config/ideil/config` holds a `UIConfig` (`Ideil/UI/Config.lean`): pane widths, the panel
height and which panes are shown. `IDEIL_CONFIG` overrides the path; `IDEIL_CONFIG=off` reads and
writes nothing (the pty harness default). Read synchronously at launch (`initialState`); written
by the shell's `Cmd.io (.saveConfig cfg)` job, which the reducer sends 2 s after the last change.
-/

namespace Ideil.Project.Config

open Ideil.UI

/-- The file to read and save; `none` with `IDEIL_CONFIG=off` or no `HOME`. -/
def pathFor (env home : Option String) : Option System.FilePath :=
  match env with
  | some "off" => none
  | some "" | none => home.map fun h => (h : System.FilePath) / ".config" / "ideil" / "config"
  | some p => some p

/-- Set by the test executables (they cannot set `IDEIL_CONFIG=off` for themselves): no config
file is read or written. -/
initialize disabled : IO.Ref Bool ← IO.mkRef false

def path : IO (Option System.FilePath) := do
  if ← disabled.get then return none
  return pathFor (← IO.getEnv "IDEIL_CONFIG") (← IO.getEnv "HOME")

/-- `none`: no config file in use (`off`); `some none`: in use but absent or unreadable. -/
def load : IO (Option (Option UIConfig)) := do
  let some f ← path | return none
  try
    unless ← Ideil.Rt.IO.fileExists f do return some none
    return some (some (UIConfig.ofText (← Ideil.Rt.IO.readFile f)))
  catch _ => return some none

/-- Write `c`; `false` when there is no file (`off`) or the write failed. F-4 (QA6-407): also
the path it used (for the message), `""` with `off`. -/
def save (c : UIConfig) : IO (Bool × String) := do
  let some f ← path | return (false, "")
  try
    if let some d := f.parent then Ideil.Rt.IO.mkdirAll d
    Ideil.Rt.IO.writeFile f c.toText
    return (true, f.toString)
  catch _ => return (false, f.toString)

end Ideil.Project.Config
