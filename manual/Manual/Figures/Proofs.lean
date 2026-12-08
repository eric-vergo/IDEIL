/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Layout.SplitView
import Ideil.UI.Layout.Cells
import Ideil.UI.Wheel
import Ideil.UI.TrustPolicy
import Ideil.Core.Buffer
import Manual.Figures.Data
import Manual.Figures.ProofPics
import PILean.Trust.Attr
import IdeilProofs.UI.Layout.SplitView
import IdeilProofs.UI.Layout.Cells
import IdeilProofs.UI.Wheel
import IdeilProofs.Core.Buffer
import IdeilProofs.UI.TrustPolicy

/-!
# Figures of the proved properties

A concrete instance of a theorem of the proofs package (`proofs/`), drawn by calling the function
the theorem is about, so the picture is that function's output. Each figure is a PILean diagram
(`PILean.Diagram.Diagram`) made by a drawing function of `Manual.Figures.ProofPics` from named
data (`splitFigure := splitDiagram splitStart splitSizes`, `backspaceFigure := editRow …`), and
comes with a theorem of this module, named `<figure>_spec`, of the shape
`fig = builder data ∧ figure_pins% fig ∧ data = value ∧ P data`:

* the first conjunct, proved by `rfl`, says which values the figure draws;
* `figure_pins% fig` states the value, as the kernel checked it, of each definition outside Lean's
  and PILean's libraries that the figure's value uses: the drawing function, the data and the
  functions of IDEiL that it calls (PILean's tactic `figure_pins` proves each by `rfl`);
* the next conjuncts state the value of each datum again, as it reads in the source
  (`splitSizes = [520, 720, 960]`, …);
* the last applies the proofs package's theorem to those values.

The chapter links the figure to the theorem (`proves :=`), and `figure_proves` links it here. PILean
classifies the theorem when the module is elaborated and again where the manual's table of figures
is made (`site_figures%`): `figure_proves` is an error unless the class is `linked`, an
unconditional equation of the figure with every definition that its value uses stated, down to
Lean's and PILean's libraries; a diagram is drawn by PILean's library, which PILean trusts. The
label is the build's claim: PILean's audit (`pilean-audit`) establishes it again from the compiled
files. The class says nothing about the last conjunct, which the reader reads; the audit does not
check the picture, the page or the statement that the page shows.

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

open PILean PILean.Trust PILean.Diagram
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
def splitFigure : Diagram := splitDiagram splitStart splitSizes

open IdeilProofs.UI.Layout.SplitView in
/-- The figure is `splitStart` laid out to the sizes `splitSizes`, and laid out to each of them
the views of `splitStart` fill the container and stay within their limits
(`layout_contentSize`, `layout_inLimits`).
The statement also states the value of each definition outside Lean's and PILean's libraries
that the figure uses (`figure_pins%`). -/
theorem splitFigure_spec : splitFigure = splitDiagram splitStart splitSizes ∧
    figure_pins% splitFigure ∧
    splitStart = { items := splitViews.map fun (v, n) => { view := v, size := n }, size := 720 } ∧
    splitViews = [({ minimumSize := 120, maximumSize := some 280 }, 200),
      ({ minimumSize := 200 }, 360), ({ minimumSize := 100, maximumSize := some 240 }, 160)] ∧
    splitSizes = [520, 720, 960] ∧
    ∀ n ∈ splitSizes, (splitStart.layout n).contentSize = n ∧
      ∀ it ∈ (splitStart.layout n).items, InLimits it := by
  refine ⟨rfl, by figure_pins, rfl, rfl, rfl, ?_⟩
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
figure_proves splitFigure splitFigure_spec

/-! ### The window's cells, split -/

/-- The cells of a 120 × 40 window with a side bar of 22 columns, an infoview of 26, the editor
split with a right group of 30 columns, one row of tabs, breadcrumbs, a panel of 8 rows and
gutters of 5 columns. -/
def cells : Ideil.UI.Layout := Layout.place 120 40 22 26 (some (30, false)) 1 1 8 0 5 5

/-- The rectangles `Layout.place` gives a split editor in a 120 × 40 window, each cell a small
square: the two groups' gutters and text areas, the border column between them, the tab bars;
no cell is in both text areas or on the border and in a text area. -/
@[figure]
def cellsFigure : Diagram := cellsDiagram cells

open IdeilProofs.UI.Layout.Cells in
/-- The figure draws the layout `cells`, and in it no cell is in both text areas and none of a
text area is on the border (`place_split_text_disjoint` for the figure's sizes).
The statement also states the value of each definition outside Lean's and PILean's libraries
that the figure uses (`figure_pins%`). -/
theorem cellsFigure_spec : cellsFigure = cellsDiagram cells ∧ figure_pins% cellsFigure ∧
    cells = Layout.place 120 40 22 26 (some (30, false)) 1 1 8 0 5 5 ∧ ∀ col row : Nat,
    cells.text.contains col row = true →
      cells.text2.contains col row = false ∧ cells.splitBorder.contains col row = false :=
  ⟨rfl, by figure_pins, rfl,
    place_split_text_disjoint 120 40 22 26 30 1 1 8 0 5 5 false (by decide) (by decide)⟩
figure_proves cellsFigure cellsFigure_spec

/-! ### The mouse wheel -/

/-- Wheel events down: three notches, trackpad deltas of three sizes, and a notch with Option. -/
def wheelEvents : Array (String × Ideil.Term.Mouse) :=
  let ev (amount : Nat) (alt : Bool := false) : Ideil.Term.Mouse :=
    { kind := .wheelDown, col := 0, row := 0, amount, mods := { alt } }
  #[("notch", ev 0), ("notch", ev 0), ("notch", ev 0), ("trackpad 0.4", ev 40),
    ("trackpad 1.2", ev 120), ("trackpad 3", ev 300), ("notch, Option", ev 0 true)]

/-- The distance of mouse-wheel events by `WheelState.distance`, in points: a notch is 50
points; trackpad deltas scroll by their size; with Option a notch goes further. -/
@[figure]
def wheelFigure : Diagram := wheelDiagram wheelEvents

open IdeilProofs.UI.Wheel in
/-- The figure draws the events `wheelEvents`, and every notch among them scrolls 50 points
(`distance_notch`).
The statement also states the value of each definition outside Lean's and PILean's libraries
that the figure uses (`figure_pins%`). -/
theorem wheelFigure_spec : wheelFigure = wheelDiagram wheelEvents ∧ figure_pins% wheelFigure ∧
    wheelEvents =
      (let ev (amount : Nat) (alt : Bool := false) : Ideil.Term.Mouse :=
        { kind := .wheelDown, col := 0, row := 0, amount, mods := { alt } }
      #[("notch", ev 0), ("notch", ev 0), ("notch", ev 0), ("trackpad 0.4", ev 40),
        ("trackpad 1.2", ev 120), ("trackpad 3", ev 300), ("notch, Option", ev 0 true)]) ∧
    ∀ e ∈ wheelEvents,
    e.1 = "notch" → (({} : WheelState).distance e.2).natAbs = 50 * Wheel.unitsPerPt := by
  refine ⟨rfl, by figure_pins, rfl, ?_⟩
  intro e he hn
  simp only [wheelEvents, List.mem_toArray, List.mem_cons,
    List.not_mem_nil, or_false] at he
  rcases he with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> simp_all <;>
    exact (distance_notch _ _ true rfl rfl rfl).1
figure_proves wheelFigure wheelFigure_spec

/-! ### Buffer edits -/

/-- A buffer of two lines with the cursor at the end of the first. -/
def buf : Buffer := { lines := #["def x := 1", "#eval x"], cursor := ⟨0, 10⟩ }

/-- A character typed at the cursor (`Buffer.insertChar`) and deleted with Backspace
(`Buffer.backspace`): the lines and the cursor are as before. -/
@[figure]
def backspaceFigure : Diagram :=
  editRow #[("before", buf), ("insertChar '2'", buf.insertChar '2'),
    ("backspace", (buf.insertChar '2').backspace)] #["type 2", "Backspace"]

open IdeilProofs.Core.Buffer in
/-- The figure draws `buf`, `buf` after typing `2` and that buffer after Backspace, and the last
has the lines and the cursor of `buf` (`insertChar_backspace`).
The statement also states the value of each definition outside Lean's and PILean's libraries
that the figure uses (`figure_pins%`). -/
theorem backspaceFigure_spec : backspaceFigure =
      editRow #[("before", buf), ("insertChar '2'", buf.insertChar '2'),
        ("backspace", (buf.insertChar '2').backspace)] #["type 2", "Backspace"] ∧
    figure_pins% backspaceFigure ∧
    buf = { lines := #["def x := 1", "#eval x"], cursor := ⟨0, 10⟩ } ∧
    (buf.insertChar '2').backspace.lines = buf.lines ∧
      (buf.insertChar '2').backspace.cur = buf.cur :=
  ⟨rfl, by figure_pins, rfl, insertChar_backspace buf '2' (by decide)⟩
figure_proves backspaceFigure backspaceFigure_spec

/-- Text inserted without a line break (`Buffer.insertInline`) and the range it filled deleted
(`Buffer.deleteRange`, from the old cursor to the new one): the lines are as before. -/
@[figure]
def deleteRangeFigure : Diagram :=
  let after := buf.insertInline " + 41"
  editRow #[("before", buf), ("insertInline \" + 41\"", after),
    ("deleteRange", after.deleteRange buf.cur after.cur)] #["insert", "delete range"]

open IdeilProofs.Core.Buffer in
/-- The figure draws `buf`, `buf` after inserting ` + 41` and that buffer after deleting the
range from the old cursor to the new one, and the last has the lines of `buf`
(`insertInline_deleteRange`).
The statement also states the value of each definition outside Lean's and PILean's libraries
that the figure uses (`figure_pins%`). -/
theorem deleteRangeFigure_spec : deleteRangeFigure =
      editRow #[("before", buf), ("insertInline \" + 41\"", buf.insertInline " + 41"),
        ("deleteRange", (buf.insertInline " + 41").deleteRange buf.cur
          (buf.insertInline " + 41").cur)] #["insert", "delete range"] ∧
    figure_pins% deleteRangeFigure ∧
    buf = { lines := #["def x := 1", "#eval x"], cursor := ⟨0, 10⟩ } ∧
    ((buf.insertInline " + 41").deleteRange buf.cur (buf.insertInline " + 41").cur).lines =
      buf.lines :=
  ⟨rfl, by figure_pins, rfl, insertInline_deleteRange buf " + 41" (by decide)⟩
figure_proves deleteRangeFigure deleteRangeFigure_spec

/-! ### Trust -/

/-- The effects, every constructor of `Effect` in the order of the type. -/
def effects : Array (String × String × Effect) := ctor_samples% Ideil.UI.Effect

/-- The trusts the figure compares, named, in the order of its columns. -/
def permitTrusts : Array (String × Trust) :=
  #[("restricted", .restricted), ("trusted", .trusted), ("unchecked", .unchecked)]

/-- The effects each trust permits, by `Trust.permits`: restricted, trusted and unchecked side by
side; unchecked permits exactly what trusted does. -/
@[figure]
def permitsFigure : Diagram := permitsDiagram permitTrusts effects

open IdeilProofs.UI.TrustPolicy in
/-- The figure draws the effects `effects` in the columns `permitTrusts`, which are restricted,
trusted and unchecked, and for every effect unchecked permits it exactly when trusted does
(`permits_unchecked`).
The statement also states the value of each definition outside Lean's and PILean's libraries
that the figure uses (`figure_pins%`). -/
theorem permitsFigure_spec : permitsFigure = permitsDiagram permitTrusts effects ∧
    figure_pins% permitsFigure ∧
    permitTrusts =
      #[("restricted", .restricted), ("trusted", .trusted), ("unchecked", .unchecked)] ∧
    effects = ctor_samples% Ideil.UI.Effect ∧
    ∀ e ∈ effects, Trust.permits .unchecked e.2.2 = Trust.permits .trusted e.2.2 :=
  ⟨rfl, by figure_pins, rfl, rfl, fun e _ => by rw [permits_unchecked]⟩
figure_proves permitsFigure permitsFigure_spec

/-- Paths around the record `/a/b`. -/
def coverPaths : Array String := #["/a", "/a/b", "/a/b/c", "/a/b/c/d", "/a/bc", "/a/b.txt"]

/-- The paths the trust record `/a/b` covers, by `TrustStore.coversOne`: the record itself and
the paths below it; `/a/bc` and `/a/b.txt` only start with the same letters. -/
@[figure]
def coversFigure : Diagram := coversDiagram "/a/b" coverPaths

open IdeilProofs.UI.TrustPolicy in
/-- The figure draws the paths `coverPaths` against the record `/a/b`, and each of them is covered
by `/a/b` exactly when it is `/a/b` or continues it after a `/` (`coversOne_iff`).
The statement also states the value of each definition outside Lean's and PILean's libraries
that the figure uses (`figure_pins%`). -/
theorem coversFigure_spec : coversFigure = coversDiagram "/a/b" coverPaths ∧
    figure_pins% coversFigure ∧
    coverPaths = #["/a", "/a/b", "/a/b/c", "/a/b/c/d", "/a/bc", "/a/b.txt"] ∧
    ∀ p ∈ coverPaths,
    (TrustStore.coversOne "/a/b" p = true ↔ p = "/a/b" ∨ ∃ r, p = "/a/b" ++ "/" ++ r) :=
  ⟨rfl, by figure_pins, rfl, fun _ _ => coversOne_iff _ _⟩
figure_proves coversFigure coversFigure_spec

/-! ### Every link determines its figure

PILean's check of figure links: each theorem linked to a figure of this module states the value of
every definition outside the trusted libraries that the figure uses (`figure_pins%`), so a change to
the data or to a function that changes a figure makes its theorem false. -/

#assert_figures_pinned Manual.Figures.Proofs

end IdeilManual.Figures.Proofs
