/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.IO
import Ideil.Project.ConfigDir

/-!
# Scratchpad history file

`~/.config/ideil/scratch` holds the scratchpad's command history: one command per line, oldest
first, at most `histMax` (200); a newline inside a command (code put there by a book's
"Open in Scratchpad" link) is written as U+2028 LINE SEPARATOR and read back as a newline.
`IDEIL_SCRATCH_HISTORY=<path>` uses another file, `IDEIL_SCRATCH_HISTORY=off` reads and writes
nothing (the pty harness, the GUI drive script and the test bundle default); the test executables
set `disabled`. Read by the shell's
`AppJob.loadScratchHistory` when the scratchpad is first opened, written by
`AppJob.saveScratchHistory` after every command (tiny, synchronous).
-/

namespace Ideil.Project.ScratchFile

/-- The file in the settings directory `dir` (`ConfigDir.dir`); `none` with
`IDEIL_SCRATCH_HISTORY=off` or no directory. -/
def pathIn (env : Option String) (dir : Option System.FilePath) : Option System.FilePath :=
  ConfigDir.resolveIn env dir "scratch"

/-- The file to read and save in the default directory of `$HOME`; `none` with
`IDEIL_SCRATCH_HISTORY=off` or no `HOME`. -/
def pathFor (env home : Option String) : Option System.FilePath :=
  ConfigDir.resolve env home "scratch"

/-- Set by the test executables (they cannot set `IDEIL_SCRATCH_HISTORY=off` for themselves):
no history file is read or written. -/
initialize disabled : IO.Ref Bool ← IO.mkRef false

/-- The history file in use, from the environment (`none`: off, or `disabled` is set). -/
def path : IO (Option System.FilePath) := do
  if ← disabled.get then return none
  return pathIn (← IO.getEnv "IDEIL_SCRATCH_HISTORY") (← ConfigDir.dir)

/-- Entries kept (the newest). -/
def histMax : Nat := 200

/-- How a newline inside a command is written in the file (U+2028 LINE SEPARATOR). -/
def lineSep : Char := '\u2028'

/-- Parse the file: non-empty lines, no duplicates (the later occurrence wins), the last
`histMax`; oldest first; `lineSep` back to a newline. -/
def parse (text : String) : Array String := Id.run do
  let mut out : Array String := #[]
  for l in text.splitOn "\n" do
    let c := (l.trimAsciiEnd.toString).map fun ch => if ch == lineSep then '\n' else ch
    if c.trimAscii.isEmpty then continue
    out := (out.filter (· != c)).push c
  return out.extract (out.size - min out.size histMax) out.size

/-- The text of `lines` (one per line, the last `histMax`; a newline in one as `lineSep`). -/
def render (lines : Array String) : String :=
  let ls := lines.extract (lines.size - min lines.size histMax) lines.size
  String.join (ls.toList.map fun l => l.map (fun ch => if ch == '\n' then lineSep else ch) ++ "\n")

/-- The history saved in `f` (`#[]` when absent or unreadable). -/
def loadFrom (f : System.FilePath) : IO (Array String) := do
  let t? ← ConfigDir.readText? f ConfigDir.smallCap "the scratchpad's history starts empty"
  return (t?.map parse).getD #[]

/-- Write `lines` to `f`; `false` when the write failed. -/
def saveTo (f : System.FilePath) (lines : Array String) : IO Bool := do
  ConfigDir.writeText f (render lines)

/-- The saved history (`#[]` when off, absent or unreadable). -/
def load : IO (Array String) := do
  let some f ← path | return #[]
  loadFrom f

/-- Write `lines`; `false` when off or the write failed. -/
def save (lines : Array String) : IO Bool := do
  let some f ← path | return false
  saveTo f lines

end Ideil.Project.ScratchFile
