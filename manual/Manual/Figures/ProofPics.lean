/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Layout.SplitView
import Ideil.UI.Layout.Cells
import Ideil.UI.Wheel
import Ideil.UI.TrustPolicy
import Ideil.Core.Buffer
import PILean
import Manual.Figures.Style

/-!
# The drawing functions of the proved-property figures

The functions that draw the figures of `Manual.Figures.Proofs` from their data. Each takes the
values that the figure shows and calls the function of IDEiL that the figure is about
(`SplitView.layout`, `Layout.place`, `WheelState.distance`, `Buffer.insertChar`, `Trust.permits`,
`TrustStore.coversOne`, …) to compute what it draws. The result is a PILean diagram
(`PILean.Diagram.Diagram`): marks with exact rational coordinates (`y` up), each tagged with the
part that it shows, in the color roles of PILean's house style. PILean's site adapter draws a
diagram in the light style and in its dark twin, so the figure follows the page's theme.

A diagram is drawn by PILean's library, which PILean trusts. Thus PILean's check of a figure link
can give these figures a label: the linked theorem states the figure's value, and `figure_pins%`
states the value of each definition of IDEiL and of the manual that the value uses. This module
proves nothing about the drawing: the theorems are about the values that the figure draws.
-/

namespace IdeilManual.Figures.Proofs

open PILean PILean.Diagram
open Ideil.UI Ideil.Core

/-- The style of every diagram of this module: PILean's light house style with the manual's text
face. It has the light colours, so the site adapter also draws its dark twin. -/
def diagramStyle : Style := { fontFamily := IdeilManual.Figures.fontFamily }

/-- A mark of the part `part` with the shape `shape` in the ink `ink`. -/
def mark (part : Part) (shape : Shape) (i : Ink := .ink) : Mark := { part, shape, ink := i }

/-- The text `s` at `p`, on the side `side` of it, as a note (a text that shows no part). -/
def note (s : String) (p : QPoint) (side : Side := .center) (i : Ink := .ink) : Mark :=
  mark (.note 0) (.text s p side) i

/-- The closed rectangle from `lo` to `hi` as a dashed path. -/
def dashedRect (lo hi : QPoint) : Mark :=
  mark .guide (.path [lo, (hi.1, lo.2), hi, (lo.1, hi.2), lo] .dashed) .faint

/-- The running totals of `ns` from `acc`: the start of each element when they are laid end to
end. -/
def starts : List Nat → Nat → List Nat
  | [], _ => []
  | n :: ns, acc => acc :: starts ns (acc + n)

/-- The text of a non-negative rational number to one decimal place, rounded half up: `50`,
`2.4`. -/
def decimal (q : Rat) : String :=
  let t := (q.num.toNat * 10 + q.den / 2) / q.den
  if t % 10 == 0 then s!"{t / 10}" else s!"{t / 10}.{t % 10}"

/-! ### A split view -/

/-- The names of the three views of the split view. -/
def splitNames : List String := ["side bar", "editor", "panel"]

/-- The legend of the split view `start`: for each view, a box in its tint and its name with its
limits (`side bar 120–280`, `editor at least 200`). -/
def splitLegend (start : SplitView) : List Mark :=
  (start.items.zip splitNames).zipIdx.flatMap fun ((it, n), i) =>
    let x : Rat := (i : Rat) * 17 / 5
    let limits := match it.view.maximumSize with
      | some m => s!"{n} {it.view.minimumSize}–{m}"
      | none => s!"{n} at least {it.view.minimumSize}"
    [mark (.header 1 i) (.rect (x, 3 / 10) (x + 3 / 10, 6 / 10)) (.tint (i % 3)),
     mark (.header 1 i) (.text limits (x + 1 / 2, 9 / 20) .right)]

/-- The split view `start` laid out to each container size of `ns` by `SplitView.layout`: one row
for each size, the container dashed, each view a box in its tint with its size, and the total at
the end of the row; the legend above names the views and their limits. -/
def splitDiagram (start : SplitView) (ns : List Nat) : Diagram :=
  let row (r n : Nat) : List Mark :=
    let sv := start.layout n
    let top : Rat := -((r : Rat) * 9 / 10)
    let bot : Rat := top - 6 / 10
    let mid : Rat := top - 3 / 10
    let views := (sv.items.zip (starts sv.sizes 0)).zipIdx.flatMap fun ((it, x), i) =>
      let x0 : Rat := (x : Rat) / 100
      let x1 : Rat := ((x + it.size : Nat) : Rat) / 100
      [mark (.cell r i) (.rect (x0, bot) (x1, top)) (.tint (i % 3)),
       mark (.entry r i) (.text s!"{it.size}" ((x0 + x1) / 2, mid) .center)]
    [mark (.header 0 r) (.text s!"size {n}" (-(1 / 5), mid) .left),
     dashedRect (-(1 / 20), bot - 1 / 20) ((n : Rat) / 100 + 1 / 20, top + 1 / 20)] ++ views ++
    [note s!"= {sv.contentSize}" ((n : Rat) / 100 + 1 / 5, mid) .right (.accent 0)]
  { marks := splitLegend start ++ ns.zipIdx.flatMap fun (n, r) => row r n
    title := "A split view laid out to three sizes"
    description := "A split view of a side bar, an editor and a panel laid out to three sizes: " ++
      "; ".intercalate (ns.map fun n =>
        s!"at {n} the views get " ++ ", ".intercalate ((start.layout n).sizes.map toString) ++
          s!", together {(start.layout n).contentSize}") ++ "."
    width := 680, style := diagramStyle }

/-! ### The window's cells, split -/

/-- The box of the rectangle `rc` of the window's cells, with `y` up: row 0 at the top. -/
def cellBox (rc : Rect) : QPoint × QPoint :=
  (((rc.x : Rat), -((rc.y + rc.h : Nat) : Rat)), (((rc.x + rc.w : Nat) : Rat), -(rc.y : Rat)))

/-- The marks of the rectangle `rc`: its box in `i`, and its name in the middle when the name is
not empty. A rectangle without cells has no marks. -/
def cellMarks (k : Nat) (rc : Rect) (i : Ink) (name : String) : List Mark :=
  if rc.w == 0 || rc.h == 0 then [] else
  let (lo, hi) := cellBox rc
  mark (.cell k 0) (.rect lo hi) i ::
    (if name.isEmpty then [] else [note name ((lo.1 + hi.1) / 2, (lo.2 + hi.2) / 2)])

/-- The rectangles of the layout `cells` of a 120 × 40 window, one unit for each cell: the side bar,
the infoview and the panel, the two groups' tab bars, gutters and text areas, and the border column
between the two text areas. -/
def cellsDiagram (cells : Ideil.UI.Layout) : Diagram :=
  { marks := [mark .guide (.rect (0, -40) (120, 0)) .faint] ++
      cellMarks 0 cells.sidebar .faint "side bar" ++
      cellMarks 1 cells.infoview .faint "infoview" ++
      cellMarks 2 cells.panel .faint "panel" ++
      cellMarks 3 cells.tabBar (.accent 0) "" ++
      cellMarks 4 cells.tabBar2 (.accent 1) "" ++
      cellMarks 5 cells.gutter (.accent 0) "" ++
      cellMarks 6 cells.gutter2 (.accent 1) "" ++
      cellMarks 7 cells.text (.tint 0) "text" ++
      cellMarks 8 cells.text2 (.tint 1) "text2" ++
      cellMarks 9 cells.splitBorder (.solid 2) "" ++
      [note s!"border: column {cells.splitBorder.x}, one column wide" (0, -43) .right]
    title := "The cells of a split editor"
    description := s!"A window of 120 by 40 cells with the side bar, the infoview and the panel, \
      and the editor split in two groups: the left text area from column {cells.text.x}, \
      {cells.text.w} wide, the border at column {cells.splitBorder.x}, the right text area from \
      column {cells.text2.x}, {cells.text2.w} wide."
    width := 680, style := diagramStyle }

/-! ### The mouse wheel -/

/-- The distance of the wheel event `e` in points, by `WheelState.distance`. -/
def wheelPoints (e : Ideil.Term.Mouse) : Rat :=
  ((({} : WheelState).distance e).natAbs : Rat) / (Wheel.unitsPerPt : Rat)

/-- Bars of the distance of each named wheel event of `es` by `WheelState.distance`, in points, one
row for each event: a notch's bar in the third accent, the others in the first, with the dashed line
at 50 points. -/
def wheelDiagram (es : Array (String × Ideil.Term.Mouse)) : Diagram :=
  let pts := es.toList.map fun (n, e) => (n, wheelPoints e)
  let top : Rat := pts.foldl (fun a (_, p) => max a p) 50
  let len (p : Rat) : Rat := p * 10 / top
  let bottom : Rat := -((pts.length : Rat) * 4 / 5)
  let bars := pts.zipIdx.flatMap fun ((n, p), i) =>
    let y1 : Rat := -((i : Rat) * 4 / 5) - 1 / 10
    let y0 : Rat := y1 - 3 / 5
    [mark (.datum 0 i) (.rect (0, y0) (len p, y1)) (.tint (if n == "notch" then 2 else 0)),
     mark (.entry 0 i) (.text (decimal p) (len p + 1 / 5, (y0 + y1) / 2) .right),
     mark (.header 0 i) (.text n (-(1 / 5), (y0 + y1) / 2) .left)]
  { marks := [mark (.axis 1) (.segment (0, 1 / 5) (0, bottom)) .faint,
      mark .guide (.path [(len 50, 1 / 5), (len 50, bottom)] .dashed) (.accent 2),
      note "50 pt" (len 50, 1 / 5) .above (.accent 2)] ++ bars
    title := "The distance of mouse-wheel events"
    description := "Bars of the distance that each wheel event scrolls, in points: " ++
      ", ".intercalate (pts.map fun (n, p) => s!"{n} {decimal p}") ++ "."
    width := 600, style := diagramStyle }

/-! ### Buffer edits -/

/-- The width of a character's cell, in the units of the diagram. -/
def charWidth : Rat := 3 / 5

/-- The marks of the buffer `b` in a panel of `w` cells whose top left corner is `(0, y0)`, titled
`title` on its left: one cell for each character (row `i` of the panel is line `i` of the buffer),
the panel's frame, and the cursor as a line at its column in its line. -/
def bufferMarks (b : Buffer) (title : String) (w : Nat) (y0 : Rat) : List Mark :=
  let n := b.lines.size
  let chars := b.lines.toList.zipIdx.flatMap fun (l, i) =>
    l.toList.zipIdx.filterMap fun (c, j) =>
      if c == ' ' then none
      else some (note c.toString (((j : Rat) + 1 / 2) * charWidth, y0 - (i : Rat) - 1 / 2))
  let c := b.cur
  let x := (c.col : Rat) * charWidth
  let right : Rat := (w : Rat) * charWidth + 1 / 4
  [note title (-(1 / 2), y0 - (n : Rat) / 2) .left .faint,
   mark .guide (.rect (-(1 / 4), y0 - (n : Rat) - 1 / 4) (right, y0 + 1 / 4)) .faint] ++
  chars ++
  [mark (.vertex 0) (.segment (x, y0 - (c.line : Rat) - 1) (x, y0 - (c.line : Rat))) (.accent 2)]

/-- Buffers one under the other, each in a panel with its title, joined by arrows named by the
edits between them. -/
def editRow (bs : Array (String × Buffer)) (edits : Array String) : Diagram :=
  let w := bs.foldl (fun m (_, b) => b.lines.foldl (fun m l => max m (l.length + 1)) m) (0 : Nat)
  let h := bs.foldl (fun m (_, b) => max m b.lines.size) (0 : Nat)
  let step : Rat := (h : Rat) + 2
  let mid : Rat := (w : Rat) * charWidth / 2
  { marks := (bs.toList.zipIdx.flatMap fun ((t, b), i) => bufferMarks b t w (-(i : Rat) * step)) ++
      (edits.toList.zipIdx.flatMap fun (e, i) =>
        let y : Rat := -(i : Rat) * step - (h : Rat)
        [mark (.edge i (i + 1)) (.arrow (mid, y - 1 / 3) (mid, y - 5 / 3)) (.accent 0),
         note e (mid + 1 / 2, y - 1) .right (.accent 0)])
    title := "A buffer before and after two edits"
    description := s!"{bs.size} states of a buffer: " ++ "; then ".intercalate (bs.toList.map
      fun (t, b) => s!"{t}: lines " ++ " / ".intercalate b.lines.toList ++
        s!", cursor at line {b.cur.line + 1}, column {b.cur.col}") ++ "."
    width := 460, style := diagramStyle }

/-! ### Trust -/

/-- The marks of a check mark in a cell centred at `p`. -/
def tick (k : Nat) (p : QPoint) : Mark :=
  mark (.entry 1 k) (.polyline [(p.1 - 1 / 4, p.2), (p.1 - 1 / 12, p.2 - 1 / 5),
    (p.1 + 1 / 4, p.2 + 1 / 4)]) (.accent 0)

/-- The effects of `effects` that each trust of `trusts` permits, by `Trust.permits`: one column
for each trust, a check mark beside each effect it permits and a dash beside the others. -/
def permitsDiagram (trusts : Array (String × Trust)) (effects : Array (String × String × Effect)) :
    Diagram :=
  let rows := effects.size
  { marks := trusts.toList.zipIdx.flatMap fun ((n, t), i) =>
      let x : Rat := (i : Rat) * 8
      let allowed := effects.filter (t.permits ·.2.2)
      [mark (.header 1 i) (.rect (x, -((rows : Rat) + 3 / 2)) (x + 7, 1))
          (if t == .restricted then .accent 1 else .accent 0),
       mark (.header 1 i) (.text s!"{n}: {allowed.size} of {rows}" (x + 1 / 2, 1 / 4) .right)] ++
      effects.toList.zipIdx.flatMap fun ((name, _, e), j) =>
        let y : Rat := -((j : Rat) + 1)
        let ok := t.permits e
        [if ok then tick (i * rows + j) (x + 1, y)
         else mark (.entry 0 (i * rows + j)) (.segment (x + 3 / 4, y) (x + 5 / 4, y)) .faint,
         mark (.entry i j) (.text name (x + 2, y) .right) (if ok then .ink else .faint)]
    title := "What each trust permits"
    description := "What each trust permits: " ++ "; ".intercalate (trusts.toList.map fun (n, t) =>
      s!"{n} permits " ++ ", ".intercalate ((effects.filter (t.permits ·.2.2)).toList.map (·.1))) ++
      "."
    width := 680, style := diagramStyle }

/-- The paths of `paths` and whether the trust record `record` covers each, by
`TrustStore.coversOne`: each path in a box indented by its depth, tinted when it is covered. -/
def coversDiagram (record : String) (paths : Array String) : Diagram :=
  { marks := note s!"record {record}" (0, 1 / 2) .right ::
      paths.toList.zipIdx.flatMap fun (p, i) =>
        let ok := TrustStore.coversOne record p
        let depth : Rat := (((p.splitOn "/").length - 2 : Nat) : Rat)
        let y : Rat := -((i : Rat) * 6 / 5)
        let x : Rat := depth * 3 / 4
        [mark (.vertex i) (.rect (x, y - 1) (x + 5, y)) (if ok then .tint 0 else .faint),
         mark (.entry i 0) (.text p (x + 1 / 4, y - 1 / 2) .right),
         mark (.entry i 1)
           (.text (if ok then "covered" else "not covered") (17 / 2, y - 1 / 2) .right)
           (if ok then .accent 0 else .faint)]
    title := "The paths that a trust record covers"
    description := s!"Paths and whether the trust record {record} covers them: " ++
      ", ".intercalate (paths.toList.map fun p =>
        s!"{p} {if TrustStore.coversOne record p then "covered" else "not covered"}") ++ "."
    width := 520, style := diagramStyle }

end IdeilManual.Figures.Proofs
