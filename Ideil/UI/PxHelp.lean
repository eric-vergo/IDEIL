/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.View
import Ideil.UI.Codicon
import Ideil.UI.PxPick

/-!
# The key reference in pixels

The key reference (`Mode.help`, F1) is a cell box in the reducer. Here it is an IDEiL page in the
style of the chrome (`docs/design/chrome.md`):

* a centered widget like the quick pick (`quickInput` background, a 1 point `widget.border`, radius
  8, `shadow-xl`);
* a 35 point header (the title 13 semibold, a 22 point `close` action);
* 22 point rows in the UI font. Each row has the title of a command on the left, and its keys on the
  right. The keys are the key caps of VS Code (`.monaco-keybinding-key` of `PxPick`). The legend
  rows at the end are dim.

The reducer keeps the position of the page in points: `helpScroll` rows of 22 points and `helpSub`
points, with `VM.Help.pxMax` as its end. The wheel and the trackpad move it by their distance, as
the Keyboard Shortcuts list of VS Code scrolls by pixels. The keys move it by whole rows.

The rows are drawn moved up by this position, and cut at the view of the list. The slider is at its
exact share. The row under the pointer (`rowAt?`) is the hovered row.

This module is the pixel painter of `VM.Help.HelpVM`. `hits` places the box and the close action,
and `ops` draws over them. The layer is modal (`hitOf`):

* a press on the close action is the `[×]` of the cell box;
* a press inside the widget stays inside the cell box;
* a press outside the widget closes it.
-/

namespace Ideil.UI.PxHelp

open Ideil.Term Ideil.UI.VM Ideil.UI.VM.Help

/-- The height of a key reference row (points). -/
def rowH : Nat := VM.Help.pxRowH
/-- The height of the key reference header (points). -/
def headH : Nat := VM.Help.pxHeadH
/-- The width of the key reference box (points). -/
def width : Nat := VM.Help.pxWidth

/-- The targets of the page in points (the close action on top of the box). Empty when the reference
is closed, or without pixel geometry. -/
def hits (vm : HelpVM) (l : Layout) : Hits Target := Id.run do
  let some p := l.px | return #[]
  let box := VM.Help.pxBox p vm.rows.size
  let close : PxRect :=
    ⟨box.x + box.w - min (box.x + box.w) (8 + 22), box.y + (headH - 22) / 2 + 1, 22, 22⟩
  return #[(.box, box), (.close, close)]

/-- The viewport of the rows of a page in `box`. -/
private def viewOf (box : PxRect) : PxRect := VM.Help.pxView box

/-- The position of the list in points (`HelpVM.scroll` rows and `HelpVM.sub` points), and its
largest value for a page in `box`. At the largest value, the last row ends at the bottom of the
view. -/
def offsets (vm : HelpVM) (box : PxRect) : Nat × Nat :=
  let v := viewOf box
  let total := VM.Help.pxPad + vm.rows.size * rowH
  let maxOff := total - min total v.h
  (min maxOff (vm.scroll * rowH + vm.sub), maxOff)

/-- The slider of the page in `box`, when its rows are longer than the view. It has its band and its
thumb (at least 20 high). The band is the height of the view at the right edge of the box, 8 points
wide. The thumb is at the exact share of the position of the list (`offsets`), which follows the
part of a row. The value is `none` when all rows fit. -/
def slider? (vm : HelpVM) (box : PxRect) : Option (PxRect × PxRect) := do
  let v := viewOf box
  let (off, maxOff) := offsets vm box
  if maxOff == 0 || v.h == 0 then none
  let total := VM.Help.pxPad + vm.rows.size * rowH
  let sh := min v.h (max 20 (v.h * v.h / total))
  let x := box.x + box.w - min (box.x + box.w) 10
  return (⟨x, v.y, 8, v.h⟩, ⟨x, v.y + (v.h - min v.h sh) * off / maxOff, 8, sh⟩)

/-- The drawn row under point `y` of a page in `box` (its index into `HelpVM.rows`). The rows are
moved up by the position of the list (`offsets`). The value is `none` outside the view or after the
last row. -/
def rowAt? (vm : HelpVM) (box : PxRect) (x y : Nat) : Option Nat :=
  let v := viewOf box
  let off := (offsets vm box).1
  if !v.contains x y || y + off < v.y + VM.Help.pxPad then none else
  let i := (y + off - (v.y + VM.Help.pxPad)) / rowH
  if i < vm.rows.size then some i else none

/-- The ops of the page over its targets `hs` (`hits`). -/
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
  -- the position in points (the rows above the first shown and the part of it scrolled out)
  let (off, _) := offsets vm b
  let hovRow := s.hoverPt.bind fun (x, y) => rowAt? vm b x y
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
    if hovRow == some i && !row.legend then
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
  -- a slider while the rows are longer than the view, at the exact share of the position (it
  -- follows the part of a row; dragged by `PxScroll.overlayEvents`)
  if let some (_, t) := slider? vm b then
    out := out.push (.rect t.x t.y t.w t.h (s.theme.bgOr .scrollbarSliderBg dim) VsM.radiusSmall)
  out := out.push (.stroke b.x b.y b.w b.h border 1 VsM.radius)
  return out

/-- What a target stands for in the grid of the reducer (`cols × rows`). The close action stands for
the `[×]` of the cell box. The box stands for a cell inside the cell box, which takes the press. -/
def hitOf (vm : HelpVM) (cols rows : Nat) : Target → PointHit :=
  let ch := CellHelp.cellHits (CellHelp.rect vm cols rows)
  fun t => match ch.get? t with
    | some r => if t == .box then .cell (r.x + 1) (r.y + 2) else .cell r.x r.y
    | none => .offGrid

/-- The layer of the page in the GUI hit map. It is modal when open. A point outside the page stands
for no cell, and a press there closes the reference. -/
def layer (vm : HelpVM) (s : State) (hs : Hits Target) : Layer :=
  Layer.modal .help hs (hitOf vm s.cols s.rows)

/-- The frame parts of the page for state `s` (layout `l`): its view model and targets. The value is
`none` when the page is closed. -/
def frame? (s : State) (l : Layout := layout s) : Option (HelpVM × Hits Target) := do
  let vm ← VM.Help.compute s
  let hs := hits vm l
  if hs.isEmpty then none
  return (vm, hs)

/-- The named targets of the reference in points. Empty when the reference is closed. -/
def targets (s : State) (l : Layout := layout s) : Array (String × PxRect) :=
  ((frame? s l).map (·.2.named)).getD #[]

end Ideil.UI.PxHelp
