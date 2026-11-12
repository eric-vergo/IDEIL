/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.PxThemeEd

/-!
# The image tab's chrome in pixels

VS Code's image preview has no toolbar of its own
(its zoom is a status bar item); IDEiL keeps its row of controls, drawn as VS Code's toolbar
actions: `screen-full` (Fit), `1:1` as a small text action (no codicon names it), `zoom-in`,
`zoom-out`, each a 22 point action on the first row standing for its `[…]` cells (the cell rules,
the hand pointer and the scripts' cells keep working); the scale (`fit`, `150%`) and the info row
(`a.png 2×3 PNG 75 B`) in the UI font, dim. The picture itself is the texture (`View.images`).

## References

* `docs/decisions/WP5-V6-panel.md`: the image viewer's chrome.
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

/-- The painter of the image tab's control row in points: its background, the hovered action's
pill, each action's icon or text, the scale and the info row; empty for another tab kind. -/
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
  -- the scale and the file's facts are status bar items now (VS Code's image preview
  -- entries: `Chrome.statusRightParts`); the info row's cells are covered (the picture's area)
  let a := RunImage.area l
  if a.h ≥ 2 then
    let (_, yb) := p.cellPt p.tiles l.text.x (a.y + a.h - 1)
    out := out.push (.rect x0 yb (x1 - min x1 x0) ch bg)
  return out

/-- The cell a point on a control stands for (its label's middle cell). -/
def cellAt? (s : State) (x y : Nat) (l : Layout := layout s)
    (cs : Array (RunImage.Action × Nat × String × PxRect × Nat) := controls s l) : Option
      (Nat × Nat) := do
  let (_, _, _, _, c) ← cs.find? (·.2.2.2.1.contains x y)
  return (c + 1, l.text.y)

/-- The named targets in points: `image.fit`, `image.actual`, `image.zoomIn` and `image.zoomOut`,
one per shown control. -/
def targets (s : State) (l : Layout := layout s) : Array (String × PxRect) :=
  (controls s l).map fun (a, _, _, b, _) =>
    let name := match a with
      | .fit => "fit" | .actual => "actual" | .zoomIn => "zoomIn" | .zoomOut => "zoomOut"
    (s!"image.{name}", b)

end Ideil.UI.PxImage
