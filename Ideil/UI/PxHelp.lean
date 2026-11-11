import Ideil.UI.View
import Ideil.UI.Codicon
import Ideil.UI.PxPick

/-!
# The key reference in pixels (round 5 V5, VIS-047)

The key reference (`Mode.help`, F1) was a cell box. Here it is an IDEiL page in the chrome's
style (`docs/decisions/WP5-V5-pages.md`): a centred widget like the quick pick (`quickInput`
background, a 1 point `widget.border`, radius 8, `shadow-xl`), a 35 point header (the title 13
semibold, a 22 point `close` action), 22 point rows in the UI font: each command's title on the
left, its keys as VS Code's key caps (`PxPick`'s `.monaco-keybinding-key`) on the right; the legend
rows at the end dim. The reducer's cell box and scroll (`helpScroll`, the wheel, Up / Down) are
unchanged: the rows scroll by the same fraction of their height; a press on the close action is
the cell box's `[×]`, a press inside the widget stays inside the cell box, outside it closes.
-/

namespace Ideil.UI.PxHelp

open Ideil.Term

def bgOf (s : State) (x : ThemeSlot) (d : Color) : Color := match (s.theme.get x).bg with | .default => d | c => c
def fgOf (s : State) (x : ThemeSlot) (d : Color) : Color := match (s.theme.get x).fg with | .default => d | c => c

def rowH : Nat := 22
def headH : Nat := 35
def width : Nat := 620

/-- A reference line as `(keys, title)` (cut at the first run of two or more spaces); a blank line
is `("", "")`; a line without such a run is a title only. -/
def split (l : String) : String × String :=
  match l.splitOn "  " with
  | [] => ("", "")
  | [t] => ("", t.trimAscii.toString)
  | k :: rest => (k.trimAscii.toString, (String.intercalate "  " rest).trimAscii.toString)

structure Geo where
  box : PxRect
  /-- The rows' viewport. -/
  view : PxRect
  close : PxRect
  /-- The body's lines (the title line dropped) and the scroll in points. -/
  lines : Array (String × String)
  off : Nat
  cells : Rect
deriving Inhabited

def geo? (s : State) : Option Geo := do
  if s.mode != .help then none
  let p ← (layout s).px
  let cells := KeyMap.helpRect s.cols s.rows true
  -- the commands' (keys, title) from the key map itself (the text lines lose the split when the
  -- keys are longer than their 22 columns), then the legend lines
  let refs := Command.all.filterMap fun c =>
    let ks := ", ".intercalate (KeyMap.shellKeysFor true c).toList
    if ks.isEmpty then none else some (ks, c.title)
  let all := KeyMap.helpLines true
  let legend := (all.extract (1 + refs.size) all.size).map split
  let lines := refs ++ legend
  let top := p.title.y + p.title.h + 8
  let bottom := p.status.y - min p.status.y 8
  let room := bottom - min bottom top
  let h := min room (headH + lines.size * rowH + 8 + 2)
  let w := min width (p.window.w - min p.window.w 32)
  let box : PxRect := ⟨(p.window.w - min p.window.w w) / 2, top + (room - min room h) / 2, w, h⟩
  let view : PxRect := ⟨box.x + 1, box.y + 1 + headH, box.w - min box.w 2, box.h - min box.h (headH + 2 + 4)⟩
  let close : PxRect := ⟨box.x + box.w - min (box.x + box.w) (8 + 22), box.y + (headH - 22) / 2 + 1, 22, 22⟩
  let maxS := KeyMap.helpMaxScroll s.rows true
  let total := lines.size * rowH
  let maxOff := total - min total view.h
  let off := if maxS == 0 then 0 else min maxOff (s.helpScroll * maxOff / maxS)
  return { box, view, close, lines, off, cells }

def ops (s : State) : Array ChromeOp := Id.run do
  let some G := geo? s | return #[]
  let th := s.theme
  let m := s.uiMetrics
  let b := G.box
  let bg := bgOf s .widget th.popup.bg
  let fg := th.popup.fg
  let dim := th.dim.fg
  let border := fgOf s .widgetBorder th.borderLine
  let mut out : Array ChromeOp := #[.shadow b.x b.y b.w b.h (.rgb 0 0 0) VsM.radius 20 38,
    .rect b.x b.y b.w b.h bg VsM.radius]
  out := out.push (.text (b.x + 16) (b.y + 1 + (headH - min headH (m.lineBox 13 600)) / 2) "Keyboard Shortcuts" 13 fg 600)
  let hint := "Esc closes · ↑ ↓ scroll"
  out := out.push (.text (G.close.x - min G.close.x (m.widthPt 12 400 hint + 12)) (b.y + 1 + (headH - min headH (m.lineBox 12)) / 2) hint 12 dim)
  let c := G.close
  if s.hoverPt.any fun (x, y) => c.contains x y then out := out.push (.rect c.x c.y c.w c.h (bgOf s .toolbarHoverBg bg) VsM.radiusSmall)
  if m.icons then out := out.push (.icon (Codicon.cp "close") (c.x + 3) (c.y + 3) 16 (fgOf s .iconFg dim))
  out := out.push (.rect (b.x + 1) (b.y + headH) (b.w - min b.w 2) 1 border)
  let v := G.view
  out := out.push (.clip v.x v.y v.w v.h)
  let legend := (KeyMap.helpLines true).size - (KeyMap.referenceLines true).size - 1
  for i in [0:G.lines.size] do
    let y := v.y + 4 + i * rowH
    if y + rowH < v.y + G.off || y > v.y + G.off + v.h then continue
    let y := y - min y G.off
    let r : PxRect := ⟨v.x + 4, y, v.w - min v.w 8, rowH⟩
    let (keys, title) := G.lines[i]!
    if keys.isEmpty && title.isEmpty then continue
    let isLegend := i + legend ≥ G.lines.size
    if s.hoverPt.any (fun (x, yy) => r.contains x yy) && !isLegend then
      out := out.push (.rect r.x r.y r.w r.h (bgOf s .listHover bg) VsM.radiusSmall)
    let ty := r.y + (rowH - min rowH (m.lineBox 13)) / 2
    if isLegend then
      -- the legend: the glyphs (`E / W / I`) and what they mean, both dim
      out := out.push (.text (r.x + 12) ty keys 13 fg)
      out := out.push (.text (r.x + 200) ty (m.ellipsize 13 400 title (r.w - min r.w 212)) 13 dim)
    else
      let kr := r.x + r.w - 12
      let (kops, kx) := PxPick.keyCapOps s keys kr r.y false
      out := out ++ kops
      out := out.push (.text (r.x + 12) ty (m.ellipsize 13 400 title (kx - min kx (r.x + 24))) 13 fg)
  out := out.push .unclip
  -- a slider while the rows are longer than the view
  let total := G.lines.size * rowH + 8
  if total > v.h && v.h > 0 then
    let sh := max 20 (v.h * v.h / total)
    let sy := v.y + (v.h - min v.h sh) * G.off / max 1 (total - min total v.h)
    out := out.push (.rect (b.x + b.w - min (b.x + b.w) 10) sy 8 sh (bgOf s .scrollbarSliderBg dim) VsM.radiusSmall)
  out := out.push (.stroke b.x b.y b.w b.h border 1 VsM.radius)
  return out

/-- The cell a point stands for while the reference is open: the `[×]` cell on the close action,
a cell inside the cell box elsewhere on the widget (swallowed), outside it a cell outside the box
(a press there closes the reference). `none`: not open. -/
def cellAt? (s : State) (x y : Nat) : Option (Nat × Nat) := do
  let G ← geo? s
  let r := G.cells
  if G.close.contains x y then return ((KeyMap.helpCloseCells r).1, r.y + 1)
  if G.box.contains x y then return (r.x + 1, r.y + 2)
  return (s.cols, s.rows)

def targets (s : State) : Array (String × PxRect) :=
  match geo? s with
  | some G => #[("help", G.box), ("help.close", G.close)]
  | none => #[]

end Ideil.UI.PxHelp
