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
import IdeilProofs.UI.Layout.SplitView
import IdeilProofs.UI.Layout.Cells
import IdeilProofs.UI.Wheel
import IdeilProofs.Core.Buffer
import IdeilProofs.UI.TrustPolicy

/-!
# Figures of the proved properties

A concrete instance of a theorem of the proofs package (`proofs/`), drawn by calling the function
the theorem is about, so the picture is that function's output. Each figure comes with a theorem of
this module that applies the proofs package's theorem to the values the figure draws (named
`<figure>_spec`), and the chapter links the figure to it (`proves :=`, whose check, PILean's
`figure_proves` rule, wants a statement about the figure's own values):

* `splitFigure` — a split view laid out at three sizes (`SplitView.layout`): every view within its
  limits, the sizes filling the container (`layout_contentSize`);
* `cellsFigure` — the window's rectangles for a split editor (`Layout.place`): the two groups'
  text areas and the border share no cell (`place_split_text_disjoint`);
* `wheelFigure` — the distance of mouse-wheel events (`WheelState.distance`): every notch is 50
  points (`distance_notch`);
* `backspaceFigure` — a character typed and taken back (`Buffer.insertChar`, `Buffer.backspace`):
  the same lines and cursor (`insertChar_backspace`);
* `deleteRangeFigure` — an insertion and the deletion of the range it filled
  (`Buffer.insertInline`, `Buffer.deleteRange`): the same lines (`insertInline_deleteRange`);
* `permitsFigure` — what each trust permits (`Trust.permits`): unchecked permits exactly what
  trusted does (`permits_unchecked`), restricted less;
* `coversFigure` — which paths a trust record covers (`TrustStore.coversOne`): the record and what
  continues it after a `/`, never a sibling with a longer name (`coversOne_iff`).
-/

namespace IdeilManual.Figures.Proofs

open PILean PILean.Canvas PILean.Svg PILean.Trust
open IdeilManual.Figures
open Ideil.UI Ideil.Core

/-! ### A split view -/

/-- Three views: a side bar of 120 to 280, an editor of at least 200, a panel of 100 to 240. -/
def splitViews : List (SplitView.View × Nat) :=
  [({ minimumSize := 120, maximumSize := some 280 }, 200), ({ minimumSize := 200 }, 360),
   ({ minimumSize := 100, maximumSize := some 240 }, 160)]

/-- The split view of `splitViews` at 720, its views at their sizes. -/
def splitStart : SplitView :=
  { items := splitViews.map fun (v, n) => { view := v, size := n }, size := 720 }

/-- The container sizes the figure lays the split view out to. -/
def splitSizes : List Nat := [520, 720, 960]

/-- A split view of three views laid out to three container sizes by `SplitView.layout`: each
row is the container, each view's size written in it; the views stay within their limits and
fill the container. -/
@[figure]
def splitFigure : Pic :=
  let m := sizes.margin
  let k : Float := 0.62
  let rowH : Float := 34
  let names := #["side bar", "editor", "panel"]
  { width := 2 * m + 92 + 960 * k + 64
    height := 2 * m + 24 + splitSizes.length.toFloat * (rowH + 18)
    alt := "A split view of a side bar, an editor and a panel laid out to three sizes: " ++
      "; ".intercalate (splitSizes.map fun n =>
        s!"at {n} the views get " ++ ", ".intercalate
          ((splitStart.layout n).sizes.map toString) ++
          s!", together {(splitStart.layout n).contentSize}") ++ "."
    draw := fun pal =>
      let inks := #[pal.accent, pal.accent2, pal.gold]
      let rows := splitSizes.toArray.zipIdx.map fun (size, r) =>
        let sv := splitStart.layout size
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

open IdeilProofs.UI.Layout.SplitView in
/-- Laid out to each size of the figure, the views of `splitStart` fill the container and stay
within their limits (`layout_contentSize`, `layout_inLimits`). -/
theorem splitFigure_spec : ∀ n ∈ splitSizes, (splitStart.layout n).contentSize = n ∧
    ∀ it ∈ (splitStart.layout n).items, InLimits it := by
  have hs : Starts splitStart := by
    refine ⟨?_, Or.inr (Or.inl rfl)⟩
    intro it hit
    simp only [splitStart, splitViews, List.map, List.mem_cons, List.not_mem_nil, or_false] at hit
    rcases hit with rfl | rfl | rfl <;> intro m hm <;> simp_all <;> omega
  intro n hn
  simp only [splitSizes, List.mem_cons, List.not_mem_nil, or_false] at hn
  have hmax : ∀ m, splitStart.maximumSize = some m → n ≤ m := by
    intro m hm
    simp [splitStart, splitViews, SplitView.maximumSize, SplitView.Item.maximum] at hm
  refine ⟨layout_contentSize _ _ hs ?_ hmax, layout_inLimits _ _ hs⟩
  rcases hn with rfl | rfl | rfl <;> decide

/-! ### The window's cells, split -/

/-- The cells of a 120 × 40 window with a side bar of 22 columns, an infoview of 26, the editor
split with a right group of 30 columns, one row of tabs, breadcrumbs, a panel of 8 rows and
gutters of 5 columns. -/
def cells : Layout := Layout.place 120 40 22 26 (some (30, false)) 1 1 8 0 5 5

/-- The rectangles `Layout.place` gives a split editor in a 120 × 40 window, each cell a small
square: the two groups' gutters and text areas, the border column between them, the tab bars;
no cell is in both text areas or on the border and in a text area. -/
@[figure]
def cellsFigure : Pic :=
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

open IdeilProofs.UI.Layout.Cells in
/-- In the figure's window no cell is in both text areas, and none of a text area is on the border
(`place_split_text_disjoint` for the figure's sizes). -/
theorem cellsFigure_spec (col row : Nat) : cells.text.contains col row = true →
    cells.text2.contains col row = false ∧ cells.splitBorder.contains col row = false :=
  place_split_text_disjoint 120 40 22 26 30 1 1 8 0 5 5 false (by decide) (by decide) col row

/-! ### The mouse wheel -/

/-- Wheel events down: three notches, trackpad deltas of three sizes, and a notch with Option. -/
def wheelEvents : Array (String × Ideil.Term.Mouse) :=
  let ev (amount : Nat) (alt : Bool := false) : Ideil.Term.Mouse :=
    { kind := .wheelDown, col := 0, row := 0, amount, mods := { alt } }
  #[("notch", ev 0), ("notch", ev 0), ("notch", ev 0), ("trackpad 0.4", ev 40),
    ("trackpad 1.2", ev 120), ("trackpad 3", ev 300), ("notch, Option", ev 0 true)]

/-- The distance of each event of `es` in points, by `WheelState.distance`. -/
def pointsOf (es : Array (String × Ideil.Term.Mouse)) : Array (String × Float) :=
  es.map fun (n, e) =>
    (n, ((({} : WheelState).distance e).natAbs.toFloat / Wheel.unitsPerPt.toFloat))

/-- The distance of mouse-wheel events by `WheelState.distance`, in points: a notch is 50
points; trackpad deltas scroll by their size; with Option a notch goes further. -/
@[figure]
def wheelFigure : Pic :=
  let wheelPoints := pointsOf wheelEvents
  let m := sizes.margin
  let barW : Float := 64
  let gap : Float := 18
  let maxPt := wheelPoints.foldl (fun a (_, p) => max a p) 50
  let plotH : Float := 170
  let scale := plotH / maxPt
  { width := 2 * m + 40 + wheelPoints.size.toFloat * (barW + gap), height := 2 * m + plotH + 46
    alt := "Bars of the distance each wheel event scrolls, in points: " ++ ", ".intercalate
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

open IdeilProofs.UI.Wheel in
/-- Every notch of the figure scrolls 50 points (`distance_notch`). -/
theorem wheelFigure_spec : ∀ e ∈ wheelEvents, e.1 = "notch" →
    (({} : WheelState).distance e.2).natAbs = 50 * Wheel.unitsPerPt := by
  intro e he hn
  simp only [wheelEvents, List.mem_toArray, List.mem_cons,
    List.not_mem_nil, or_false] at he
  rcases he with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> simp_all <;>
    exact (distance_notch _ _ true rfl rfl rfl).1

/-! ### Buffer edits -/

/-- A buffer of two lines with the cursor at the end of the first. -/
def buf : Buffer := { lines := #["def x := 1", "#eval x"], cursor := ⟨0, 10⟩ }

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

/-- A character typed at the cursor (`Buffer.insertChar`) and deleted with Backspace
(`Buffer.backspace`): the lines and the cursor are as before. -/
@[figure]
def backspaceFigure : Pic :=
  editRow #[("before", buf), ("insertChar '2'", buf.insertChar '2'),
    ("backspace", (buf.insertChar '2').backspace)] #["type 2", "Backspace"]

open IdeilProofs.Core.Buffer in
/-- The figure's buffer after typing and Backspace has its lines and cursor back
(`insertChar_backspace`). -/
theorem backspaceFigure_spec : (buf.insertChar '2').backspace.lines = buf.lines ∧
    (buf.insertChar '2').backspace.cur = buf.cur :=
  insertChar_backspace buf '2' (by decide)

/-- Text inserted without a line break (`Buffer.insertInline`) and the range it filled deleted
(`Buffer.deleteRange`, from the old cursor to the new one): the lines are as before. -/
@[figure]
def deleteRangeFigure : Pic :=
  let after := buf.insertInline " + 41"
  editRow #[("before", buf), ("insertInline \" + 41\"", after),
    ("deleteRange", after.deleteRange buf.cur after.cur)] #["insert", "delete range"]

open IdeilProofs.Core.Buffer in
/-- The figure's buffer after the insertion and the deletion of its range has its lines back
(`insertInline_deleteRange`). -/
theorem deleteRangeFigure_spec :
    ((buf.insertInline " + 41").deleteRange buf.cur (buf.insertInline " + 41").cur).lines =
      buf.lines :=
  insertInline_deleteRange buf " + 41" (by decide)

/-! ### Trust -/

/-- The effects, every constructor of `Effect` in the order of the type. -/
def effects : Array (String × String × Effect) := ctor_samples% Ideil.UI.Effect

/-- The effects each trust permits, by `Trust.permits`: restricted, trusted and unchecked side by
side; unchecked permits exactly what trusted does. -/
@[figure]
def permitsFigure : Pic :=
  let m := sizes.margin
  let colW : Float := 150
  let trusts : Array (String × Trust) :=
    #[("restricted", .restricted), ("trusted", .trusted), ("unchecked", .unchecked)]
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

open IdeilProofs.UI.TrustPolicy in
/-- For every effect of the figure, unchecked permits it exactly when trusted does
(`permits_unchecked`). -/
theorem permitsFigure_spec : ∀ e ∈ effects, Trust.permits .unchecked e.2.2 =
    Trust.permits .trusted e.2.2 := fun e _ => by rw [permits_unchecked]

/-- Paths around the record `/a/b`. -/
def coverPaths : Array String := #["/a", "/a/b", "/a/b/c", "/a/b/c/d", "/a/bc", "/a/b.txt"]

/-- The paths the trust record `/a/b` covers, by `TrustStore.coversOne`: the record itself and
the paths below it; `/a/bc` and `/a/b.txt` only start with the same letters. -/
@[figure]
def coversFigure : Pic :=
  let m := sizes.margin
  let rowH : Float := 30
  { width := 2 * m + 330, height := 2 * m + 26 + coverPaths.size.toFloat * rowH
    alt := "Paths and whether the trust record /a/b covers them: " ++ ", ".intercalate
      (coverPaths.toList.map fun p => s!"{p} {if TrustStore.coversOne "/a/b" p then "covered"
        else "not covered"}") ++ "."
    draw := fun pal =>
      .group (#[label "record /a/b" m (m + 12) pal.ink sizes.text .start 1.3] ++
        coverPaths.zipIdx.map fun (p, i) =>
          let ok := TrustStore.coversOne "/a/b" p
          let depth := ((p.splitOn "/").length - 2).toFloat
          let y := m + 24 + i.toFloat * rowH
          let x := m + depth * 22
          Shape.group #[
            box x y 150 (rowH - 6) (some (if ok then alpha pal.good 40 else pal.surface))
              (some (if ok then pal.good else pal.rule)) 5,
            label p (x + 10) (y + 17) pal.ink sizes.small,
            label (if ok then "covered" else "not covered") (m + 250) (y + 17)
              (if ok then pal.good else pal.muted) sizes.small .start (if ok then 1.3 else 1)]) }

open IdeilProofs.UI.TrustPolicy in
/-- Each path of the figure is covered by `/a/b` exactly when it is `/a/b` or continues it after a
`/` (`coversOne_iff`). -/
theorem coversFigure_spec : ∀ p ∈ coverPaths, (TrustStore.coversOne "/a/b" p = true ↔
    p = "/a/b" ∨ ∃ r, p = "/a/b" ++ "/" ++ r) := fun _ _ => coversOne_iff _ _

end IdeilManual.Figures.Proofs
