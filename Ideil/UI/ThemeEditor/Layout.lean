/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunTheme

/-!
# The theme designer's regions

Where the parts of the designer go in the area of the theme editor tab (the gutter and text of the
editor):

* two header rows;
* the list column on the left, with a divider;
* the preview next to it, with its probe line under it;
* the tray (seeds and the ladder) along the bottom;
* the hint row under the tray.

- **Wide**: list, preview and tray side by side. The preview gets at least
  `previewMinW × previewMinH` cells, and in the GUI at least `previewMinPt` points of width. `v`
  hides the list column and gives the preview the full width.
- **Narrow**: the preview is hidden and the list fills the body. `v` swaps the list for the preview
  at the full width, and keeps the probe line and the tray.

- **Pair** (`P`): the preview splits into two of the same size. That of the dark mode is on the
  left, and that of the light mode on the right. `preview` is that of the shown mode (the pointer,
  the probe line and the reach stay on it). `other` is that of the other mode. A preview narrower
  than two times `pairMinW` shows one mode.

The row counts are the ones from which `Scene.DesignerFrame` derives the reference preview of the
GUI (a test keeps the two equal).
-/

namespace Ideil.UI

namespace ThemeEditor

/-- The list column's width in cells (the divider beside it is one more). -/
def listCols : Nat := 39
/-- The header's rows: the toolbar and the page pills. -/
def headerRows : Nat := 2
/-- The tray's rows: the seeds and the ladder. -/
def trayRows : Nat := 4
/-- The hint row. -/
def hintRows : Nat := 1
/-- The probe line under the preview. -/
def probeRows : Nat := 1
/-- The smallest preview of the wide arrangement, in cells. -/
def previewMinW : Nat := 60
/-- The smallest preview of the wide arrangement, in rows. -/
def previewMinH : Nat := 16
/-- In the GUI, the smallest preview width of the wide arrangement, in points. -/
def previewMinPt : Nat := 640

/-- The editor's area: gutter and text, the text rows. -/
def area (l : Layout) : Rect := ⟨l.gutter.x, l.text.y, l.gutter.w + l.text.w, l.text.h⟩

/-- The designer's regions in cells. An empty rectangle is a region not shown. -/
structure Regions where
  /-- The whole area. -/
  area : Rect
  /-- The toolbar row. -/
  toolbar : Rect
  /-- The page pills' row. -/
  pages : Rect
  /-- The list column. -/
  list : Rect
  /-- The divider between the list and the preview. -/
  divider : Rect
  /-- The preview. -/
  preview : Rect
  /-- The probe line under the preview. -/
  probe : Rect
  /-- The tray. -/
  tray : Rect
  /-- The hint row. -/
  hint : Rect
  /-- True if list and preview are side by side. -/
  wide : Bool
  /-- The second preview of the Pair view (that of the other mode), next to `preview`. It is empty
  without the Pair view. -/
  other : Rect := {}
deriving Repr, BEq, Inhabited

/-- The smallest preview of the Pair view, in cells for each mode. A narrower preview shows one
mode. -/
def pairMinW : Nat := 24

/-- The two previews of the Pair view in the preview rectangle `r`, one cell apart, of the same
size. That of the dark mode is on the left, and that of the light mode on the right. The value is
`none` when `r` is too narrow. -/
def pairRects (r : Rect) : Option (Rect × Rect) :=
  let hw := (r.w - min r.w 1) / 2
  if hw < pairMinW then none else
  some (⟨r.x, r.y, hw, r.h⟩, ⟨r.x + hw + 1, r.y, hw, r.h⟩)

/-- The regions of the area `a`. `cellW?` is the cell width of the GUI in hundredths of a point (the
points rule of the wide arrangement). `swapped` is `v`. -/
def regions (a : Rect) (cellW? : Option Nat) (swapped : Bool)
    (pair? : Option ThemeRules.ThemeMode := none) : Regions :=
  let rg := regions.single a cellW? swapped
  match pair?, pairRects rg.preview with
  | some m, some (d, l) =>
    if m == .dark then { rg with preview := d, other := l }
    else { rg with preview := l, other := d }
  | _, _ => rg
where
  /-- The regions with one preview. -/
  single (a : Rect) (cellW? : Option Nat) (swapped : Bool) : Regions :=
    let frame := headerRows + trayRows + hintRows + probeRows
    let side := listCols + 1
    let pw := a.w - min a.w side
    let ph := a.h - min a.h frame
    let ptOk := match cellW? with
      | some cw => pw * cw / 100 ≥ previewMinPt
      | none => true
    let wide := pw ≥ previewMinW && ph ≥ previewMinH && ptOk
    let base : Regions :=
      { area := a, toolbar := {}, pages := {}, list := {}, divider := {}, preview := {},
        probe := {}, tray := {}, hint := {}, wide }
    -- too short for the frame: the list alone
    if a.h < frame + 1 then { base with list := a } else
    let toolbar : Rect := ⟨a.x, a.y, a.w, 1⟩
    let pages : Rect := ⟨a.x, a.y + 1, a.w, 1⟩
    let bodyY := a.y + headerRows
    let tray : Rect := ⟨a.x, a.y + a.h - hintRows - trayRows, a.w, trayRows⟩
    let hint : Rect := ⟨a.x, a.y + a.h - 1, a.w, 1⟩
    let bodyH := a.h - headerRows - trayRows - hintRows
    let full : Regions :=
      { base with toolbar, pages, tray, hint, preview := ⟨a.x, bodyY, a.w, bodyH - 1⟩,
                  probe := ⟨a.x, bodyY + bodyH - 1, a.w, 1⟩ }
    if swapped then full else
    if !wide then { full with list := ⟨a.x, bodyY, a.w, bodyH⟩, preview := {}, probe := {} } else
    { full with list := ⟨a.x, bodyY, listCols, bodyH⟩, divider := ⟨a.x + listCols, bodyY, 1, bodyH⟩,
                preview := ⟨a.x + side, bodyY, pw, bodyH - 1⟩,
                probe := ⟨a.x + side, bodyY + bodyH - 1, pw, 1⟩ }

end ThemeEditor

namespace State

/-- The mode that the theme designer shows, for its layout. It is that of its recipe when the recipe
is the theme in use, else that of the theme by its editor background. -/
def themeEdMode (s : State) : ThemeRules.ThemeMode :=
  let te := s.cur.themeEd
  match te.recipe? with
  | some r => if te.recipeFor == ThemePreview.specHash s.themeSpec then r.mode
    else ThemeRecipe.modeOfSpec s.themeSpec
  | none => ThemeRecipe.modeOfSpec s.themeSpec

/-- The theme designer's regions on the active tab (its area, the GUI's cell width, `v`, the Pair
view in the shown mode). -/
def themeRegions (s : State) (l : Layout := layout s) : ThemeEditor.Regions :=
  let te := s.cur.themeEd
  ThemeEditor.regions (ThemeEditor.area l) (s.pxGeom.map (·.cellW)) te.swapped
    (if te.pairView then some s.themeEdMode else none)

/-- The front end the state runs in: the GUI with its pixel chrome, the GUI drawn in cells, or the
terminal. -/
def frontEnd (s : State) : ThemeSlot.FrontEnd :=
  if !s.isGui then .terminal else if s.pxGeom.isSome then .gui else .guiCells

end State

end Ideil.UI
