/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.PxThemeEd

/-!
# The image tab's chrome in pixels

VS Code's image preview has no toolbar of its own
(its zoom is a status bar item); IDEiL keeps its row of controls, drawn as VS Code's toolbar
actions on the first row: `screen-full` (Fit), `1:1` as a small text action (no codicon names
it, as wide as its text), `zoom-in`, `zoom-out` (22 points each), each standing for its `[…]` cells
(the cell rules, the hand pointer and the scripts' cells keep working). The scale and the file's
facts are status bar items, as in VS Code's image preview (`Chrome.statusRightParts`). The bottom
row covers the reducer's info row: while the file is being read it says `a.png checking…` in the
UI font, dim, and for an image PILean generated it shows the source line as a link
(`sourceBox?`). The picture itself is the texture (`View.images`).

## References

* `docs/design/images-and-figures.md`: the image viewer; `docs/design/chrome.md`: the toolbar
  actions' metrics.
-/

namespace Ideil.UI.PxImage

open Ideil.Term

/-- The controls: (action, icon or 0 for text, label, box, first cell column). -/
def controls (s : State) (l : Layout := layout s) :
    Array (RunImage.Action × Nat × String × PxRect × Nat) := Id.run do
  if !s.cur.kind.isImage || s.overlay.isSome then return #[]
  let some p := l.px | return #[]
  if l.text.h < 2 then return #[]
  let (x0, y0) := p.cellPt p.tiles l.text.x l.text.y
  let ch := p.geom.cellH / 100
  let mut x := x0
  let mut out := #[]
  for (bx, label, a) in RunImage.buttons do
    if bx + label.length > l.text.w then continue
    let (cp, t) := match a with
      | .fit => (Codicon.cp "screen-full", "Fit") | .actual => (0, "1:1")
      | .zoomIn =>
        (Codicon.cp "zoom-in", "Zoom In") | .zoomOut => (Codicon.cp "zoom-out", "Zoom Out")
    let w := if cp == 0 then s.uiMetrics.widthPt 12 600 t + 10 else 22
    out :=
      out.push (a, cp, t, (⟨x, y0 + (ch - min ch 20) / 2, w, min ch 20⟩ : PxRect), l.text.x + bx)
    x := x + w + 4
  return out

/-- The painter of the image tab's rows in points: the control row's background, the hovered
action's pill and each action's icon or text; the bottom row's background with the `checking…`
note while the file is read and the source line of a generated image (its pill under the
pointer); empty for another tab kind. -/
def ops (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let cs := controls s l
  if cs.isEmpty then return #[]
  let some p := l.px | return #[]
  let th := s.theme
  let m := s.uiMetrics
  let bg := th.editor.bg
  let ch := p.geom.cellH / 100
  let (x0, y0) := p.cellPt p.tiles l.text.x l.text.y
  let x1 := p.colX (l.text.x + l.text.w)
  let fg := s.theme.fgOr .iconFg th.dim.fg
  let mut out : Array ChromeOp := #[.rect x0 y0 (x1 - min x1 x0) ch bg]
  for (_, cp, t, b, _) in cs do
    if s.hoverPt.any fun (x, y) => b.contains x y then
      out := out.push
        (.rect b.x b.y b.w b.h (s.theme.bgOr .toolbarHoverBg th.tabActiveBg) VsM.radiusSmall)
    if cp == 0 then
      out := out.push (.text (b.x + 5) (b.y + (b.h - min b.h (m.lineBox 12 600)) / 2) t 12 fg 600)
    else if m.icons then out := out.push (.icon cp (b.x + 3) (b.y + (b.h - min b.h 16) / 2) 16 fg)
  -- the scale and the file's facts are status bar items (VS Code's image preview entries:
  -- `Chrome.statusRightParts`); the info row's cells are covered (the picture's area)
  let a := RunImage.area l
  if a.h ≥ 2 then
    let (_, yb) := p.cellPt p.tiles l.text.x (a.y + a.h - 1)
    out := out.push (.rect x0 yb (x1 - min x1 x0) ch bg)
    -- the source line of an image PILean generated, in the row the info row had
    if let .image info := s.cur.kind then
      -- the file still being read: the row says so (no picture is drawn meanwhile)
      if info.checking.isSome then
        let t := s!"{s.doc.path.fileName.getD s.doc.path.toString} checking…"
        out := out.push
          (.text (x0 + 4) (yb + (ch - min ch (m.lineBox 12 400)) / 2) t 12 th.dim.fg 400)
      -- the file read again and no picture now: why (no picture, no source line)
      else if let some why := info.unreadable then
        out := out.push
          (.text (x0 + 4) (yb + (ch - min ch (m.lineBox 12 400)) / 2) why 12 th.dim.fg 400)
      if let some src := info.source then
        let t := src.row
        let tw := m.widthPt 12 400 t
        let ty := yb + (ch - min ch (m.lineBox 12 400)) / 2
        let link := s.theme.fgOr .abbrevFg th.accent.fg
        if s.hoverPt.any fun (x, y) => x0 ≤ x && x < x0 + 8 + tw && yb ≤ y && y < yb + ch then
          out := out.push (.rect x0 yb (min (tw + 8) (x1 - min x1 x0)) ch
            (s.theme.bgOr .toolbarHoverBg th.tabActiveBg) VsM.radiusSmall)
        out := out.push (.text (x0 + 4) ty t 12 link 400)
  return out

/-- The cell a point on a control stands for (its label's middle cell). -/
def cellAt? (s : State) (x y : Nat) (l : Layout := layout s)
    (cs : Array (RunImage.Action × Nat × String × PxRect × Nat) := controls s l) : Option
      (Nat × Nat) := do
  let (_, _, _, _, c) ← cs.find? (·.2.2.2.1.contains x y)
  return (c + 1, l.text.y)

/-- The source line's box in points (the bottom row of the image tab), when the image carries a
source record. -/
def sourceBox? (s : State) (l : Layout := layout s) : Option PxRect := do
  let .image info := s.cur.kind | none
  let src ← info.source
  if (controls s l).isEmpty then none
  let p ← l.px
  let a := RunImage.area l
  if a.h < 2 then none
  let (x0, yb) := p.cellPt p.tiles l.text.x (a.y + a.h - 1)
  let x1 := p.colX (l.text.x + l.text.w)
  let w := min (s.uiMetrics.widthPt 12 400 src.row + 8) (x1 - min x1 x0)
  some ⟨x0, yb, w, p.geom.cellH / 100⟩

/-- The named targets in points: `image.fit`, `image.actual`, `image.zoomIn` and `image.zoomOut`,
one per shown control, and `image.source` for the source line. -/
def targets (s : State) (l : Layout := layout s) : Array (String × PxRect) :=
  (controls s l).map (fun (a, _, _, b, _) =>
    let name := match a with
      | .fit => "fit" | .actual => "actual" | .zoomIn => "zoomIn" | .zoomOut => "zoomOut"
    (s!"image.{name}", b)) ++ ((sourceBox? s l).map (("image.source", ·))).toArray

end Ideil.UI.PxImage
