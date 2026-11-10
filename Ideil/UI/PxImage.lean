import Ideil.UI.PxThemeEd

/-!
# The image tab's chrome in pixels (round 5 V6)

`docs/decisions/WP5-V6-panel.md` (image viewer). VS Code's image preview has no toolbar of its own
(its zoom is a status bar item); IDEIL keeps its row of controls, drawn as VS Code's toolbar
actions: `screen-full` (Fit), `1:1` as a small text action (no codicon names it), `zoom-in`,
`zoom-out`, each a 22 point action on the first row standing for its `[…]` cells (the cell rules,
the hand pointer and the scripts' cells keep working); the scale (`fit`, `150%`) and the info row
(`a.png 2×3 PNG 75 B`) in the UI font, dim. The picture itself is the texture (`View.images`).
-/

namespace Ideil.UI.PxImage

open Ideil.Term

/-- The controls: (action, icon or 0 for text, label, box, first cell column). -/
def controls (s : State) : Array (RunImage.Action × Nat × String × PxRect × Nat) := Id.run do
  if !s.cur.kind.isImage || s.overlay.isSome then return #[]
  let l := layout s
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
      | .zoomIn => (Codicon.cp "zoom-in", "Zoom In") | .zoomOut => (Codicon.cp "zoom-out", "Zoom Out")
    let w := if cp == 0 then s.uiMetrics.widthPt 12 600 t + 10 else 22
    out := out.push (a, cp, t, (⟨x, y0 + (ch - min ch 20) / 2, w, min ch 20⟩ : PxRect), l.text.x + bx)
    x := x + w + 4
  return out

def ops (s : State) : Array ChromeOp := Id.run do
  let cs := controls s
  if cs.isEmpty then return #[]
  let some p := (layout s).px | return #[]
  let l := layout s
  let th := s.theme
  let m := s.uiMetrics
  let bg := th.editor.bg
  let ch := p.geom.cellH / 100
  let (x0, y0) := p.cellPt p.tiles l.text.x l.text.y
  let x1 := p.colX (l.text.x + l.text.w)
  let fg := PxThemeEd.fgOf s .iconFg th.dim.fg
  let mut out : Array ChromeOp := #[.rect x0 y0 (x1 - min x1 x0) ch bg]
  for (_, cp, t, b, _) in cs do
    if s.hoverPt.any fun (x, y) => b.contains x y then out := out.push (.rect b.x b.y b.w b.h (PxThemeEd.bgOf s .toolbarHoverBg th.tabActiveBg) VsM.radiusSmall)
    if cp == 0 then out := out.push (.text (b.x + 5) (b.y + (b.h - min b.h (m.lineBox 12 600)) / 2) t 12 fg 600)
    else if m.icons then out := out.push (.icon cp (b.x + 3) (b.y + (b.h - min b.h 16) / 2) 16 fg)
  let lastX := ((cs.back?.map fun (_, _, _, b, _) => b.x + b.w)).getD x0
  out := out.push (.text (lastX + 10) (y0 + (ch - min ch (m.lineBox 12)) / 2) (Image.scaleText s.cur.img.scalePct) 12 th.dim.fg)
  -- the info row (the last row of the area)
  let a := RunImage.area l
  if a.h ≥ 2 then
    let (_, yb) := p.cellPt p.tiles l.text.x (a.y + a.h - 1)
    if let .image info := s.cur.kind then
      out := out ++ #[.rect x0 yb (x1 - min x1 x0) ch bg,
        .text x0 (yb + (ch - min ch (m.lineBox 12)) / 2) (m.ellipsize 12 400 (State.imageMessage s.doc.path info) (x1 - min x1 x0)) 12 th.dim.fg]
  return out

/-- The cell a point on a control stands for (its label's middle cell). -/
def cellAt? (s : State) (x y : Nat) : Option (Nat × Nat) := do
  let (_, _, _, _, c) ← (controls s).find? (·.2.2.2.1.contains x y)
  return (c + 1, (layout s).text.y)

def targets (s : State) : Array (String × PxRect) :=
  (controls s).map fun (a, _, _, b, _) =>
    (s!"image.{match a with | .fit => "fit" | .actual => "actual" | .zoomIn => "zoomIn" | .zoomOut => "zoomOut"}", b)

end Ideil.UI.PxImage
