/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.PxThemeEd

/-!
# The diff tab's chrome in pixels

`docs/decisions/WP5-V6-panel.md` (diff). VS Code's side-by-side diff editor: the two sides split by
a 1 point line (`diffEditor.border`, else the widget border), the changed rows' indicators in the
gutter as `+` / `−` codicons (`diffEditor.renderIndicators`: `add` / `remove`, here in the
inserted / removed line colours; a changed row shows both halves' colours with a `diff-modified`
dot), and an overview ruler at the right edge: one mark per changed row in its colour
(`editorOverviewRuler.added / deletedForeground`, here the inserted / removed backgrounds at full
strength). The text and the line backgrounds stay the cells (the editor font).
-/

namespace Ideil.UI.PxDiff

open Ideil.Term

/-- The painter of the diff tab's chrome in points: the divider between the two sides, the
gutter's `+` / `−` / `diff-modified` indicators and the overview ruler marks; empty for another
tab kind. -/
def ops (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let .diff d := s.cur.kind | return #[]
  let some p := l.px | return #[]
  let w := l.text.w
  if w < 3 || l.text.h == 0 then return #[]
  let th := s.theme
  let m := s.uiMetrics
  let cw := p.geom.cellW / 100
  let ch := p.geom.cellH / 100
  let lw := w / 2
  let (mx, my) := p.cellPt p.tiles (l.text.x + lw) l.text.y
  let bg := th.editor.bg
  let line := s.theme.fgOr .widgetBorder th.borderLine
  let addFg := th.gitAdded.fg
  let delFg := (th.diag .error).fg
  let numW := l.gutter.w - min l.gutter.w 2
  let mut out : Array ChromeOp :=
    #[.rect mx my cw (l.text.h * ch) bg, .rect (mx + cw / 2) my 1 (l.text.h * ch) line]
  for r in [0:l.text.h] do
    let i := s.scrollLine + r
    let some row := d.rows[i]? | break
    if row.kind == .equal then continue
    let (gx, gy) := p.cellPt p.tiles (l.gutter.x + numW + 1) (l.text.y + r)
    let (nm, col) := match row.kind with
      | .removed =>
        ("remove", delFg)
          | .added =>
          ("add", addFg) | _ => ("diff-modified", s.theme.fgOr .gitModified th.accent.fg)
    if m.icons then
      out :=
        out ++ #[.rect gx gy cw ch bg, .icon (Codicon.cp nm) gx (gy + (ch - min ch 12) / 2) 12 col]
  -- the overview ruler: the changed rows over the whole diff, at the card's right edge
  let n := d.rows.size
  if n > 0 then
    let ed := p.editor
    let top := my
    let hgt := l.text.h * ch
    let rx := ed.x + ed.w - min (ed.x + ed.w) 8
    -- runs of rows of one kind, one mark each
    let mut i := 0
    while i < n do
      let k := d.rows[i]!.kind
      let mut j := i + 1
      while j < n && d.rows[j]!.kind == k do j := j + 1
      if k != .equal then
        let y := top + i * hgt / n
        let c :=
          match k with
          | .removed => delFg | .added => addFg | _ => s.theme.fgOr .gitModified th.accent.fg
        out := out.push (.rect rx y 6 (max 2 ((j - i) * hgt / n)) c 0 160)
      i := j
  return out

end Ideil.UI.PxDiff
