/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Layout.Rect
import Ideil.UI.Commands

/-!
# View-model types

The shared vocabulary of the view models (`docs/decisions/WP6-B5-view-models.md`). A surface's view
model carries its content and its *semantic* targets (what an item is: a find button, a tab's close
button, a title bar control), never geometry. Each painter keeps its own geometry (the cell painter
in cells, the pixel painter in VS Code's points) and returns, with its drawing, the rectangles of
its targets (`Hits`, `CellHits`). The GUI shell asks one hit map per frame (`Ideil/UI/VM/Hit.lean`):
its layers, one per surface in a fixed priority, answer a window point with a `PointHit` (the grid
cell the point stands for, or no cell), and its action layers answer a left press with an `Action`.

A target's name (`Named.name`) is its scripted-GUI `@name` and its line in the targets file
(`PxTargets.lines`); names never change when a surface moves onto its view model.
-/

namespace Ideil.UI.VM

/-- The surfaces that take pointer events in the GUI, topmost first: the order in which the hit map
asks them (`Hit.Map.of`). `canvas` is the grid itself (the tiles, else the bands of the editor
column). -/
inductive Surface
  /-- The status bar. -/
  | status
  /-- The dialog and the message toasts. -/
  | dialog
  /-- The key reference page. -/
  | help
  /-- The title bar (the command bar row). -/
  | title
  /-- The context menu and its submenus. -/
  | menu
  /-- The quick pick. -/
  | pick
  /-- The find and replace widget. -/
  | find
  /-- The hover and the suggest widget. -/
  | hover
  /-- The overlay scrollbars and the side bar's sash. -/
  | scroll
  /-- The editor tab strips. -/
  | tabs
  /-- The activity bar and the side bar. -/
  | side
  /-- The breadcrumbs bars. -/
  | crumbs
  /-- The Welcome tab. -/
  | welcome
  /-- The Library tab. -/
  | library
  /-- The theme editor's slot list and its buttons (a point on the colour picker falls through to
  the cell grid). -/
  | themeEditor
  /-- The infoview's header strip. -/
  | infoStrip
  /-- The infoview's body rows. -/
  | infoBody
  /-- The panel's list tabs (Search, References, Sorries, Audit). -/
  | panelList
  /-- The image tab's controls. -/
  | image
  /-- The panel's header and the Problems list. -/
  | panel
  /-- The grid itself: the tiles, else the bands of the editor column. -/
  | canvas
deriving Repr, BEq, Inhabited

/-- What a pointer at a window point stands for in the reducer's grid. -/
inductive PointHit
  /-- The grid cell (`col`, `row`): the reducer's cell rules handle the event there. -/
  | cell (col row : Nat)
  /-- On a surface, but no cell stands for the point: the event lands outside the grid, where the
  reducer ignores it. -/
  | offGrid
deriving Repr, BEq, Inhabited

namespace PointHit

/-- The hit as the grid cell of a mouse event: `offGrid` is the cell just outside a `cols × rows`
grid. -/
def toCell (cols rows : Nat) : PointHit → Nat × Nat
  | .cell c r => (c, r)
  | .offGrid => (cols, rows)

/-- A cell of a `cols × rows` grid as a hit (`(cols, rows)`, just outside the grid, is `offGrid`).
-/
def ofCell (cols rows : Nat) (c : Nat × Nat) : PointHit :=
  if c == (cols, rows) then .offGrid else .cell c.1 c.2

end PointHit

/-- One layer's answer for a point. -/
inductive Answer
  /-- Not this surface's point: the next layer answers. -/
  | pass
  /-- This surface's point, and nothing stands for it (a press in the gap between the cards while a
  menu is open). -/
  | gap
  /-- This surface's point, and what it stands for. -/
  | hit (h : PointHit)
deriving Repr, BEq, Inhabited

/-- What a left press at a point does when it is a pixel action rather than a cell: a command, a
right press on a cell (the tab strip's `…`: the active tab's menu), a press at another point (Source
Control: the status bar's branch), a press on a cell (the gear: the `≡` button). -/
inductive Action
  /-- Run the command `c`. -/
  | cmd (c : Command)
  /-- A right press on the cell (`col`, `row`). -/
  | rightCell (col row : Nat)
  /-- A left press at the window point (`x`, `y`). -/
  | pressPt (x y : Nat)
  /-- A left press on the cell (`col`, `row`). -/
  | pressCell (col row : Nat)
deriving Repr, BEq, Inhabited

/-- A pixel painter's hit rectangles, keyed by semantic target (later entries are on top). -/
abbrev Hits (τ : Type) := Array (τ × PxRect)

/-- A cell painter's hit rectangles, keyed by semantic target (later entries are on top). -/
abbrev CellHits (τ : Type) := Array (τ × Rect)

/-- The topmost target whose rectangle holds window point (x, y). -/
def Hits.at? {τ : Type} (hs : Hits τ) (x y : Nat) : Option τ :=
  (hs.findRev? (·.2.contains x y)).map (·.1)

/-- The rectangle of target `t` (its first entry). -/
def Hits.get? {τ : Type} [BEq τ] (hs : Hits τ) (t : τ) : Option PxRect :=
  (hs.find? (·.1 == t)).map (·.2)

/-- The topmost target under the pointer `pt` (a painter's hover: `hits.hover? s.hoverPt`). -/
def Hits.hover? {τ : Type} (hs : Hits τ) (pt : Option (Nat × Nat)) : Option τ :=
  pt.bind fun (x, y) => hs.at? x y

/-- The topmost target whose cells hold (`col`, `row`). -/
def CellHits.at? {τ : Type} (hs : CellHits τ) (col row : Nat) : Option τ :=
  (hs.findRev? (·.2.contains col row)).map (·.1)

/-- The cells of target `t` (its first entry). -/
def CellHits.get? {τ : Type} [BEq τ] (hs : CellHits τ) (t : τ) : Option Rect :=
  (hs.find? (·.1 == t)).map (·.2)

/-- Cell hits as the targets of a wider type (a surface's targets inside the cell map's sum). -/
def CellHits.lift {τ σ : Type} (f : τ → σ) (hs : CellHits τ) : CellHits σ :=
  hs.map fun (t, r) => (f t, r)

/-- A semantic target's name: its scripted-GUI `@name` and its targets-file line. -/
class Named (τ : Type) where
  /-- The target's name. -/
  name : τ → String

/-- Named hit rectangles as the targets list (`PxTargets.targets`). -/
def Hits.named {τ : Type} [Named τ] (hs : Hits τ) : Array (String × PxRect) :=
  hs.map fun (t, r) => (Named.name t, r)

/-- One surface's part of the GUI hit map: its answer for window point (x, y) (`strict`: a press,
which may land in a gap). -/
structure Layer where
  /-- The surface the layer belongs to. -/
  surface : Surface
  /-- The answer for window point (`x`, `y`); `strict` for a press. -/
  answer : (x y : Nat) → (strict : Bool) → Answer

namespace Layer

/-- A layer from a painter's hit rectangles: the topmost rectangle (the last in order) holding the
point gives its target's hit; elsewhere inside `region` `inside` (by default the point stands for no
cell); outside `region` the next layer answers. -/
def ofHits {τ : Type} (surface : Surface) (region : PxRect) (hits : Hits τ) (hitOf : τ → PointHit)
    (inside : Answer := .hit .offGrid) : Layer where
  surface
  answer x y _ :=
    if !region.contains x y then .pass else
    match hits.at? x y with
    | some t => .hit (hitOf t)
    | none => inside

/-- A modal layer from a painter's hit rectangles: it answers every point, the topmost rectangle
holding it with its target's hit, any other point with `outside` (by default no cell: a press there
lands outside the grid). -/
def modal {τ : Type} (surface : Surface) (hits : Hits τ) (hitOf : τ → PointHit)
    (outside : Answer := .hit .offGrid) : Layer where
  surface
  answer x y _ :=
    match hits.at? x y with
    | some t => .hit (hitOf t)
    | none => outside

/-- A layer from a surface's point-to-cell function in the shape the pixel modules had before their
view models (`none`: not this surface's point; the cell `(cols, rows)`: no cell). -/
def ofCellAt (surface : Surface) (cols rows : Nat) (f : Nat → Nat → Option (Nat × Nat)) :
    Layer where
  surface
  answer x y _ := match f x y with
    | some c => .hit (PointHit.ofCell cols rows c)
    | none => .pass

end Layer

/-- One surface's part of the press actions: the action of a left press at window point (x, y). -/
structure ActionLayer where
  /-- The surface the layer belongs to. -/
  surface : Surface
  /-- The action of a left press at window point (`x`, `y`); `none` when there is none. -/
  action? : (x y : Nat) → Option Action

end Ideil.UI.VM
