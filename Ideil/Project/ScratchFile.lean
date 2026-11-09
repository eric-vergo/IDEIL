import Ideil.Rt.IO

/-!
# Scratchpad history file (round 4 B6)

`~/.config/ideil/scratch` holds the scratchpad's command history: one command per line, oldest
first, at most `histMax` (200). `IDEIL_SCRATCH_HISTORY=<path>` uses another file,
`IDEIL_SCRATCH_HISTORY=off` reads and writes nothing (the pty harness, the GUI drive script and
the test bundle default); the test executables set `disabled`. Read by the shell's
`AppJob.loadScratchHistory` when the scratchpad is first opened, written by
`AppJob.saveScratchHistory` after every command (tiny, synchronous).
-/

namespace Ideil.Project.ScratchFile

/-- The file to read and save; `none` with `IDEIL_SCRATCH_HISTORY=off` or no `HOME`. -/
def pathFor (env home : Option String) : Option System.FilePath :=
  match env with
  | some "off" => none
  | some "" | none => home.map fun h => (h : System.FilePath) / ".config" / "ideil" / "scratch"
  | some p => some p

/-- Set by the test executables (they cannot set `IDEIL_SCRATCH_HISTORY=off` for themselves):
no history file is read or written. -/
initialize disabled : IO.Ref Bool ← IO.mkRef false

def path : IO (Option System.FilePath) := do
  if ← disabled.get then return none
  return pathFor (← IO.getEnv "IDEIL_SCRATCH_HISTORY") (← IO.getEnv "HOME")

/-- Entries kept (the newest). -/
def histMax : Nat := 200

/-- Parse the file: non-empty lines, no duplicates (the later occurrence wins), the last
`histMax`; oldest first. -/
def parse (text : String) : Array String := Id.run do
  let mut out : Array String := #[]
  for l in text.splitOn "\n" do
    let c := l.trimAsciiEnd.toString
    if c.trimAscii.isEmpty then continue
    out := (out.filter (· != c)).push c
  return out.extract (out.size - min out.size histMax) out.size

/-- The text of `lines` (one per line, the last `histMax`). -/
def render (lines : Array String) : String :=
  let ls := lines.extract (lines.size - min lines.size histMax) lines.size
  String.join (ls.toList.map (· ++ "\n"))

/-- The history saved in `f` (`#[]` when absent or unreadable). -/
def loadFrom (f : System.FilePath) : IO (Array String) := do
  try
    unless ← Ideil.Rt.IO.fileExists f do return #[]
    return parse (← Ideil.Rt.IO.readFile f)
  catch _ => return #[]

/-- Write `lines` to `f`; `false` when the write failed. -/
def saveTo (f : System.FilePath) (lines : Array String) : IO Bool := do
  try
    if let some d := f.parent then Ideil.Rt.IO.mkdirAll d
    Ideil.Rt.IO.writeFile f (render lines)
    return true
  catch _ => return false

/-- The saved history (`#[]` when off, absent or unreadable). -/
def load : IO (Array String) := do
  let some f ← path | return #[]
  loadFrom f

/-- Write `lines`; `false` when off or the write failed. -/
def save (lines : Array String) : IO Bool := do
  let some f ← path | return false
  saveTo f lines

end Ideil.Project.ScratchFile
