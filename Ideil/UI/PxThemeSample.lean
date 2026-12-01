/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.PxThemeEd

/-!
# The preview of the theme designer on the pixel layer

The preview of the designer is a built-in scene. The own pipeline of the app composes it at the size
of the preview, and embeds it in the window frame (`Draw.designerEmbed`). Its map, its reach and the
probe are in scene points. This painter draws over it:

- The probe line in the UI font. It shows what paints the element under the pointer (`s.hoverPt`).
  Thus a move over the preview changes these ops, and the GUI draws a frame for it. Otherwise, it
  shows the probed element (a click, `t`), and otherwise the selection.
- The hover outline: a 1 point stroke in `focusBorder` around the element under the pointer. The
  element is the box of an op, or the run of cells in its row that the same values paint.
- The outlines of the selection: a 1 point stroke in `list.highlightForeground` around each box of
  its reach (`Cache.reach`, where an edit of the selection shows).

The outlines are clipped to the preview.
-/

namespace Ideil.UI.PxThemeSample

open Ideil.Term ThemeEditor ThemePreview

/-- The place of the composed scene under window point (`x`, `y`) (scene points), when the preview
shows the scene there. -/
def scenePtAt? (s : State) (x y : Nat) (l : Layout := layout s) : Option (Nat × Nat) :=
  previewAt? s 0 0 (some (x, y)) l

/-- The place of the composed scene under the pointer. -/
def hoverAt? (s : State) (l : Layout := layout s) : Option (Nat × Nat) := do
  let (x, y) ← s.hoverPt
  scenePtAt? s x y l

/-- The run of cells of row `y` around cell `x` that the same values paint: (first column,
width). -/
def runAt (m : Paint.SlotMap) (x y : Nat) : Nat × Nat := Id.run do
  let mk := m.cellMark (y * m.cols + x)
  let mut a := x
  while a > 0 && m.cellMark (y * m.cols + a - 1) == mk do a := a - 1
  let mut b := x + 1
  while b < m.cols && m.cellMark (y * m.cols + b) == mk do b := b + 1
  return (a, b - a)

/-- The box (scene points) of the element that `SlotMap.at?` gives for scene point (`x`, `y`). This
is the topmost op over the cells there. Otherwise, it is the run of cells in its row that the same
values paint. Otherwise, it is the topmost op under the cells. -/
def elemBox? (m : Paint.SlotMap) (x y : Nat) : Option Paint.Box := Id.run do
  let band := m.index.getD (y / 16) #[]
  let mut i := band.size
  while i > 0 do
    i := i - 1
    let o := m.ops[band[i]!]!
    if o.over && o.hits x y then return some o.box
  if let some (c, r) := m.cellAt? x y then
    if m.shown.getD (r * m.cols + c) false then
      let (a, n) := runAt m c r
      let b0 := m.cellBox? r a
      let b1 := m.cellBox? r (a + n - 1)
      match b0, b1 with
      | some p, some q => return some ⟨p.x, p.y, q.x + q.w - min (q.x + q.w) p.x, p.h⟩
      | _, _ => return none
  i := band.size
  while i > 0 do
    i := i - 1
    let o := m.ops[band[i]!]!
    if !o.over && o.hits x y then return some o.box
  return none

/-- The text of the probe line in the GUI: the element under the pointer when the pointer is over
the preview. Otherwise, this is the probe line of the designer itself. -/
def probeText (s : State) (l : Layout := layout s) : String :=
  match hoverAt? s l with
  | some (x, y) => ThemeEditor.caption s ++ ThemeEditor.probeText s x y
  | none => probeLine s

/-- The pixel layer of the preview: the probe line, the outlines of the reach and the hover outline.
Empty outside the designer, or without its preview. -/
def ops (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let some G := PxThemeEd.geo? s l | return #[]
  let th := s.theme
  let m := s.uiMetrics
  let rg := G.rg
  let mut out : Array ChromeOp := #[]
  -- the probe line
  if !rg.probe.isEmpty then
    let b := G.pt rg.probe
    let (pr, o?) := probeRects rg
    let pb := G.pt pr
    let t := probeLineIn s rg (probeText s l)
    out := out ++ #[.rect b.x b.y b.w b.h th.editor.bg,
      .text (pb.x + 6) (PxThemeEd.mid s pb 12) (m.ellipsize 12 400 t (pb.w - min pb.w 12)) 12
        (s.theme.fgOr .sidebarFg th.editor.fg)]
    -- the Pair view: the other preview's caption under it
    if let some o := o? then
      let ob := G.pt o
      out := out.push (.text (ob.x + 6) (PxThemeEd.mid s ob 12)
        (m.ellipsize 12 400 (otherCaption s) (ob.w - min ob.w 12)) 12 th.dim.fg)
  let some c := cache? s | return out
  let some p := previewPt? s l | return out
  -- (at a reduced colour depth the preview is the terminal rendition in cells: no point outlines)
  if !c.inPoints || c.frame.cols == 0 || s.cur.themeEd.depthCaps?.isSome then return out
  let mut lines : Array ChromeOp := #[]
  -- where an edit of the selection shows
  if let some (_, bs) := c.reach then
    let col := s.theme.fgOr .listHighlight th.accent.fg
    for b in bs do
      if b.isEmpty || b.x ≥ p.w || b.y ≥ p.h then continue
      lines := lines.push (.stroke (p.x + b.x) (p.y + b.y) b.w b.h col 1)
  -- the element under the pointer
  if let some (x, y) := hoverAt? s l then
    if let some b := elemBox? c.map x y then
      lines := lines.push
        (.stroke (p.x + b.x) (p.y + b.y) b.w b.h (s.theme.fgOr .focusBorder th.accent.fg) 1)
  if lines.isEmpty then return out
  return (out.push (.clip p.x p.y p.w p.h) ++ lines).push .unclip

end Ideil.UI.PxThemeSample
