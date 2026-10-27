import Ideil.Rt.IO
import Ideil.UI.Config
import Ideil.UI.Commands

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

/-! ## Round 4 W3: the palette's recently used commands

`~/.config/ideil/commands`, the sibling of the config file (`IDEIL_CONFIG=<dir>/config` →
`<dir>/commands`): one `Command.key` per line, newest first, at most 10. Governed by
`IDEIL_CONFIG` (`off`: neither file) and `disabled` (the test mains); no env var of its own. -/

/-- The commands file beside `config` (`none`: config files off). -/
def commandsPathFor (config : System.FilePath) : System.FilePath :=
  match config.parent with
  | some d => d / "commands"
  | none => "commands"

def commandsPath : IO (Option System.FilePath) := do
  return (← path).map commandsPathFor

/-- Parse the file: known keys only, no duplicates, at most 10. -/
def parseCommands (text : String) : Array String := Id.run do
  let mut out : Array String := #[]
  for l in text.splitOn "\n" do
    let k := l.trimAscii.toString
    if out.size < 10 && (Ideil.UI.Command.ofKey? k).isSome && !out.contains k then out := out.push k
  return out

/-- The list saved in `f` (`#[]` when absent or unreadable). -/
def loadCommandsFrom (f : System.FilePath) : IO (Array String) := do
  try
    unless ← Ideil.Rt.IO.fileExists f do return #[]
    return parseCommands (← Ideil.Rt.IO.readFile f)
  catch _ => return #[]

/-- Write `keys` to `f`, one per line; `false` when the write failed. -/
def saveCommandsTo (f : System.FilePath) (keys : Array String) : IO Bool := do
  try
    if let some d := f.parent then Ideil.Rt.IO.mkdirAll d
    Ideil.Rt.IO.writeFile f (String.join (keys.toList.map (· ++ "\n")))
    return true
  catch _ => return false

/-- The saved list (`#[]` when off, absent or unreadable). -/
def loadCommands : IO (Array String) := do
  let some f ← commandsPath | return #[]
  loadCommandsFrom f

/-- Write `keys`; `false` when off or the write failed. -/
def saveCommands (keys : Array String) : IO Bool := do
  let some f ← commandsPath | return false
  saveCommandsTo f keys

end Ideil.Project.Config
