/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Backend

/-!
# Screen → backend calls

`Screen.diff` (shared with the terminal's `Ansi.frame`) gives the changed runs of
each row; each run is split at style changes, so one `drawRun` call covers a
maximal stretch of equal style. A run with `eol` (clear to end of line) is
followed by a blank run up to the right edge. Decorations (WP3-U1) are sent as `decoClear` and
then every `Deco` only when they differ from the previous frame's (on a repaint: when there are any).
-/

namespace IdeilGui

open Ideil.Term

/-- One backend draw call. -/
inductive Op where
  | run (col row : Nat) (text : String) (style : Style)
  | cursor (col row : Nat)
  /-- WP3-U1: forget the stored decorations (always followed by the frame's `deco`s). -/
  | decoClear
  | deco (d : Deco)
  /-- Round 4 C3: forget the stored images (always followed by the frame's `image`s). -/
  | imageClear
  | image (d : ImageDraw)
  /-- Round 5 V1: forget the stored chrome ops (always followed by the frame's `chrome`s). -/
  | chromeClear
  | chrome (c : ChromeOp)
  /-- Round 5 V3: the canvas tiles (sent when they change). -/
  | tiles (ts : Array Nat)
  /-- Round 5 V3: the cursor at a window point. -/
  | cursorPt (x y : Nat)
deriving Repr, BEq, Inhabited

/-- Split a run of cells starting at `col` into same-style pieces. A wide glyph gets its
own pieces: first the blank continuation cell (`col + 1`), then the 1-codepoint glyph run,
so the backend paints the continuation's background before the glyph that overhangs it.
Continuation cells are otherwise skipped. -/
def splitRun (row col : Nat) (cells : Array Cell) : Array Op := Id.run do
  let mut out : Array Op := #[]
  let mut i := 0
  while i < cells.size do
    let cell := cells[i]!
    let st := cell.style
    if cell.cont then
      -- a stray continuation (its glyph is outside the run): paint it blank
      out := out.push (.run (col + i) row " " st)
      i := i + 1
    else if charWidth cell.ch == 2 then
      let contSt := match cells[i + 1]? with
        | some c => if c.cont then c.style else st
        | none => st
      out := out.push (.run (col + i + 1) row " " contSt)
      out := out.push (.run (col + i) row (String.singleton cell.ch) st)
      i := i + (if (cells[i + 1]?.map (·.cont)).getD false then 2 else 1)
    else
      let mut j := i
      let mut text := ""
      while j < cells.size && cells[j]!.style == st && !cells[j]!.cont &&
          charWidth cells[j]!.ch != 2 do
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
      -- F-A (QA6-A03): the old glyph's ink may also have reached the left neighbour (a `●`
      -- is wider than its cell): repaint that unchanged cell first
      if prev.isSome && col > 0 && !(scr.get row (col - 1)).cont &&
          charWidth (scr.get row (col - 1)).ch != 2 then
        out := out ++ splitRun row (col - 1) #[scr.get row (col - 1)]
      out := out ++ splitRun row col cells
      let endCol := col + cells.size
      if eol && endCol < scr.cols then
        out :=
          out.push (.run endCol row (String.ofList (List.replicate (scr.cols - endCol) ' ')) {})
      -- F-A (QA6-A03): a glyph's ink can overhang into the cell on its right (`●`, wide
      -- symbols); when a cell is repainted, repaint its unchanged right neighbour too, so the old
      -- glyph's sliver goes (only in a diff: a full repaint covers every cell anyway)
      else if prev.isSome && endCol < scr.cols && !(scr.get row endCol).cont then
        out := out ++ splitRun row endCol #[scr.get row endCol]
  -- WP3-U1: the backend keeps the decorations and replays them every frame; resend on change.
  -- F-A (QA6-A12): a full repaint (`prev = none`: zoom, Ctrl-B's layout change, a lost canvas)
  -- always clears them, since the backend may still hold the previous frame's lines
  if (match prev with | some p => p.decos != scr.decos | none => true) then
    out := out.push .decoClear
    for d in scr.decos do out := out.push (.deco d)
  -- round 4 C3: images likewise (the backend keeps and replays them)
  if (match prev with | some p => p.images != scr.images | none => true) then
    out := out.push .imageClear
    for d in scr.images do out := out.push (.image d)
  -- round 5 V1: the pixel chrome likewise
  if (match prev with | some p => p.chrome != scr.chrome | none => true) then
    out := out.push .chromeClear
    for c in scr.chrome do out := out.push (.chrome c)
  -- round 5 V3: the tiles likewise
  if (match prev with | some p => p.tiles != scr.tiles | none => !scr.tiles.isEmpty) then
    out := out.push (.tiles scr.tiles)
  match scr.cursorPt with
  | some (x, y) => out := out.push (.cursorPt x y)
  | none =>
    if let some (r, c) := scr.cursor then
      out := out.push (.cursor c r)
  return out

/-- Round 5 V1: one chrome op as backend calls. -/
def drawChrome (b : Backend) : ChromeOp → IO Unit
  | .rect x y w h col r a => do
    let c ← b.resolveColor col a false
    if r == 0 then b.drawRectPx x y w h c else b.drawRoundRectPx x y w h r c
  | .stroke x y w h col t r a => do b.strokeRectPx x y w h r t (← b.resolveColor col a false)
  | .line x0 y0 x1 y1 col t a => do b.drawLinePx x0 y0 x1 y1 t (← b.resolveColor col a false)
  | .text x y t size col wt a => do b.drawUiText x y t size (← b.resolveColor col a true) wt
  | .icon cp x y size col a => do b.drawIcon cp x y size (← b.resolveColor col a true)
  | .clip x y w h => b.clipPx x y w h
  | .unclip => b.unclipPx
  | .tiles => b.chromeTilesMark  -- round 5 V3
  -- round 5 V4
  | .shadow x y w h col r blur a => do b.shadowPx x y w h r blur (← b.resolveColor col a false)
  | .image p x y w h => b.drawImagePx p x y w h  -- round 6 A1b

/-- Draw one frame of `scr` on `b`, given the previously presented frame. Round 6 A4: `live` ends it
with `drawOnly` (a frame drawn from inside a window resize: no event poll) instead of `endFrame`. -/
def frame (b : Backend) (prev : Option Screen) (scr : Screen) (live : Bool := false) : IO Unit := do
  let lost ← b.beginFrame
  -- a repaint without decorations still has to drop the ones the backend keeps
  if lost && scr.decos.isEmpty && prev.any (!·.decos.isEmpty) then b.decoClear
  if lost && scr.images.isEmpty && prev.any (!·.images.isEmpty) then b.imageClear  -- C3
  if lost && scr.chrome.isEmpty && prev.any (!·.chrome.isEmpty) then b.chromeClear  -- V1
  for op in plan (if lost then none else prev) scr do
    match op with
    | .run c r t st => b.drawRun c r t st
    | .cursor c r => b.drawCursor c r
    | .decoClear => b.decoClear
    | .deco d => b.drawDeco d
    | .imageClear => b.imageClear
    | .image d => b.drawImage d
    | .chromeClear => b.chromeClear  -- round 5 V1
    | .chrome c => drawChrome b c
    | .tiles ts => b.setTiles ts  -- round 5 V3
    | .cursorPt x y => b.drawCursorPt x y
  if live then b.drawOnly else b.endFrame

end IdeilGui
