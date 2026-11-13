/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.PxThemeEd

/-!
# The theme designer's preview on the pixel layer

The designer's preview is a built-in scene drawn by the app's own code; in the GUI it shows the
scene's cells (the terminal's rendition of it, `ThemeEditor/Preview.lean`) until the GUI
compositor lands. This painter adds the preview's pixel layer over those cells:

- the probe line in the UI font: what paints the element under the pointer (`s.hoverPt`, so a
  move over the preview changes these ops and the GUI draws a frame for it), else the probed
  element (a click, `t`), else the selection;
- the hover outline: a 1 point frame in `focusBorder` around the element under the pointer (the
  run of cells in its row that the same values paint);
- the selection's outlines: a 1 point frame in `list.highlightForeground` around every box of its
  reach (`Cache.reach`, where an edit of the selection shows), as cell outlines on the rendition.

The outlines are clipped to the preview.
-/

namespace Ideil.UI.PxThemeSample

open Ideil.Term ThemeEditor ThemePreview

/-- The scene cell under window point (`x`, `y`), when the preview shows the scene there. -/
def sceneCellAt? (s : State) (G : PxThemeEd.Geo) (x y : Nat) : Option (Nat × Nat) := do
  let (col, row) ← G.px.cellAt? G.px.tiles x y true
  sceneCell? s col row

/-- The scene cell under the pointer. -/
def hoverCell? (s : State) (G : PxThemeEd.Geo) : Option (Nat × Nat) := do
  let (x, y) ← s.hoverPt
  sceneCellAt? s G x y

/-- The run of cells of row `y` around cell `x` that the same values paint: (first column,
width). -/
def runAt (m : Paint.SlotMap) (x y : Nat) : Nat × Nat := Id.run do
  let mk := m.cellMark (y * m.cols + x)
  let mut a := x
  while a > 0 && m.cellMark (y * m.cols + a - 1) == mk do a := a - 1
  let mut b := x + 1
  while b < m.cols && m.cellMark (y * m.cols + b) == mk do b := b + 1
  return (a, b - a)

/-- The probe line's text in the GUI: the element under the pointer when it is over the
preview, else the designer's own probe line. -/
def probeText (s : State) (G : PxThemeEd.Geo) : String :=
  match hoverCell? s G with
  | some (x, y) => caption s ++ ThemeEditor.probeText s x y
  | none => probeLine s

/-- The preview's pixel layer: the probe line, the reach's outlines and the hover outline; empty
outside the designer or without its preview. -/
def ops (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let some G := PxThemeEd.geo? s l | return #[]
  let th := s.theme
  let m := s.uiMetrics
  let rg := G.rg
  let mut out : Array ChromeOp := #[]
  -- the probe line
  if !rg.probe.isEmpty then
    let b := G.pt rg.probe
    let t := probeText s G
    out := out ++ #[.rect b.x b.y b.w b.h th.editor.bg,
      .text (b.x + 6) (PxThemeEd.mid s b 12) (m.ellipsize 12 400 t (b.w - min b.w 12)) 12
        (s.theme.fgOr .sidebarFg th.editor.fg)]
  let pr := rg.preview
  let some c := cache? s | return out
  if pr.isEmpty || c.frame.cols == 0 then return out
  let w := min c.frame.cols pr.w
  let h := min c.frame.rows pr.h
  let clip := G.pt ⟨pr.x, pr.y, w, h⟩
  let box (bx by_ bw bh : Nat) : PxRect := G.pt ⟨pr.x + bx, pr.y + by_, bw, bh⟩
  let mut lines : Array ChromeOp := #[]
  -- where an edit of the selection shows
  if let some (_, bs) := c.reach then
    let col := s.theme.fgOr .listHighlight th.accent.fg
    for bx in bs do
      if bx.x ≥ w || bx.y ≥ h || bx.isEmpty then continue
      let r := box bx.x bx.y (min bx.w (w - bx.x)) (min bx.h (h - bx.y))
      lines := lines.push (.stroke r.x r.y r.w r.h col 1)
  -- the element under the pointer
  if let some (x, y) := hoverCell? s G then
    if x < c.map.cols && y < c.map.rows then
      let (a, n) := runAt c.map x y
      let r := box a y (min n (w - min w a)) 1
      lines := lines.push (.stroke r.x r.y r.w r.h (s.theme.fgOr .focusBorder th.accent.fg) 1)
  if lines.isEmpty then return out
  return (out.push (.clip clip.x clip.y clip.w clip.h) ++ lines).push .unclip

end Ideil.UI.PxThemeSample
