/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Manual.Figures.Arch
import Manual.Figures.Proofs
import Manual.Figures.Shots
import PILeanVersoManual.Table

/-!
# `ideil-figures-sheet`: every figure of the manual on one sheet

`lake exe ideil-figures-sheet OUT.png [light|dark]` (run in `manual/`) draws every figure of the
manual with PILean, at a reduced size, on one PNG: the architecture diagrams, the figures of the
proved properties and the annotated screenshots composed over their shots
(`static/shots/<name>-<theme>.png`). The text of a diagram is PILean's lettering. The sheet fails
when a figure of the manual's modules is not on it, so it is always the whole set.
-/

open PILean PILean.Canvas PILean.Svg PILean.Trust
open IdeilManual.Figures

/-- A figure on the sheet: its declaration and its picture in a theme, as RGBA pixels. -/
structure Tile where
  /-- The declaration's name. -/
  decl : String
  /-- The section it belongs to. -/
  section_ : String
  /-- The picture. -/
  draw : Palette → Bool → IO Image

/-- A `Pic` as a tile. -/
def picTile (decl sec : String) (p : Pic) : Tile :=
  { decl, section_ := sec, draw := fun pal _ => pure ((p.toImage pal 2).convert .rgba) }

/-- A picture of PILean as a tile, its text set by LeAnTeX as on the page. -/
def pictureTile (decl sec : String) (p : PILean.Picture Rat) : Tile :=
  { decl, section_ := sec, draw := fun _ dark => do
      match (p.drawing { theme := if dark then .dark else .light }).toImage 2 with
      | .ok im => pure (im.convert .rgba)
      | .error e => throw <| IO.userError s!"{decl}: {e}" }

/-- A `Shot` as a tile: its overlay drawn over the theme's screenshot. -/
def shotTile (decl : String) (s : Shots.Shot) : Tile :=
  { decl, section_ := "User guide", draw := fun pal dark => do
      let file := s!"static/shots/{s.name}-{if dark then "dark" else "light"}.png"
      let back ← match Image.readPng (← IO.FS.readBinFile file) with
        | .ok im => pure (im.convert .rgba)
        | .error e => throw <| IO.userError s!"{file}: {e}"
      let t := if dark then s.dark else s.light
      let k := back.width.toFloat / t.width.toFloat
      let over := (Shape.group #[Shots.overlay s t pal] (Affine.scale k k)).toImage back.width
        back.height TextEngine.lettering ⟨0, 0, 0, 0⟩
      pure (back.alphaComposite (over.convert .rgba) 0 0) }

open Arch Proofs Shots in
/-- Every figure of the manual, in the order of its sections. -/
def tiles : Array Tile := #[
  picTile "Arch.layerGraph" "Architecture" layerGraph,
  picTile "Arch.processPicture" "Architecture" processPicture,
  picTile "Arch.framePicture" "Architecture" framePicture,
  picTile "Arch.trustPicture" "Architecture" trustPicture,
  picTile "Arch.verdictPicture" "Architecture" verdictPicture,
  pictureTile "Proofs.splitFigure" "Proved properties" splitFigure,
  pictureTile "Proofs.cellsFigure" "Proved properties" cellsFigure,
  pictureTile "Proofs.wheelFigure" "Proved properties" wheelFigure,
  pictureTile "Proofs.backspaceFigure" "Proved properties" backspaceFigure,
  pictureTile "Proofs.deleteRangeFigure" "Proved properties" deleteRangeFigure,
  pictureTile "Proofs.permitsFigure" "Proved properties" permitsFigure,
  pictureTile "Proofs.coversFigure" "Proved properties" coversFigure,
  shotTile "Shots.windowTour" windowTour, shotTile "Shots.trustPrompt" trustPrompt,
  shotTile "Shots.restrictedBanner" restrictedBanner, shotTile "Shots.library" library,
  shotTile "Shots.findWidget" findWidget, shotTile "Shots.searchFiles" searchFiles,
  shotTile "Shots.palette" palette, shotTile "Shots.completion" completion,
  shotTile "Shots.hover" hover, shotTile "Shots.themeDesigner" themeDesigner,
  shotTile "Shots.blueprintTab" blueprintTab, shotTile "Shots.markdownPreview" markdownPreview,
  shotTile "Shots.mathPreview" mathPreview]

/-- The figures registered in the manual's modules (`@[figure]`). -/
def entries : Array FigureEntry := site_figures%

/-- The names of the registered figures of the manual's own modules. -/
def registered : Array String :=
  (entries.map (·.decl)).filter (·.startsWith "IdeilManual.Figures.")

/-- An image scaled to fit in `w × h`, keeping its proportions. -/
def fit (im : Image) (w h : Nat) : Image :=
  let k := min (w.toFloat / im.width.toFloat) (h.toFloat / im.height.toFloat)
  let k := min k 1
  im.resize (max 1 (im.width.toFloat * k).toUInt64.toNat)
    (max 1 (im.height.toFloat * k).toUInt64.toNat)

/-- Draws the sheet into `out` in the theme `dark`. -/
def main (args : List String) : IO UInt32 := do
  let out := args.headD "manual-figures-sheet.png"
  let dark := args[1]? == some "dark"
  let pal := if dark then IdeilManual.Figures.dark else light
  let missing := registered.filter fun d => !tiles.any fun t => d.endsWith ("." ++ t.decl)
  unless missing.isEmpty do
    IO.eprintln s!"ideil-figures-sheet: not on the sheet: {missing}"
    return 1
  let cols := 3
  let cellW := 560
  let cellH := 380
  let gap := 24
  let head := 64
  let secH := 40
  -- the sections and the rows each takes
  let secs := tiles.foldl (init := (#[] : Array String)) fun a t =>
    if a.contains t.section_ then a else a.push t.section_
  let rowsOf (s : String) : Nat := ((tiles.filter (·.section_ == s)).size + cols - 1) / cols
  let height := head + secs.foldl (fun h s => h + secH + rowsOf s * (cellH + gap)) 0 + gap
  let width := gap + cols * (cellW + gap)
  -- labels first, as one drawing
  let mut labels : Array Shape := #[
    .text s!"IDEiL manual: every figure ({tiles.size}), drawn by PILean ({if dark then "dark"
      else "light"} theme)" ⟨gap.toFloat, 40⟩ 22 pal.ink .start 1.4]
  let mut places : Array (Tile × Nat × Nat) := #[]
  let mut y := head
  for s in secs do
    labels := labels.push (.text s ⟨gap.toFloat, (y + 28).toFloat⟩ 17 pal.accent .start 1.3)
    y := y + secH
    let ts := tiles.filter (·.section_ == s)
    for (t, i) in ts.zipIdx do
      let x := gap + (i % cols) * (cellW + gap)
      let ty := y + (i / cols) * (cellH + gap)
      labels := labels.push (.text t.decl ⟨x.toFloat, (ty + cellH - 4).toFloat⟩ 13 pal.muted)
      places := places.push (t, x, ty)
    y := y + rowsOf s * (cellH + gap)
  let mut sheet := ((Shape.group labels).toImage width height TextEngine.lettering pal.page).convert
    .rgba
  for (t, x, ty) in places do
    let im ← t.draw pal dark
    let th := fit im cellW (cellH - 24)
    sheet := sheet.alphaComposite th x ty
  match sheet.writePng with
  | .ok b =>
    IO.FS.writeBinFile out b
    IO.println s!"{out}: {tiles.size} figures, {width} × {height}"
  | .error e => IO.eprintln s!"ideil-figures-sheet: {e}"; return 1
  return 0
