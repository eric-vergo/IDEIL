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

/-!
# The drawing functions of the proved-property figures

The functions that draw the figures of `Manual.Figures.Proofs` from their data. Each takes the
values that the figure shows and calls the function of IDEiL that the figure is about
(`SplitView.layout`, `Layout.place`, `WheelState.distance`, `Buffer.insertChar`, `Trust.permits`,
`TrustStore.coversOne`, …) to compute what it draws. The result is a PILean picture
(`PILean.Picture`) over the rational numbers: each element stands at exact coordinates (`y` up) in
the color roles of PILean's themes. PILean's site adapter draws a picture in the light and in the
dark theme, so the figure follows the page's theme.

A picture is drawn by PILean's library, which PILean trusts. Thus PILean's check of a figure link
can give these figures a label: the linked theorem states the figure's value, and `figure_pins%`
states the value of each definition of IDEiL and of the manual that the value uses. For a picture,
the check also decides with the kernel that no place is found in floating point
(`Picture.inexact`) and that no feature can hide a mark (`Picture.hidden`), and the build draws the
picture and refuses a mark that is not seen. The drawing functions keep to these rules: they fill
regions first and apart from each other, then draw lines, then texts. This module proves nothing
about the drawing: the theorems are about the values that the figure draws.
-/

namespace IdeilManual.Figures.Proofs

open PILean PILean.Picture
open Ideil.UI Ideil.Core

/-- A point of a picture of this module. -/
abbrev Pt := Rat × Rat

/-- The plain text `s` as LaTeX: a backslash before each character that LaTeX reads as a command
(`#`, `_`, `%`, `&`, `$`, `{`, `}`). -/
def texText (s : String) : String :=
  String.ofList <| s.toList.flatMap fun c =>
    if ['#', '_', '%', '&', '$', '{', '}'].contains c then ['\\', c] else [c]

/-- The plain text `s` as LaTeX in the sans-serif face, which stands for code in these pictures:
PILean's figures have no monospaced face. -/
def texCode (s : String) : String := "\\textsf{" ++ texText s ++ "}"

/-- The LaTeX text `s` in the ink `i` with its anchor `a` at `p`, without a box. -/
def textAt (s : String) (p : Pt) (a : Picture.Anchor := .mid) (i : Ink := .ink) : Elem Rat :=
  .leaf (.node "" (.pt p) s a { shape := some .plain, innerSep := some 0, textInk := some i })

/-- The LaTeX text `s` to the right of `p`. -/
def textRight (s : String) (p : Pt) (i : Ink := .ink) : Elem Rat := textAt s p .midWest i

/-- The LaTeX text `s` to the left of `p`. -/
def textLeft (s : String) (p : Pt) (i : Ink := .ink) : Elem Rat := textAt s p .midEast i

/-- The box from `lo` to `hi` with its line in the ink `i`. -/
def box (lo hi : Pt) (i : Ink) : Elem Rat := rect (.pt lo) (.pt hi) |>.stroke i

/-- The closed line around the box from `lo` to `hi`, by its points alone: PILean's check that a
fill covers no mark reads the region of a path of points. -/
def boxPath (lo hi : Pt) : Picture.Path (Coord Rat) :=
  .polyline [.pt lo, .pt (hi.1, lo.2), .pt hi, .pt (lo.1, hi.2), .pt lo]

/-- The box from `lo` to `hi` with its line in the ink `i` and its region in a tint of it. -/
def tinted (lo hi : Pt) (i : Ink) : Elem Rat :=
  draw (boxPath lo hi) |>.stroke i |>.cap .square |>.tint i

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

/-- The boxes and the texts of the legend of the split view `start`: for each view, a box in its
tint and its name with its limits (`side bar 120 to 280`, `editor at least 200`). -/
def splitLegend (start : SplitView) : List (Elem Rat) × List (Elem Rat) :=
  (((start.items.zip splitNames).zipIdx.map fun ((it, n), i) =>
    let x : Rat := (i : Rat) * 17 / 5
    let limits := match it.view.maximumSize with
      | some m => s!"{n} {it.view.minimumSize} to {m}"
      | none => s!"{n} at least {it.view.minimumSize}"
    (tinted (x, 3 / 10) (x + 3 / 10, 6 / 10) (.accent i),
      textRight limits (x + 2 / 5, 9 / 20)))).unzip

/-- The split view `start` laid out to each container size of `ns` by `SplitView.layout`: one row
for each size, the container dashed, each view a box in its tint with its size, drawn a fiftieth
inside its place so that two boxes do not touch, and the total at the end of the row; the legend
above names the views and their limits. -/
def splitPicture (start : SplitView) (ns : List Nat) : Picture Rat :=
  let legend := splitLegend start
  let gap : Rat := 1 / 50
  let row := fun (n r : Nat) =>
    let sv := start.layout n
    let top : Rat := -((r : Rat) * 9 / 10)
    let bot : Rat := top - 6 / 10
    let mid : Rat := top - 3 / 10
    let views := ((sv.items.zip (starts sv.sizes 0)).zipIdx.map fun ((it, x), i) =>
      let x0 : Rat := (x : Rat) / 100
      let x1 : Rat := ((x + it.size : Nat) : Rat) / 100
      (tinted (x0 + gap, bot + gap) (x1 - gap, top - gap) (.accent i),
        textAt s!"{it.size}" ((x0 + x1) / 2, mid))).unzip
    (views.1, [box (-(1 / 20), bot - 1 / 20) ((n : Rat) / 100 + 1 / 20, top + 1 / 20) .faint
        |>.dashed], views.2 ++ [textLeft s!"size {n}" (-(1 / 5), mid),
      textRight s!"= {sv.contentSize}" ((n : Rat) / 100 + 1 / 5, mid) (.accent 0)])
  let rows := ns.zipIdx.map fun (n, r) => row n r
  { elems := legend.1 ++ rows.flatMap (·.1) ++ rows.flatMap (·.2.1) ++ legend.2 ++
      rows.flatMap (·.2.2)
    title := "A split view laid out to three sizes"
    description := "A split view of a side bar, an editor and a panel laid out to three sizes: " ++
      "; ".intercalate (ns.map fun n =>
        s!"at {n} the views get " ++ ", ".intercalate ((start.layout n).sizes.map toString) ++
          s!", together {(start.layout n).contentSize}") ++ "."
    width := 480 }

/-! ### The window's cells, split -/

/-- The box of the rectangle `rc` of the window's cells, with `y` up (row 0 at the top), a fifth of
a cell inside its edges, so that the boxes of two rectangles side by side do not touch. -/
def cellBox (rc : Rect) : Pt × Pt :=
  (((rc.x : Rat) + 1 / 5, -((rc.y + rc.h : Nat) : Rat) + 1 / 5),
    (((rc.x + rc.w : Nat) : Rat) - 1 / 5, -(rc.y : Rat) - 1 / 5))

/-- The rectangle `rc` as the element `draw lo hi i`, or nothing for a rectangle without cells. -/
def cellShape (rc : Rect) (i : Ink) (draw : Pt → Pt → Ink → Elem Rat) : List (Elem Rat) :=
  if rc.w == 0 || rc.h == 0 then [] else [draw (cellBox rc).1 (cellBox rc).2 i]

/-- The name `name` in the middle of the rectangle `rc`, or nothing for a rectangle without
cells. -/
def cellName (rc : Rect) (name : String) : List (Elem Rat) :=
  if rc.w == 0 || rc.h == 0 then [] else
  let (lo, hi) := cellBox rc
  [textAt name ((lo.1 + hi.1) / 2, (lo.2 + hi.2) / 2)]

/-- The rectangles of the layout `cells` of a 120 × 40 window, one unit for each cell: the side bar,
the infoview and the panel, the two groups' tab bars, gutters and text areas, and the border column
between the two text areas. -/
def cellsPicture (cells : Ideil.UI.Layout) : Picture Rat :=
  { elems :=
      cellShape cells.splitBorder (.accent 2) tinted ++
      cellShape cells.text (.accent 0) tinted ++
      cellShape cells.text2 (.accent 1) tinted ++
      [box (0, -40) (120, 0) .faint] ++
      cellShape cells.sidebar .faint box ++
      cellShape cells.infoview .faint box ++
      cellShape cells.panel .faint box ++
      cellShape cells.tabBar (.accent 0) box ++
      cellShape cells.tabBar2 (.accent 1) box ++
      cellShape cells.gutter (.accent 0) box ++
      cellShape cells.gutter2 (.accent 1) box ++
      cellName cells.sidebar "side bar" ++
      cellName cells.infoview "infoview" ++
      cellName cells.panel "panel" ++
      cellName cells.text "text" ++
      cellName cells.text2 "text2" ++
      [textRight s!"border: column {cells.splitBorder.x}, one column wide" (0, -43) (.accent 2)]
    title := "The cells of a split editor"
    description := s!"A window of 120 by 40 cells with the side bar, the infoview and the panel, \
      and the editor split in two groups: the left text area from column {cells.text.x}, \
      {cells.text.w} wide, the border at column {cells.splitBorder.x}, the right text area from \
      column {cells.text2.x}, {cells.text2.w} wide."
    width := 480 }

/-! ### The mouse wheel -/

/-- The distance of the wheel event `e` in points, by `WheelState.distance`. -/
def wheelPoints (e : Ideil.Term.Mouse) : Rat :=
  ((({} : WheelState).distance e).natAbs : Rat) / (Wheel.unitsPerPt : Rat)

/-- Bars of the distance of each named wheel event of `es` by `WheelState.distance`, in points, one
row for each event: a notch's bar in the third accent, the others in the first, with a mark at 50
points above each row and below the last. The marks stand between the rows and the axis beside them,
so no bar covers one. -/
def wheelPicture (es : Array (String × Ideil.Term.Mouse)) : Picture Rat :=
  let pts := es.toList.map fun (n, e) => (n, wheelPoints e)
  let top : Rat := pts.foldl (fun a (_, p) => max a p) 50
  let len := fun (p : Rat) => p * 10 / top
  let bottom : Rat := -((pts.length : Rat) * 4 / 5)
  let low := fun (i : Nat) => -((i : Rat) * 4 / 5) - 7 / 10
  let bars := pts.zipIdx.map fun ((n, p), i) =>
    tinted (0, low i) (len p, low i + 3 / 5) (if n == "notch" then .accent 2 else .accent 0)
  let names := pts.zipIdx.flatMap fun ((n, p), i) =>
    [textRight (decimal p) (len p + 1 / 5, low i + 3 / 10),
     textLeft n (-(1 / 5), low i + 3 / 10)]
  let marks := (List.range (pts.length + 1)).map fun (i : Nat) =>
    let y : Rat := -((i : Rat) * 4 / 5)
    segment (.pt (len 50, y + 2 / 25)) (.pt (len 50, y - 2 / 25)) |>.accent 1 |>.thick
  { elems := bars ++ [segment at(-1 / 10, 1 / 5) (.pt (-1 / 10, bottom)) |>.faint] ++ marks ++ names ++
      [textAt "50 pt" (len 50, 3 / 10) .south (.accent 1)]
    title := "The distance of mouse-wheel events"
    description := "Bars of the distance that each wheel event scrolls, in points: " ++
      ", ".intercalate (pts.map fun (n, p) => s!"{n} {decimal p}") ++ "."
    width := 440 }

/-! ### Buffer edits -/

/-- The width of a character's cell, in the units of the picture. -/
def charWidth : Rat := 1 / 2

/-- The buffer `b` in a panel of `w` cells whose top left corner is `(0, y0)`, titled `title` on its
left: one cell for each character (row `i` of the panel is line `i` of the buffer), the panel's
frame, and the cursor as a line at its column in its line. -/
def bufferElems (b : Buffer) (title : String) (w : Nat) (y0 : Rat) : List (Elem Rat) :=
  let n := b.lines.size
  let chars := b.lines.toList.zipIdx.flatMap fun (l, i) =>
    l.toList.zipIdx.filterMap fun (c, j) =>
      if c == ' ' then none
      else some (textAt (texCode (String.singleton c))
        (((j : Rat) + 1 / 2) * charWidth, y0 - (i : Rat) - 7 / 10) .base)
  let c := b.cur
  let x := (c.col : Rat) * charWidth
  let right : Rat := (w : Rat) * charWidth + 1 / 4
  [box (-(1 / 4), y0 - (n : Rat) - 1 / 4) (right, y0 + 1 / 4) .faint,
   segment (.pt (x, y0 - (c.line : Rat) - 1)) (.pt (x, y0 - (c.line : Rat))) |>.accent 1 |>.thick,
   textLeft (texCode title) (-(1 / 2), y0 - (n : Rat) / 2) .faint] ++ chars

/-- Buffers one under the other, each in a panel with its title, joined by arrows named by the
edits between them. -/
def editRow (bs : Array (String × Buffer)) (edits : Array String) : Picture Rat :=
  let w := bs.foldl (fun m (_, b) => b.lines.foldl (fun m l => max m (l.length + 1)) m) (0 : Nat)
  let h := bs.foldl (fun m (_, b) => max m b.lines.size) (0 : Nat)
  let step : Rat := (h : Rat) + 2
  let mid : Rat := (w : Rat) * charWidth / 2
  { elems := (bs.toList.zipIdx.flatMap fun ((t, b), i) => bufferElems b t w (-(i : Rat) * step)) ++
      (edits.toList.zipIdx.flatMap fun (e, i) =>
        let y : Rat := -(i : Rat) * step - (h : Rat)
        [arrow (.pt (mid, y - 2 / 5)) (.pt (mid, y - 8 / 5)) |>.accent 0,
         textRight e (mid + 1 / 2, y - 1) (.accent 0)])
    title := "A buffer before and after two edits"
    description := s!"{bs.size} states of a buffer: " ++ "; then ".intercalate (bs.toList.map
      fun (t, b) => s!"{t}: lines " ++ " / ".intercalate b.lines.toList ++
        s!", cursor at line {b.cur.line + 1}, column {b.cur.col}") ++ "."
    width := 230 }

/-! ### Trust -/

/-- A check mark centered at `p`. -/
def tick (p : Pt) : Elem Rat :=
  polyline [.pt (p.1 - 1 / 4, p.2), .pt (p.1 - 1 / 12, p.2 - 1 / 5),
    .pt (p.1 + 1 / 4, p.2 + 1 / 4)] |>.accent 0

/-- The effects of `effects` that each trust of `trusts` permits, by `Trust.permits`: one column
for each trust, a check mark beside each effect it permits and a dash beside the others. -/
def permitsPicture (trusts : Array (String × Trust)) (effects : Array (String × String × Effect)) :
    Picture Rat :=
  let rows := effects.size
  { elems := trusts.toList.zipIdx.flatMap fun ((n, t), i) =>
      let x : Rat := (i : Rat) * 8
      let allowed := effects.filter (t.permits ·.2.2)
      [box (x, -((rows : Rat) + 3 / 4)) (x + 15 / 2, 1)
          (if t == .restricted then .accent 1 else .accent 0),
       textRight s!"{n}: {allowed.size} of {rows}" (x + 1 / 2, 1 / 4)] ++
      effects.toList.zipIdx.flatMap fun ((name, _, e), j) =>
        let y : Rat := -((j : Rat) + 1)
        let ok := t.permits e
        [if ok then tick (x + 3 / 4, y)
         else segment (.pt (x + 1 / 2, y)) (.pt (x + 1, y)) |>.faint,
         textRight (texText name) (x + 5 / 4, y) (if ok then .ink else .faint)]
    title := "What each trust permits"
    description := "What each trust permits: " ++ "; ".intercalate (trusts.toList.map fun (n, t) =>
      s!"{n} permits " ++ ", ".intercalate ((effects.filter (t.permits ·.2.2)).toList.map (·.1))) ++
      "."
    width := 480 }

/-- The paths of `paths` and whether the trust record `record` covers each, by
`TrustStore.coversOne`: each path in a box indented by its depth, tinted when it is covered. -/
def coversPicture (record : String) (paths : Array String) : Picture Rat :=
  let rows := paths.toList.zipIdx.map fun (p, i) =>
    let ok := TrustStore.coversOne record p
    let depth : Rat := ((p.toList.count '/' - 1 : Nat) : Rat)
    let y : Rat := -((i : Rat) * 6 / 5)
    let x : Rat := depth * 3 / 4
    let boxed := if ok then tinted (x, y - 1) (x + 5, y) (.accent 0)
      else box (x, y - 1) (x + 5, y) .faint
    (ok, boxed, [textRight (texCode p) (x + 1 / 4, y - 1 / 2),
      textRight (if ok then "covered" else "not covered") (17 / 2, y - 1 / 2)
        (if ok then .accent 0 else .faint)])
  { elems := (rows.filter (·.1)).map (·.2.1) ++ (rows.filter (!·.1)).map (·.2.1) ++
      [textRight ("record " ++ texCode record) (0, 1 / 2)] ++ rows.flatMap (·.2.2)
    title := "The paths that a trust record covers"
    description := s!"Paths and whether the trust record {record} covers them: " ++
      ", ".intercalate (paths.toList.map fun p =>
        s!"{p} {if TrustStore.coversOne record p then "covered" else "not covered"}") ++ "."
    width := 340 }

end IdeilManual.Figures.Proofs
