/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.PxInfoBody
import Ideil.UI.PxGutter  -- the sample's gutter marks

/-!
# The theme editor's live sample on the pixel layer

`docs/decisions/WP5-V7-sample.md`. The sample's text rows are the editor's own row drawing
(`ThemeEditor.draw` → `View.drawRow`, cells); its mini infoview is the pane's: the cells come from
`Infoview.render` with the GUI's styles (`InfoviewState.gui`) and the prose / control rows from
`PxInfoBody.rowOps`, the pane's pixel drawing, over the sample's rows. The `│` / `─` rules become
1 point lines (the cards' borders), the status strip the status bar's look (its background, the UI
font at 12). So the sample cannot drift from the editor and the infoview it previews.
-/

namespace Ideil.UI.PxThemeSample

open Ideil.Term ThemeEditor

/-- The painter of the theme editor's live sample on the pixel layer in points: the rules as 1
point lines, the status strip, and the infoview's prose and control rows; empty outside a theme
editor tab. -/
def ops (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  if s.cur.kind != .themeEditor || s.cur.themeEd.picker.isSome then return #[]
  let some p := l.px | return #[]
  let some g := sampleGeo (area l) | return #[]
  let th := s.theme
  let m := s.uiMetrics
  let ts := p.tiles
  let cw := p.geom.cellW
  let ch := p.geom.cellH / 100
  let bg := th.editor.bg
  let line := th.borderLine
  let mut out : Array ChromeOp := #[]
  -- the rule between the list and the sample: a 1 point line over its cells
  let (rx0, ry0) := p.cellPt ts g.rule.x g.rule.y
  if g.side then
    out := out ++
      #[.rect rx0 ry0 (cw / 100) (g.rule.h * ch) bg,
        .rect (rx0 + cw / 200) ry0 1 (g.rule.h * ch) line]
  else
    out := out ++
      #[.rect rx0 ry0 (g.rule.w * cw / 100) ch bg,
        .rect rx0 (ry0 + ch / 2) (g.rule.w * cw / 100) 1 line]
  -- the gutter's marks as the editor's codicons (the cells are blank)
  if m.icons then out := out ++ PxGutter.groupOps (sampleState s) p (some (sampleLayout l g))
  -- the mini infoview: its rule, then the pane's pixel rows over its cells
  if g.ivH > 0 then
    let (x, y) := p.cellPt ts g.rx g.ivY
    let w := g.rw * cw / 100
    out := out ++ #[.rect x y w ch bg, .rect x (y + ch / 2) w 1 line]
    let st : Infoview.InfoviewState := { sampleIv with gui := true }
    let b := Infoview.buildAll st th g.rw
    let mut rs : Array PxInfoBody.Row := #[]
    for r in [0:g.ivH - 1] do
      if r ≥ b.rows.size then break
      let (rx, ry) := p.cellPt ts g.rx (g.ivY + 1 + r)
      let cells := b.rows.getD r #[]
      let lead := cells.size > 3 && (cells.extract 0 3).all (·.ch == ' ') && cells[3]!.ch != ' '
      rs := rs.push
        { k := r, box := ⟨rx, ry, w, ch⟩, role := b.roles.getD r .plain,
          toggle := b.toggles.getD r none, lead }
    out := out ++ PxInfoBody.rowOps s st rs
  -- the status strip in the status bar's look
  if g.rh > 0 then
    let (x, y) := p.cellPt ts g.status.x g.status.y
    let w := g.status.w * cw / 100
    let sbg :=
      s.theme.bgOr .status (match th.status.bg with | .default => th.tabInactiveBg | c => c)
    let sfg := match th.status.fg with | .default => th.editor.fg | c => c
    out := out.push (.rect x y w ch sbg)
    let items := (sampleStatus.splitOn "   ").filter (!·.trimAscii.isEmpty)
    let mut ix := x + 8
    for it in items do
      let t := it.trimAscii.toString
      out := out.push (.text ix (y + (ch - min ch (m.lineBox 12)) / 2) t 12 sfg)
      ix := ix + m.widthPt 12 400 t + 16
  return out

end Ideil.UI.PxThemeSample
