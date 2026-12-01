/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.PxThemeEd

/-!
# The chrome of the diff tab in pixels

`docs/design/chrome.md` (diff). This is the side-by-side diff editor of VS Code:

* A 1 point line splits the two sides (`diffEditor.border`, otherwise the widget border).
* The gutter shows the indicators of the changed rows as `+` and `−` codicons
  (`diffEditor.renderIndicators`: `add` and `remove`). Here they are in the colors of the inserted
  and removed lines. A changed row shows the colors of both halves, with a `diff-modified` dot.
* An overview ruler is at the right edge, with one mark for each changed row in its color
  (`editorOverviewRuler.added / deletedForeground`). Here the marks are the inserted and removed
  backgrounds at full strength.

The text and the line backgrounds stay in the cells (the editor font).
-/

namespace Ideil.UI.PxDiff

open Ideil.Term

/-- The painter of the chrome of the diff tab, in points. It draws the divider between the two
sides, the `+`, `−` and `diff-modified` indicators of the gutter, and the marks of the overview
ruler. Empty for another tab kind. -/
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
