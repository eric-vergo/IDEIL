/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.State.Record
import Ideil.UI.FileTree

/-!
# Engine workers, as the user sees them

The supervised engine keeps one worker process per open document (`Ideil.Engine.Pool`), and
nothing stops a worker to save memory, so the memory grows with the open tabs. The status bar's
engine item shows the total (`supervised idle (pid N, K workers) rss=TM`); these functions write the
per-worker list: the item's hover in the GUI (`hoverText`) and the message of the command
*Lean: Show Engine Workers* in both shells (`message`).

## Main definitions

* `shortName`: a worker's file relative to the workspace root (else its file name).
* `totalMb`, `lines`, `hoverText`, `message`: the totals and the list.
-/

namespace Ideil.UI.EngineWorkers

/-- `file` relative to the workspace `root` when it is inside it, else its file name. -/
def shortName (root : System.FilePath) (file : String) : String :=
  let r := root.toString
  let pre := if r.endsWith "/" then r else r ++ "/"
  if !r.isEmpty && file.startsWith pre then (file.drop pre.length).toString
  else (System.FilePath.mk file).fileName.getD file

/-- The memory of the workers (MB) that have been sampled. -/
def totalMb (ws : Array EngineWorker) : Nat :=
  ws.foldl (fun t w => t + w.mb?.getD 0) 0

/-- One worker: `Wiener.lean  3104 MB` (`…` before its first sample), `(parked)` when its document
is not shown in an editor group; a project's Lean server as `Lean server: <folder>`. -/
def line (root : System.FilePath) (w : EngineWorker) : String :=
  let mb := match w.mb? with | some m => s!"{m} MB" | none => "…"
  let name := if w.server then
      s!"Lean server: {(System.FilePath.mk w.file).fileName.getD w.file}"
    else shortName root w.file
  s!"{name}  {mb}{if w.parked then " (parked)" else ""}"

/-- The heading: how many workers and their resident memory together (`ps`'s resident size of
each, added up). -/
def heading (ws : Array EngineWorker) : String :=
  let n := ws.size
  s!"{n} engine worker{if n == 1 then "" else "s"}, {totalMb ws} MB resident in total"

/-- What the total counts: the workers of a project map the same imported `.olean` files, and
those shared pages count in each worker's resident size, so the total is more than the workers
take from the machine together. -/
def sharedNote : String :=
  "Pages the workers share (the imported .olean files) count in each worker's size"

/-- The heading, then one line per worker. -/
def lines (root : System.FilePath) (ws : Array EngineWorker) : Array String :=
  #[heading ws] ++ ws.map (line root)

/-- The engine item's hover: the list (`lines`), what its total counts when several workers are
kept (`sharedNote`), then what a click does; `none` without workers (the built-in engine runs in
IDEiL's own process; the supervised engine keeps a worker per document, the external engine one
Lean server per project). -/
def hoverText (s : State) : Option String :=
  if s.engineWorkers.isEmpty then none
  else some ("\n".intercalate (lines s.tree.root s.engineWorkers).toList ++
    (if s.engineWorkers.size > 1 then s!"\n{sharedNote}" else "") ++ "\nClick: Restart Engine")

/-- The message of *Lean: Show Engine Workers*: the list on one line. -/
def message (s : State) : String :=
  if s.engineWorkers.isEmpty then
    s!"No engine workers are kept ({(s.engineLabel.splitOn " ").headD s.engineLabel} engine)"
  else
    s!"{heading s.engineWorkers}: " ++
      ", ".intercalate (s.engineWorkers.map (line s.tree.root)).toList

end Ideil.UI.EngineWorkers
