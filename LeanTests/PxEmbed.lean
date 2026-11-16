/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.PixelHitPath
import LeanTests.Support.Check
import LeanTests.Support.Events

/-!
# Embedded frames in the composed frame

Run from `LeanTests/Gui.lean`'s `main` (`docs/decisions/WP7-FE9b-embeds.md`). A composed frame
can carry other composed frames (`Ideil.UI.Embed`, `PxFrame.screen`'s `embeds`): the theme
designer's preview of the app is one. Checked on a host of `PixelHitPath`'s scenes and a trivial
embed (one cell, one rectangle under its tiles, one text op over them, one tile):

1. **cells**: the embed's cell is written into the host grid at the host cell rectangle's corner,
   the rest of the host grid is the host's;
2. **ops**: the embed's rectangle goes straight before the host's `.tiles` marker and its text
   straight after it, each moved to the preview rectangle and inside its own `clip` / `unclip` to
   that rectangle; the host's ops around them are the host's, in order;
3. **tiles**: the host's editor tile is cut around the host cell rectangle (the pieces show
   every other cell of it, each where the tile showed it, and none a cell of the rectangle); the
   embed's tile comes last, moved by the preview's origin and re-based to the rectangle's corner;
4. **edges**: an embed without a `.tiles` marker has every op over the tiles; one without tiles
   is one tile of its grid; a grid larger than the host cell rectangle is cut to it.

Without embeds every frame is as it was: `PixelHitPath` pins the composed frames of its scenes by
digest, and the GUI goldens pin the drawn window.
-/

namespace PxEmbed

open Ideil.Core Ideil.Term Ideil.UI
open LeanTests.Support (Check)

/-- The host: a one-document GUI scene, 1440 × 900 points. -/
def host : State := PixelHitPath.scene 1440 900 #["/w/a.lean"]

/-- The embedded frame: one cell `Z`, a rectangle under its tiles, a text op over them, one tile
showing its cell 3 points right and 4 down. -/
def tiny : Screen :=
  { cols := 1, rows := 1, cells := #[#[{ ch := 'Z' }]],
    chrome := #[.rect 0 0 10 10 (.rgb 1 2 3), .tiles, .text 1 2 "hi" 12 (.rgb 4 5 6)],
    tiles := #[0, 0, 1, 1, 3, 4] }

/-- The host's layout, its pixel layout and its editor tile: the editor as a tile of the canvas
(the row its pane shows in part under its whole rows left out, `Layout.tailsFor`; a tile that
shows rows in part is drawn by ops, its pieces as the scrolled tile's). -/
def hostParts : Option (Layout × PxLayout × PxTile) := do
  let l := (layout host).tailsFor false false
  let p ← l.px
  let t ← p.tiles.find? (·.name == "editor")
  return (l, p, t)

/-- The tiles of a frame as `(src, x, y)`. -/
def tileList (scr : Screen) : Array (Rect × Nat × Nat) :=
  (List.range (scr.tiles.size / 6)).toArray.map fun k =>
    let n (i : Nat) := scr.tiles[6 * k + i]!
    (⟨n 0, n 1, n 2, n 3⟩, n 4, n 5)

/-- Cells, ops, clips and tiles of the trivial embed. -/
def trivial (check : Check) : IO Unit := do
  let some (l, p, t) := hostParts | check "embed: the host has an editor tile" false "no tile"
  let scr := render host host.cols host.rows
  let base := PxFrame.screen host scr l
  -- the host cell rectangle: two columns and a row of the editor tile, at that cell's points
  let col := t.src.x + 5
  let row := t.src.y + 2
  let (x, y) := p.tilePt t col row
  let w := 2 * p.geom.cellW / 100
  let h := p.geom.cellH / 100
  let e : Embed := { x, y, w, h, col, row, frame := tiny }
  let r := PxFrame.hostRect p.geom scr.cols scr.rows e
  check "embed: the host cell rectangle is the cells the preview covers"
    (r == ⟨col, row, 2, 1⟩) (reprStr r)
  let f := PxFrame.screen host scr l #[e]
  -- 1. cells
  check "embed: the embed's cell is written at the host cell rectangle's corner"
    ((f.get row col).ch == 'Z') s!"{(f.get row col).ch}"
  let others := (List.range scr.rows).all fun i => (List.range scr.cols).all fun j =>
    (i == row && j == col) || f.get i j == scr.get i j
  check "embed: every other cell is the host's" others ""
  -- 2. ops
  let some m := base.chrome.findIdx? (· == .tiles) | check "embed: a marker" false ""
  let under := base.chrome.extract 0 m
  let over := base.chrome.extract (m + 1) base.chrome.size
  let want := under ++
    #[.clip x y w h, .rect x y 10 10 (.rgb 1 2 3), .unclip, .tiles,
      .clip x y w h, .text (x + 1) (y + 2) "hi" 12 (.rgb 4 5 6), .unclip] ++ over
  check "embed: under-tile run before the marker, over-tile run after it, each clipped"
    (f.chrome == want) s!"{reprStr (f.chrome.extract m (m + 8))}"
  -- 3. tiles
  let ft := tileList f
  let bt := tileList base
  check "embed: the embed's tile comes last, moved and re-based"
    (ft.back? == some (⟨col, row, 1, 1⟩, x + 3, y + 4)) (reprStr ft.back?)
  let hostTiles := ft.pop
  let pieces := hostTiles.filter fun (src, _, _) => !(bt.any (·.1 == src))
  let area (q : Rect) := q.w * q.h
  check "embed: the editor tile is cut into at most four pieces"
    (0 < pieces.size && pieces.size ≤ 4 && hostTiles.size == bt.size - 1 + pieces.size)
    (reprStr pieces)
  check "embed: the pieces show every cell of the tile but the rectangle's"
    (pieces.foldl (fun a (q, _, _) => a + area q) 0 == area t.src - area r &&
      pieces.all fun (q, _, _) =>
        (List.range q.h).all fun i => (List.range q.w).all fun j =>
          t.src.contains (q.x + j) (q.y + i) && !r.contains (q.x + j) (q.y + i))
    (reprStr pieces)
  check "embed: each piece is drawn where the tile showed its cells"
    (pieces.all fun (q, px, py) => p.tilePt t q.x q.y == (px, py)) (reprStr pieces)
  check "embed: no host tile shows a cell of the rectangle"
    (hostTiles.all fun (q, _, _) =>
      !(q.x < r.x + r.w && r.x < q.x + q.w && q.y < r.y + r.h && r.y < q.y + q.h))
    (reprStr hostTiles)
  check "embed: the host's other tiles are the host's, in order"
    ((hostTiles.filter fun (src, _, _) => bt.any (·.1 == src)) == bt.filter (·.1 != t.src)) ""

/-- Embeds without a marker, without tiles, or larger than their rectangle. -/
def edges (check : Check) : IO Unit := do
  let some (l, p, t) := hostParts | check "embed edges: the host has an editor tile" false ""
  let scr := render host host.cols host.rows
  let base := PxFrame.screen host scr l
  let col := t.src.x + 1
  let row := t.src.y + 1
  let (x, y) := p.tilePt t col row
  let some m := base.chrome.findIdx? (· == .tiles) | check "embed edges: a marker" false ""
  -- no marker: every op over the tiles; no tiles: its whole grid at the origin
  let plain : Screen := { cols := 2, rows := 1, cells := #[#[{ ch := 'a' }, { ch := 'b' }]],
                          chrome := #[.rect 0 0 4 4 (.rgb 9 9 9)] }
  let e : Embed := { x, y, w := 3 * p.geom.cellW / 100, h := p.geom.cellH / 100, col, row,
                     frame := plain }
  let f := PxFrame.screen host scr l #[e]
  check "embed: without a marker every op is over the tiles"
    (f.chrome.extract 0 (m + 1) == base.chrome.extract 0 (m + 1) &&
      f.chrome.extract (m + 1) (m + 4) ==
        #[.clip x y e.w e.h, .rect x y 4 4 (.rgb 9 9 9), .unclip])
    (reprStr (f.chrome.extract m (m + 4)))
  check "embed: without tiles the whole grid is one tile at the preview's origin"
    ((tileList f).back? == some (⟨col, row, 2, 1⟩, x, y)) (reprStr (tileList f).back?)
  -- a grid wider than the rectangle (one column) is cut to it
  let narrow := { e with w := p.geom.cellW / 100 }
  let g := PxFrame.screen host scr l #[narrow]
  check "embed: a grid larger than the rectangle is cut to it"
    ((g.get row col).ch == 'a' && g.get row (col + 1) == scr.get row (col + 1) &&
      (tileList g).back? == some (⟨col, row, 1, 1⟩, x, y))
    (reprStr (tileList g).back?)

/-- Every check of this module. -/
def run (check : Check) : IO Unit := do
  trivial check
  edges check

end PxEmbed
