/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunTheme

/-!
# The theme designer's regions

Where the designer's parts go in the theme editor tab's area (the editor's gutter and text): two
header rows, the list column on the left with a divider, the preview beside it with its probe line
underneath, the tray (seeds and the ladder) along the bottom and the hint row under it.

- **Wide** (the preview gets at least `previewMinW × previewMinH` cells, and in the GUI at least
  `previewMinPt` points of width): list, preview and tray side by side; `v` hides the list column
  and gives the preview the whole width.
- **Narrow**: the preview is hidden and the list fills the body; `v` swaps the list for the preview
  at the whole width, keeping the probe line and the tray.

The row counts are the ones `Scene.DesignerFrame` derives the GUI's reference preview from (a test
keeps the two equal).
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
  /-- Whether list and preview are side by side. -/
  wide : Bool
deriving Repr, BEq, Inhabited

/-- The regions of the area `a`. `cellW?` is the GUI's cell width in hundredths of a point (the
points rule of the wide arrangement); `swapped` is `v`. -/
def regions (a : Rect) (cellW? : Option Nat) (swapped : Bool) : Regions :=
  let frame := headerRows + trayRows + hintRows + probeRows
  let side := listCols + 1
  let pw := a.w - min a.w side
  let ph := a.h - min a.h frame
  let ptOk := match cellW? with
    | some cw => pw * cw / 100 ≥ previewMinPt
    | none => true
  let wide := pw ≥ previewMinW && ph ≥ previewMinH && ptOk
  let base : Regions :=
    { area := a, toolbar := {}, pages := {}, list := {}, divider := {}, preview := {}, probe := {},
      tray := {}, hint := {}, wide }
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

/-- The theme designer's regions on the active tab (its area, the GUI's cell width, `v`). -/
def themeRegions (s : State) (l : Layout := layout s) : ThemeEditor.Regions :=
  ThemeEditor.regions (ThemeEditor.area l) (s.pxGeom.map (·.cellW)) s.cur.themeEd.swapped

/-- The front end the state runs in: the GUI with its pixel chrome, the GUI drawn in cells, or the
terminal. -/
def frontEnd (s : State) : ThemeSlot.FrontEnd :=
  if !s.isGui then .terminal else if s.pxGeom.isSome then .gui else .guiCells

end State

end Ideil.UI
