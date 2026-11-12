/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.View
import Ideil.UI.Codicon
import Ideil.UI.PxPick

/-!
# The key reference in pixels

The key reference (`Mode.help`, F1) is a cell box in the reducer; here it is an IDEiL page in the
chrome's style (`docs/decisions/WP5-V5-pages.md`): a centred widget like the quick pick
(`quickInput` background, a 1 point `widget.border`, radius 8, `shadow-xl`), a 35 point header (the
title 13 semibold, a 22 point `close` action), 22 point rows in the UI font: each command's title on
the left, its keys as VS Code's key caps (`PxPick`'s `.monaco-keybinding-key`) on the right; the
legend rows at the end dim. The reducer's cell box and scroll (`helpScroll`, the wheel, Up / Down)
stay the truth: the rows scroll by the same fraction of their height.

The pixel painter of `VM.Help.HelpVM`: `hits` places the box and the close action, `ops` draws over
them. The layer is modal (`hitOf`): a press on the close action is the cell box's `[×]`, a press
inside the widget stays inside the cell box, outside it closes.
-/

namespace Ideil.UI.PxHelp

open Ideil.Term Ideil.UI.VM Ideil.UI.VM.Help

/-- The height of a key reference row (points). -/
def rowH : Nat := 22
/-- The height of the key reference header (points). -/
def headH : Nat := 35
/-- The width of the key reference box (points). -/
def width : Nat := 620

/-- The page's targets in points (the close action on top of the box); empty while the reference is
closed or without pixel geometry. -/
def hits (vm : HelpVM) (l : Layout) : Hits Target := Id.run do
  let some p := l.px | return #[]
  let top := p.title.y + p.title.h + 8
  let bottom := p.status.y - min p.status.y 8
  let room := bottom - min bottom top
  let h := min room (headH + vm.rows.size * rowH + 8 + 2)
  let w := min width (p.window.w - min p.window.w 32)
  let box : PxRect := ⟨(p.window.w - min p.window.w w) / 2, top + (room - min room h) / 2, w, h⟩
  let close : PxRect :=
    ⟨box.x + box.w - min (box.x + box.w) (8 + 22), box.y + (headH - 22) / 2 + 1, 22, 22⟩
  return #[(.box, box), (.close, close)]

/-- The rows' viewport of a page in `box`. -/
private def viewOf (box : PxRect) : PxRect :=
  ⟨box.x + 1, box.y + 1 + headH, box.w - min box.w 2, box.h - min box.h (headH + 2 + 4)⟩

/-- The page's ops over its targets `hs` (`hits`). -/
def ops (vm : HelpVM) (s : State) (hs : Hits Target) : Array ChromeOp := Id.run do
  let some b := hs.get? .box | return #[]
  let some c := hs.get? .close | return #[]
  let th := s.theme
  let m := s.uiMetrics
  let bg := s.theme.bgOr .widget th.popup.bg
  let fg := th.popup.fg
  let dim := th.dim.fg
  let border := s.theme.fgOr .widgetBorder th.borderLine
  let v := viewOf b
  -- the scroll in points: the reducer's row scroll as a fraction of its largest value
  let total := vm.rows.size * rowH
  let maxOff := total - min total v.h
  let off := if vm.maxScroll == 0 then 0 else min maxOff (vm.scroll * maxOff / vm.maxScroll)
  let mut out : Array ChromeOp := #[.shadow b.x b.y b.w b.h (.rgb 0 0 0) VsM.radius 20 38,
    .rect b.x b.y b.w b.h bg VsM.radius]
  out := out.push
    (.text (b.x + 16) (b.y + 1 + (headH - min headH (m.lineBox 13 600)) / 2) "Keyboard Shortcuts" 13
      fg 600)
  let hint := "Esc closes · ↑ ↓ scroll"
  out := out.push
    (.text (c.x - min c.x (m.widthPt 12 400 hint + 12))
      (b.y + 1 + (headH - min headH (m.lineBox 12)) / 2) hint 12 dim)
  if hs.hover? s.hoverPt == some .close then
    out := out.push (.rect c.x c.y c.w c.h (s.theme.bgOr .toolbarHoverBg bg) VsM.radiusSmall)
  if m.icons then
    out := out.push (.icon (Codicon.cp "close") (c.x + 3) (c.y + 3) 16 (s.theme.fgOr .iconFg dim))
  out := out.push (.rect (b.x + 1) (b.y + headH) (b.w - min b.w 2) 1 border)
  out := out.push (.clip v.x v.y v.w v.h)
  for i in [0:vm.rows.size] do
    let y := v.y + 4 + i * rowH
    if y + rowH < v.y + off || y > v.y + off + v.h then continue
    let y := y - min y off
    let r : PxRect := ⟨v.x + 4, y, v.w - min v.w 8, rowH⟩
    let row := vm.rows[i]!
    if row.keys.isEmpty && row.title.isEmpty then continue
    -- a row is not a target (a press on it stays inside the box): its hover is the painter's own
    if s.hoverPt.any (fun (x, yy) => r.contains x yy) && !row.legend then
      out := out.push (.rect r.x r.y r.w r.h (s.theme.bgOr .listHover bg) VsM.radiusSmall)
    let ty := r.y + (rowH - min rowH (m.lineBox 13)) / 2
    if row.legend then
      -- the legend: the glyphs (`E / W / I`) and what they mean, both dim
      out := out.push (.text (r.x + 12) ty row.keys 13 fg)
      out :=
        out.push (.text (r.x + 200) ty (m.ellipsize 13 400 row.title (r.w - min r.w 212)) 13 dim)
    else
      let kr := r.x + r.w - 12
      let (kops, kx) := PxPick.keyCapOps s row.keys kr r.y false
      out := out ++ kops
      out :=
        out.push (.text (r.x + 12) ty (m.ellipsize 13 400 row.title (kx - min kx (r.x + 24))) 13 fg)
  out := out.push .unclip
  -- a slider while the rows are longer than the view
  let total := total + 8
  if total > v.h && v.h > 0 then
    let sh := max 20 (v.h * v.h / total)
    let sy := v.y + (v.h - min v.h sh) * off / max 1 (total - min total v.h)
    out := out.push
      (.rect (b.x + b.w - min (b.x + b.w) 10) sy 8 sh (s.theme.bgOr .scrollbarSliderBg dim)
        VsM.radiusSmall)
  out := out.push (.stroke b.x b.y b.w b.h border 1 VsM.radius)
  return out

/-- What a target stands for in the reducer's grid (`cols × rows`): the close action the cell box's
`[×]`, the box a cell inside the cell box (swallowed). -/
def hitOf (vm : HelpVM) (cols rows : Nat) : Target → PointHit :=
  let ch := CellHelp.cellHits (CellHelp.rect vm cols rows)
  fun t => match ch.get? t with
    | some r => if t == .box then .cell (r.x + 1) (r.y + 2) else .cell r.x r.y
    | none => .offGrid

/-- The page's layer of the GUI hit map: modal while open (a point outside the page stands for no
cell: a press there closes the reference). -/
def layer (vm : HelpVM) (s : State) (hs : Hits Target) : Layer :=
  Layer.modal .help hs (hitOf vm s.cols s.rows)

/-- The page's frame parts for state `s` (layout `l`): its view model and targets, `none` while
closed. -/
def frame? (s : State) (l : Layout := layout s) : Option (HelpVM × Hits Target) := do
  let vm ← VM.Help.compute s
  let hs := hits vm l
  if hs.isEmpty then none
  return (vm, hs)

/-- The reference's named targets in points; empty while it is closed. -/
def targets (s : State) (l : Layout := layout s) : Array (String × PxRect) :=
  ((frame? s l).map (·.2.named)).getD #[]

end Ideil.UI.PxHelp
