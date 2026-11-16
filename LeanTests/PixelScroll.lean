/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.PixelHitPath
import LeanTests.Support.Check
import LeanTests.Support.Events

/-!
# Pixel scrolling in the editor

Run from `LeanTests/Gui.lean`'s `main` (`docs/decisions/WP7-FE12-pixel-scroll.md`). A text tab with
pixel chrome scrolls by whole points, as VS Code's editor does: its position is `scrollLine` rows of
the cell height and `scrollSub` hundredths of a point below them; the first row is drawn that far
above the text area's top and the row after the text shows at its bottom. Checked on a 1440 × 900
point scene with 18 point rows:

1. **distance**: a notch is 50 points, five in one frame 250, a hundred 0.1-step precise deltas
   125 (1.25 points a point), Option a notch 250; a stream of 240 notches moves monotonically and
   the position is always rows and the part of a row below them; a recorded trackpad swipe with its
   momentum tail replayed at 60 and at 120 frames a second travels the same distance;
2. **frame**: the pane's points under the text area's whole rows show the next line in part, at
   rest too (VS Code's); at rest and at every offset of one row height the editor is drawn by ops
   before the tiles marker (its rectangle, whole rows and those points, as the clip, its rows at the
   exact sub-point origin, the rows after the text under them: two where the offset and the points
   reach the second) and those rows' cells are in `Screen.extra`;
3. **hit**: a press on any visible part of any drawn row, at every offset of one row height, puts
   the caret on the line drawn there (through the shell's hit map, `remapMouse`), the partly shown
   bottom rows included, and scrolls a line shown in part whole into view (VS Code's reveal; a
   whole line does not move); the hit map gives the drawn row's cell;
4. **follow**: the caret (a clipped op on a row shown in part, the cursor elsewhere), a text
   cell's point, the formula images (their clip stays the text area) and the sliders (they do not
   move); a key reveals a caret on the row moved up under the top; the terminal UI scrolls by lines;
5. **the canvas row**: `Screen.extra`'s cells are drawn after the grid's, and painted back from the
   grid when they go.
-/

namespace PixelScroll

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-- Three hundred short lines. -/
def text : String := "\n".intercalate ((List.range 300).map fun i => s!"def v{i} : Nat := {i}")

/-- The scene: one Lean tab, 1440 × 900 points, rows of 18 points, the caret at the start. -/
def base : State := PixelHitPath.scene 1440 900 #["/w/a.lean"] (text := text)

/-- `s` scrolled by `pt` points from where it is, then settled. -/
def by_ (s : State) (pt : Int) : State := PixelHitPath.settle (s.scrollByPt pt)

/-- A wheel event over the text, down, of `amount` hundredths of a step (0: a notch). -/
def wheel (s : State) (amount : Nat := 0) (alt := false) : Event :=
  let l := layout s
  .mouse { kind := .wheelDown, col := l.text.x + 3, row := l.text.y + 2, amount, mods := { alt } }

/-- Events through the reducer, settled after each (one frame each). -/
def frames (s : State) (fs : List (List Event)) : State :=
  fs.foldl (fun s es => PixelHitPath.runE s es) s

/-- The editor tile of the layout. -/
def editorTile (s : State) : Option (PxLayout × PxTile) := do
  let p ← (layout s).px
  let t ← p.tiles.find? (·.name == "editor")
  return (p, t)

/-- The composed frame. -/
def frameOf (s : State) : Screen := PxFrame.screen s (render s s.cols s.rows)

/-- Part 1: distances. -/
def distance (check : Check) : IO Unit := do
  let d (s : State) (es : List Event) : Int :=
    Int.ofNat (PixelHitPath.runE s es).scrollPos - Int.ofNat s.scrollPos
  check "pixel scroll: one notch is 50 points" (d base [wheel base] == 5000)
    s!"{d base [wheel base]}"
  check "pixel scroll: five notches in one frame are 250 points"
    (d base (List.replicate 5 (wheel base)) == 25000) ""
  check "pixel scroll: a hundred 0.1-step precise deltas are 125 points (1.25 a point)"
    (d base (List.replicate 100 (wheel base 10)) == 12500)
    s!"{d base (List.replicate 100 (wheel base 10))}"
  check "pixel scroll: Option makes a notch 250 points"
    (d base [wheel base (alt := true)] == 25000) ""
  -- a stream: monotone, and always rows of the cell height and the part of a row below them
  let (_, ok, mono) := (List.range 240).foldl (init := (base, true, true)) fun (s, ok, mono) _ =>
    let s' := PixelHitPath.runE s [wheel s]
    let rh := s'.rowHund
    (s', ok && s'.scrollSub < rh && s'.scrollPos == s'.scrollLine * rh + s'.scrollSub,
      mono && s'.scrollPos ≥ s.scrollPos)
  check "pixel scroll: a 240-notch stream moves monotonically, rows and a part of a row"
    (ok && mono)
    s!"{ok} {mono}"
  -- a recorded trackpad swipe (hundredths of a step: GLFW's tenth of a point) with its momentum
  -- tail, replayed one event a frame (120 Hz) and two a frame (60 Hz)
  let swipe : List Nat := [30, 60, 90, 120, 150, 150, 120, 100, 80, 64, 51, 41, 33, 26, 21, 17, 13,
    11, 9, 7, 5, 4, 3, 2, 2, 1, 1, 1, 1, 1]
  let at120 := frames base (swipe.map fun a => [wheel base a])
  let rec pairs : List Nat → List (List Event)
    | a :: b :: rest => [wheel base a, wheel base b] :: pairs rest
    | [a] => [[wheel base a]]
    | [] => []
  let at60 := frames base (pairs swipe)
  -- the exact distance: 1.25 points a point, a tenth of a point a hundredth of a step
  let exact := swipe.foldl (· + ·) 0 * 125 / 10
  check "pixel scroll: a trackpad trace travels the same distance at 60 and at 120 Hz"
    (at60.scrollPos == at120.scrollPos &&
      (if at120.scrollPos ≥ exact then at120.scrollPos - exact else exact - at120.scrollPos) < 100)
    s!"60 Hz {at60.scrollPos} 120 Hz {at120.scrollPos} exact {exact}"

/-- Whether the frame's tiles (`Screen.tiles`) show the cell rectangle `src`. -/
def inTiles (scr : Screen) (src : Rect) : Bool :=
  (List.range (scr.tiles.size / 6)).any fun k =>
    let n (i : Nat) := scr.tiles[6 * k + i]!
    (⟨n 0, n 1, n 2, n 3⟩ : Rect) == src

/-- Part 2: the frame. -/
def frame (check : Check) : IO Unit := do
  let s0 := by_ base (18 * 3)
  let some (p, t) := editorTile s0 | check "pixel scroll: an editor tile" false ""
  let r := p.tileRect t
  let h := (layout s0).text.h
  let status := p.rowY.size - 1
  -- the 900 point window leaves points under the text area's whole rows: the row after them is
  -- drawn there in part at rest too, as VS Code draws the line its view cuts
  check "pixel scroll: the editor's pane has points under its whole rows (less than a row)"
    (t.tail > 0 && t.tail < 1800 && r.h == (h * 1800 + t.tail) / 100) s!"{t.tail}"
  let mut bad : Array String := #[]
  for k in [0:18] do
    let s := by_ s0 k
    let f := frameOf s
    let some m := f.chrome.findIdx? (· == .tiles) | bad := bad.push s!"{k}: no marker"
    let under := f.chrome.extract 0 m
    let ya : Int := Int.ofNat (t.y * 100 + t.src.h * 1800) - k * 100
    -- a second row after the text when the offset and the points under the rows reach into it
    let two := k * 100 + t.tail > 1800
    let want : Array ChromeOp :=
      #[.clip r.x r.y r.w r.h, .tile t.src.x t.src.y t.src.w t.src.h (t.x * 100)
          (Int.ofNat (t.y * 100) - k * 100),
        .tile t.src.x (t.src.y + t.src.h) t.src.w 1 (t.x * 100) ya] ++
      (if two then #[ChromeOp.tile t.src.x status t.src.w 1 (t.x * 100) (ya + 1800)] else #[]) ++
      #[.unclip]
    let ops := (List.range (under.size + 1 - min (under.size + 1) want.size)).any fun i =>
      under.extract i (i + want.size) == want
    let shows (row line : Nat) : Bool :=
      let lineText := s!"def v{line} : Nat := {line}"
      f.extra.any fun (rw, col, cells) =>
        rw == row && col == t.src.x &&
          ((String.ofList (cells.toList.map (·.ch))).splitOn lineText).length == 2
    let after := shows (t.src.y + h) (s.scrollLine + h) &&
      (!two || shows status (s.scrollLine + h + 1))
    if !(s.scrollSub == k * 100 && ops && !inTiles f t.src && after) then
      bad := bad.push s!"{k}: sub {s.scrollSub} ops {ops} tiles {inTiles f t.src} after {after}"
  check "pixel scroll: at rest and at every offset of a row the editor is clip, tile, the rows \
      after (one, two where the offset and the points under the rows reach the second), unclip"
    bad.isEmpty s!"{bad}"

/-- Part 3: presses at every offset of one row height on every drawn row. -/
def hits (check : Check) : IO Unit := do
  let s0 := by_ base (18 * 3)
  let some (p, t) := editorTile s0 | check "pixel scroll hit: an editor tile" false ""
  let r := p.tileRect t
  let l := layout s0
  let h := l.text.h
  -- inside the column's cell (its left edge rounds down into the cell before)
  let x := (p.tilePt t (l.text.x + 5) l.text.y).1 + 2
  let mut bad : Array String := #[]
  let mut cells : Array String := #[]
  let mut presses := 0
  let mut reveal : Array String := #[]
  let view := h * 1800 + t.tail
  for k in [0:18] do
    let s := by_ s0 k
    for row in [0:h + 2] do
      -- the part of the drawn row inside the text area
      let top := r.y * 100 + row * 1800
      let top := if top ≥ k * 100 then top - k * 100 else 0
      let y0 := max r.y ((top + 99) / 100)
      let y1 := min (r.y + r.h) ((top + 1800) / 100)
      if y1 ≤ y0 then continue
      for y in [y0, (y0 + y1) / 2, y1 - 1] do
        let hm := VM.Hit.Map.of s
        let m :=
          remapMouse hm { kind := .press, button := .left, col := 0, row := 0, pt := some (x, y) }
        let s' := (update s (.mouse m)).1
        presses := presses + 1
        if s'.buf.cur.line != s.scrollLine + row then
          bad := bad.push s!"offset {k} row {row} y {y}: line {s'.buf.cur.line}"
        -- the line pressed is drawn whole after the press (VS Code reveals it); a whole one does
        -- not move
        let top := (s.scrollLine + row) * 1800
        let whole (q : State) : Bool := top ≥ q.scrollPos && top + 1800 ≤ q.scrollPos + view
        if !whole s' || (whole s && s'.scrollPos != s.scrollPos) then
          reveal := reveal.push s!"offset {k} row {row}: {s.scrollPos} → {s'.scrollPos}"
        -- the hit map's cell: the drawn row, the last row for the part of the row after the text
        if hm.cellAt? x y true != some (l.text.x + 5, l.text.y + min row (h - 1)) then
          cells := cells.push s!"offset {k} row {row} y {y}: {hm.cellAt? x y true}"
  check s!"pixel scroll hit: a press on a drawn row lands on its line ({presses} presses)"
    (bad.isEmpty && presses > 18 * h) s!"{bad.extract 0 6}"
  check "pixel scroll hit: the hit map gives the drawn row's cell" cells.isEmpty
    s!"{cells.extract 0 6}"
  check "pixel scroll hit: a press on a line shown in part scrolls it whole into view, a press on \
      a whole line does not scroll" reveal.isEmpty s!"{reveal.extract 0 6}"

/-- The caret ops of a frame: a 2 point bar inside a clip. -/
def partCaret (f : Screen) : Option (Nat × Nat) := Id.run do
  for i in [0:f.chrome.size] do
    if let .rect x y 2 _ _ _ _ := f.chrome[i]! then
      if i > 0 && (match f.chrome[i - 1]! with | .clip .. => true | _ => false) then
        return some (x, y)
  return none

/-- Part 4: what follows the offset. -/
def follow (check : Check) : IO Unit := do
  let s0 := by_ base (18 * 3)
  let some (p, t) := editorTile s0 | check "pixel scroll follow: an editor tile" false ""
  let l := layout s0
  let first := s0.scrollLine
  let place (s : State) (line : Nat) : State :=
    PixelHitPath.settle (s.setBuf (s.buf.setCursor ⟨line, 2⟩))
  -- the caret on a middle row: the cursor, moved up by the offset
  let s := by_ (place s0 (first + 4)) 7
  let f := frameOf s
  let (cx, _) := p.tilePt t (l.text.x + 2) l.text.y
  check "pixel scroll: the caret on a whole row is the cursor, moved up with the text"
    (f.cursorPt == some (cx, t.y + 4 * 18 - 7) && partCaret f == none) s!"{f.cursorPt}"
  -- on the first row (moved up under the top) and on the row after the text: a clipped bar
  let s := by_ (place s0 first) 7
  let f := frameOf s
  check "pixel scroll: the caret on the first row, partly under the top, is a clipped bar"
    (f.cursorPt == none && partCaret f == some (cx, t.y - 7)) s!"{f.cursorPt} {partCaret f}"
  let s := by_ (place s0 (first + l.text.h)) 7
  let f := frameOf s
  check "pixel scroll: the caret on the row after the text is a clipped bar"
    (f.cursorPt == none && partCaret f == some (cx, t.y + l.text.h * 18 - 7))
    s!"{f.cursorPt} {partCaret f}"
  -- a text cell's point (the hover's and the completion's anchor) follows the offset
  let some (p7, t7) := editorTile (by_ s0 7) | check "pixel scroll: a tile" false ""
  check "pixel scroll: a text cell's point moves up with the text"
    (p7.cellPt p7.tiles (l.text.x + 1) (l.text.y + 3) ==
      ((p.tilePt t (l.text.x + 1) l.text.y).1, t7.y + 3 * 18 - 7))
    s!"{p7.cellPt p7.tiles (l.text.x + 1) (l.text.y + 3)}"
  -- a key reveals the caret on the first row; one on a whole row keeps the offset
  let s := by_ (place s0 first) 7
  let s' := PixelHitPath.runE s [.key .right {}]
  check "pixel scroll: a key reveals a caret on the row moved up under the top"
    (s.scrollSub == 700 && s'.scrollSub == 0 && s'.scrollLine == first) s!"{s'.scrollSub}"
  let s := by_ (place s0 (first + 4)) 7
  let s' := PixelHitPath.runE s [.key .right {}]
  check "pixel scroll: a key with the caret on a whole row keeps the offset"
    (s'.scrollSub == 700 && s'.scrollLine == first) s!"{s'.scrollSub}"
  -- the sliders keep the text area's track; the editor's thumb follows the part of a row (its
  -- exact share of the position, as VS Code's slider), monotonically, at its size
  let sl0 := PxScroll.sliders s0
  let sl7 := PxScroll.sliders (by_ s0 7)
  let ys := (List.range 37).map fun (k : Nat) =>
    ((PxScroll.sliders (by_ s0 (Int.ofNat k))).find? (·.pane == .editor)).map (·.thumb)
  let mono := (ys.zip ys.tail).all fun (a, b) => match a, b with
    | some a, some b => a.y ≤ b.y && a.h == b.h | _, _ => false
  check "pixel scroll: the sliders keep their tracks; the editor's thumb follows the part of a row"
    (sl0.map (·.band) == sl7.map (·.band) && mono &&
      (ys.head?.join.map (·.y)) != (ys.getLast?.join.map (·.y))) s!"{ys.map (·.map (·.y))}"
  -- the formulas follow, their clip stays the text area
  let m0 := PixelHitPath.mathScene 1440 900
  let m7 := by_ m0 7
  let glyphs (s : State) : Array (Int × Int × Char) :=
    (frameOf s).chrome.filterMap fun | .glyph x y c .. => some (x, y, c) | _ => none
  let (g0, g7) := (glyphs m0, glyphs m7)
  -- a glyph 7 points higher (700 hundredths, on the device pixel grid)
  let moved := g7.filter fun (x, y, c) =>
    g0.any fun (x', y', c') => x' == x && c' == c && (y' - y - 700).natAbs ≤ 50
  let clips := ((frameOf m0).formulas ++ (frameOf m7).formulas).map (·.clip)
  check "pixel scroll: the formulas move up with the text, clipped to the text area"
    (g7.size > 0 && moved.size * 10 ≥ g7.size * 9 && clips.all (· == clips[0]!) &&
      m7.scrollSub == 700) s!"{g0.size} {g7.size} {moved.size} {m7.scrollSub}"
  -- the terminal UI scrolls by lines
  let tu := (State.ofDoc { buf := Buffer.ofString text } 100 30).ensureVisible
  let tl := layout tu
  let tu' := (LeanTests.Support.evs tu
    [.mouse { kind := .wheelDown, col := tl.text.x + 2, row := tl.text.y + 2 }]).1
  check "pixel scroll: the terminal UI scrolls by lines (three a notch)"
    (tu'.scrollLine == 3 && tu'.scrollSub == 0) s!"{tu'.scrollLine} {tu'.scrollSub}"

/-- Part 5: the canvas row outside the grid. -/
def canvasRow (check : Check) : IO Unit := do
  let g := Screen.blank 4 3
  let g := g.putStr 2 0 "msg!" {}
  let cells : Array Cell := "abcd".toList.toArray.map fun c => { ch := c }
  let withRow := { g with extra := #[(2, 0, cells)] }
  let ops := plan (some g) withRow
  let runs := ops.filterMap fun | .run c r t _ => some (c, r, t) | _ => none
  check "pixel scroll: the row outside the grid is drawn after the grid's cells"
    (runs.back? == some (0, 2, "abcd")) s!"{reprStr runs}"
  let back := plan (some withRow) g
  let runs := back.filterMap fun | .run c r t _ => some (c, r, t) | _ => none
  check "pixel scroll: when it goes, the grid's own cells are painted back there"
    (runs.any (· == (0, 2, "msg!"))) s!"{reprStr runs}"

/-- Every check of this module. -/
def run (check : Check) : IO Unit := do
  distance check
  frame check
  hits check
  follow check
  canvasRow check

end PixelScroll
