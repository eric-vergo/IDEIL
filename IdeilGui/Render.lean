import IdeilGui.Backend

/-!
# Screen → backend calls

`Screen.diff` (shared with the terminal's `Ansi.frame`) gives the changed runs of
each row; each run is split at style changes, so one `drawRun` call covers a
maximal stretch of equal style. A run with `eol` (clear to end of line) is
followed by a blank run up to the right edge.
-/

namespace IdeilGui

open Ideil.Term

/-- One backend draw call. -/
inductive Op where
  | run (col row : Nat) (text : String) (style : Style)
  | cursor (col row : Nat)
deriving Repr, BEq, Inhabited

/-- Split a run of cells starting at `col` into same-style pieces. -/
def splitRun (row col : Nat) (cells : Array Cell) : Array Op := Id.run do
  let mut out : Array Op := #[]
  let mut i := 0
  while i < cells.size do
    let st := cells[i]!.style
    let mut j := i
    let mut text := ""
    while j < cells.size && cells[j]!.style == st do
      text := text.push cells[j]!.ch
      j := j + 1
    out := out.push (.run (col + i) row text st)
    i := j
  return out

/-- The draw calls turning `prev` into `scr` (`none`: repaint everything). -/
def plan (prev : Option Screen) (scr : Screen) : Array Op := Id.run do
  let ups := match prev with
    | some p => Screen.diff p scr
    | none => Screen.full scr
  let mut out : Array Op := #[]
  for u in ups do
    match u with
    | .run row col cells eol =>
      out := out ++ splitRun row col cells
      let endCol := col + cells.size
      if eol && endCol < scr.cols then
        out := out.push (.run endCol row (String.ofList (List.replicate (scr.cols - endCol) ' ')) {})
  if let some (r, c) := scr.cursor then
    out := out.push (.cursor c r)
  return out

/-- Draw one frame of `scr` on `b`, given the previously presented frame. -/
def frame (b : Backend) (prev : Option Screen) (scr : Screen) : IO Unit := do
  let lost ← b.beginFrame
  for op in plan (if lost then none else prev) scr do
    match op with
    | .run c r t st => b.drawRun c r t st
    | .cursor c r => b.drawCursor c r
  b.endFrame

end IdeilGui
