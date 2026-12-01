/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Layout.SplitView
import Ideil.UI.Layout.Cells
import Ideil.UI.Wheel
import Ideil.UI.TrustPolicy
import Ideil.Core.Buffer
import Manual.Figures.Pic
import Manual.Figures.Data

/-!
# The drawing functions of the proved-property figures

The functions that draw the figures of `Manual.Figures.Proofs` from their data: each takes the
values the figure shows and calls the function of IDEiL the figure is about (`SplitView.layout`,
`WheelState.distance`, `Trust.permits`, `TrustStore.coversOne`, …) to compute what it draws. They
are a module of their own because PILean's check of figure links (`#assert_figures_pinned`) asks a
linked theorem to state the value of every definition of the figure's module that the figure
uses: the figure's data are stated there, and these functions are the vocabulary the statements
rely on, as PILean's own drawing library is. Nothing here is proved; a change to a drawing
function changes the picture without breaking a theorem. They are `@[irreducible]`, so that a
statement that names a figure by its data fails with a type mismatch when it no longer matches,
instead of unfolding the drawing.
-/

namespace IdeilManual.Figures.Proofs

open PILean PILean.Canvas PILean.Svg PILean.Trust
open IdeilManual.Figures
open Ideil.UI Ideil.Core

/-- The split view `start` laid out to each container size of `ns` by `SplitView.layout`: each
row is the container, each view's size written in it. -/
@[irreducible]
def splitPic (start : SplitView) (ns : List Nat) : Pic :=
  let m := sizes.margin
  let k : Float := 0.62
  let rowH : Float := 34
  let names := #["side bar", "editor", "panel"]
  { width := 2 * m + 92 + 960 * k + 64
    height := 2 * m + 24 + ns.length.toFloat * (rowH + 18)
    alt := "A split view of a side bar, an editor and a panel laid out to three sizes: " ++
      "; ".intercalate (ns.map fun n =>
        s!"at {n} the views get " ++ ", ".intercalate
          ((start.layout n).sizes.map toString) ++
          s!", together {(start.layout n).contentSize}") ++ "."
    draw := fun pal =>
      let inks := #[pal.accent, pal.accent2, pal.gold]
      let rows := ns.toArray.zipIdx.map fun (size, r) =>
        let sv := start.layout size
        let y := m + 24 + r.toFloat * (rowH + 18)
        let x0 := m + 92
        let (_, segs) := sv.items.toArray.zipIdx.foldl (init := (x0, #[])) fun (x, acc) (it, i) =>
          let w := it.size.toFloat * k
          let ink := inks.getD i pal.ink
          (x + w, acc.push (Shape.group #[
            box x y w rowH (some (alpha ink 40)) (some ink) 4,
            centred s!"{names.getD i ""} {it.size}" (x + w / 2) y rowH pal.ink sizes.small 1.2]))
        Shape.group (#[label s!"size {size}" m (y + rowH / 2 + 4) pal.muted sizes.small,
          box (x0 - 2) (y - 2) (size.toFloat * k + 4) (rowH + 4) none (some pal.rule) 5 1 #[3, 3]]
          ++ segs ++ #[label s!"= {sv.contentSize}" (x0 + size.toFloat * k + 8) (y + rowH / 2 + 4)
            pal.good sizes.small .start 1.3])
      let limits := label "limits: side bar 120–280, editor at least 200, panel 100–240" m
        (m + 10) pal.muted sizes.small
      .group (#[limits] ++ rows) }

/-- The rectangles of the layout `cells` of a 120 × 40 window, each cell a small square: the
side bar, the infoview, the panel, the two groups' gutters and text areas, the border column
between them, the tab bars. -/
@[irreducible]
def cellsPic (cells : Layout) : Pic :=
  let m := sizes.margin
  let c : Float := 5.5
  { width := 2 * m + 120 * c, height := 2 * m + 40 * c + 26
    alt := s!"A 120 by 40 cell window with the side bar, the infoview and the panel, and the \
      editor \
      split in two groups: the left text area from column {cells.text.x}, {cells.text.w} wide, the \
      border at column {cells.splitBorder.x}, the right text area from column {cells.text2.x}, \
      {cells.text2.w} wide."
    draw := fun pal =>
      let r (rc : Rect) (fill line : Rgba) (name : String) : Shape :=
        if rc.w == 0 || rc.h == 0 then .group #[] else
        let x := m + rc.x.toFloat * c
        let y := m + rc.y.toFloat * c
        let w := rc.w.toFloat * c
        let h := rc.h.toFloat * c
        .group #[box x y w h (some fill) (some line) 2 1,
          if name.isEmpty then .group #[] else
            label name (x + w / 2) (y + h / 2 + 4) pal.ink sizes.small .middle 1.2]
      .group #[
        box m m (120 * c) (40 * c) (some pal.surface) (some pal.rule) 3 1,
        r cells.sidebar pal.surface pal.rule "side bar",
        r cells.infoview pal.surface pal.rule "infoview",
        r cells.panel pal.surface pal.rule "panel",
        r cells.tabBar (alpha pal.accent 50) pal.accent "",
        r cells.tabBar2 (alpha pal.accent2 50) pal.accent2 "",
        r cells.gutter (alpha pal.accent 30) pal.accent "",
        r cells.gutter2 (alpha pal.accent2 30) pal.accent2 "",
        r cells.text (alpha pal.accent 70) pal.accent "text",
        r cells.text2 (alpha pal.accent2 70) pal.accent2 "text2",
        r cells.splitBorder pal.gold pal.gold "",
        label s!"border: column {cells.splitBorder.x}, one column wide" m (m + 40 * c + 20)
          pal.muted sizes.small] }

/-- The distance of each event of `es` in points, by `WheelState.distance`. -/
def pointsOf (es : Array (String × Ideil.Term.Mouse)) : Array (String × Float) :=
  es.map fun (n, e) =>
    (n, ((({} : WheelState).distance e).natAbs.toFloat / Wheel.unitsPerPt.toFloat))

/-- Bars of the distance of each named wheel event of `es` by `WheelState.distance`, in points,
with the line at 50 points. -/
@[irreducible]
def wheelPic (es : Array (String × Ideil.Term.Mouse)) : Pic :=
  let wheelPoints := pointsOf es
  let m := sizes.margin
  let barW : Float := 64
  let gap : Float := 18
  let maxPt := wheelPoints.foldl (fun a (_, p) => max a p) 50
  let plotH : Float := 170
  let scale := plotH / maxPt
  { width := 2 * m + 40 + wheelPoints.size.toFloat * (barW + gap), height := 2 * m + plotH + 46
    alt := "Bars of the distance that each wheel event scrolls, in points: " ++ ", ".intercalate
      (wheelPoints.toList.map fun (n, p) => s!"{n} {p.round.toUInt64}") ++ "."
    draw := fun pal =>
      let base := m + plotH + 8
      let y50 := base - 50 * scale
      let bars := wheelPoints.zipIdx.map fun ((n, p), i) =>
        let x := m + 40 + i.toFloat * (barW + gap)
        let h := p * scale
        let ink := if n == "notch" then pal.gold else pal.accent
        Shape.group #[
          box x (base - h) barW h (some (alpha ink 90)) (some ink) 3,
          label s!"{p.round.toUInt64}" (x + barW / 2) (base - h - 5) pal.ink sizes.small .middle
            1.3,
          label n (x + barW / 2) (base + 16) pal.muted sizes.small .middle]
      .group (#[
        .path (Path.polyline #[⟨m + 34, base⟩,
            ⟨m + 40 + wheelPoints.size.toFloat * (barW + gap), base⟩])
          none (some { ink := pal.rule }),
        .path (Path.polyline #[⟨m + 34, y50⟩,
            ⟨m + 40 + wheelPoints.size.toFloat * (barW + gap), y50⟩])
          none (some { ink := pal.gold, dash := #[4, 3] }),
        label "50 pt" m (y50 + 4) pal.gold sizes.small] ++ bars) }

/-- A buffer's lines in a panel with its cursor, titled. -/
def bufferPanel (b : Buffer) (title : String) (x y : Float) (pal : Palette) : Shape :=
  let lineH : Float := 18
  let c := b.cur
  let cx := x + 10 + textWidth (((b.lines.getD c.line "").take c.col).toString) sizes.text / 1.1
  .group (#[
    label title x (y + 12) pal.muted sizes.small .start 1.2,
    box x (y + 20) 150 (b.lines.size.toFloat * lineH + 12) (some pal.surface) (some pal.rule)] ++
    b.lines.zipIdx.map (fun (l, i) =>
      label l (x + 10) (y + 38 + i.toFloat * lineH) pal.ink sizes.text) ++
    #[.path (Path.polyline #[⟨cx + 1, y + 26 + c.line.toFloat * lineH⟩,
        ⟨cx + 1, y + 42 + c.line.toFloat * lineH⟩]) none
      (some { ink := pal.gold, width := 2 })])

/-- Three buffers in a row joined by the edits between them. -/
@[irreducible]
def editRow (bs : Array (String × Buffer)) (edits : Array String) : Pic :=
  let m := sizes.margin
  { width := 2 * m + bs.size.toFloat * 150 + (bs.size - 1).toFloat * 96, height := 2 * m + 84
    alt := "Three states of a buffer: " ++ "; then ".intercalate (bs.toList.map fun (t, b) =>
      s!"{t}: lines " ++ " / ".intercalate b.lines.toList ++
        s!", cursor at line {b.cur.line + 1}, column {b.cur.col}") ++ "."
    draw := fun pal =>
      .group (bs.zipIdx.map (fun ((t, b), i) =>
        bufferPanel b t (m + i.toFloat * 246) m pal) ++
        edits.zipIdx.map fun (e, i) =>
          let x := m + 150 + i.toFloat * 246
          Shape.group #[arrow #[⟨x + 8, m + 48⟩, ⟨x + 88, m + 48⟩] pal.accent 1.5,
            label e (x + 48) (m + 40) pal.accent sizes.small .middle 1.2]) }

/-- The effects of `effects` each trust of `trusts` permits, by `Trust.permits`, one column a
trust, side by side. -/
@[irreducible]
def permitsPic (trusts : Array (String × Trust)) (effects : Array (String × String × Effect)) :
    Pic :=
  let m := sizes.margin
  let colW : Float := 150
  { width := 2 * m + trusts.size.toFloat * (colW + 16)
    height := 2 * m + 30 + effects.size.toFloat * 24
    alt := "What each trust permits: " ++ "; ".intercalate (trusts.toList.map fun (n, t) =>
      s!"{n} permits " ++
        ", ".intercalate ((effects.filter (t.permits ·.2.2)).toList.map (·.1))) ++ "."
    draw := fun pal =>
      .group <| trusts.zipIdx.map fun ((n, t), i) =>
        let x := m + i.toFloat * (colW + 16)
        let allowed := effects.filter (t.permits ·.2.2)
        Shape.group (#[
          box x m colW (30 + effects.size.toFloat * 24) (some pal.surface)
            (some (if t == .restricted then pal.warn else pal.good)) sizes.radius 1.5,
          label s!"{n}: {allowed.size} of {effects.size}" (x + 10) (m + 20) pal.ink sizes.text
            .start 1.3] ++
          effects.zipIdx.map fun ((name, _, e), j) =>
            let ok := t.permits e
            Shape.group #[
              markShape (if ok then "✓" else "–") (x + 20) (m + 46 + j.toFloat * 24)
                (if ok then pal.good else pal.muted) sizes.small,
              label name (x + 34) (m + 46 + j.toFloat * 24) (if ok then pal.ink else pal.muted)
                sizes.small]) }

/-- The paths of `paths` and whether the trust record `record` covers each, by
`TrustStore.coversOne`, each indented by its depth. -/
@[irreducible]
def coversPic (record : String) (paths : Array String) : Pic :=
  let m := sizes.margin
  let rowH : Float := 30
  { width := 2 * m + 330, height := 2 * m + 26 + paths.size.toFloat * rowH
    alt := s!"Paths and whether the trust record {record} covers them: " ++ ", ".intercalate
      (paths.toList.map fun p => s!"{p} {if TrustStore.coversOne record p then "covered"
        else "not covered"}") ++ "."
    draw := fun pal =>
      .group (#[label s!"record {record}" m (m + 12) pal.ink sizes.text .start 1.3] ++
        paths.zipIdx.map fun (p, i) =>
          let ok := TrustStore.coversOne record p
          let depth := ((p.splitOn "/").length - 2).toFloat
          let y := m + 24 + i.toFloat * rowH
          let x := m + depth * 22
          Shape.group #[
            box x y 150 (rowH - 6) (some (if ok then alpha pal.good 40 else pal.surface))
              (some (if ok then pal.good else pal.rule)) 5,
            label p (x + 10) (y + 17) pal.ink sizes.small,
            label (if ok then "covered" else "not covered") (m + 250) (y + 17)
              (if ok then pal.good else pal.muted) sizes.small .start (if ok then 1.3 else 1)]) }

end IdeilManual.Figures.Proofs
