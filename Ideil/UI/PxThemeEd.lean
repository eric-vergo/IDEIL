/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.View
import Ideil.UI.Codicon

/-!
# The Color Theme Editor's slot list in pixels

An IDEiL page (no VS Code original), restyled after the chrome's settings-like lists
(`docs/decisions/WP5-V5-pages.md`): over the cell list (`ThemeEditor.draw` stays: the terminal's
page and every cell rule), a 32 point bar with the buttons in VS Code's button styles (Save primary,
Reset / Light+ secondary) and the theme's name; 22 point rows in the UI font: group headers 13
semibold, slot rows with the key, the foreground and background colours as rounded chips (r3, a 1
point border) with their hex, the B I U R flags; the selected slot on
`list.activeSelectionBackground` with the focus outline; the slot action row at the bottom as small
secondary buttons. The live sample on the right stays the editor's own cells, the colour picker its
cell box (the list's ops are clipped around it). Each drawn row or control stands for its cell
(`cellAt?`), so presses, double presses, the wheel and the hand pointer keep the cell rules; the
rows scroll so the selected slot is in view. -/

namespace Ideil.UI.PxThemeEd

open Ideil.Term ThemeEditor

/-- The height of a slot list row (points). -/
def rowH : Nat := 22
/-- The height of the bar with the buttons and the theme's name (points). -/
def barH : Nat := 32
/-- The height of the slot action row at the bottom (points). -/
def actH : Nat := 30
/-- The width of a colour chip with its hex (points). -/
def chipW : Nat := 104
/-- The width of one of the B I U R flags (points). -/
def flagW : Nat := 18

/-- The slot list's geometry in points: its box, the rows drawn and the picker's box. -/
structure Geo where
  /-- The list's rectangle in points. -/
  box : PxRect
  /-- The list's rectangle in cells. -/
  cells : Rect
  /-- The first list row drawn (`ThemeEditor.listRows` index) and how many fit. -/
  first : Nat
  /-- The number of list rows that fit. -/
  shown : Nat
  /-- The cell list's first row (`listTop`). -/
  top : Nat
  /-- The picker's box in points (the list is not drawn there). -/
  picker? : Option PxRect
deriving Inhabited

/-- The slot list's geometry; `none` outside a theme editor tab or without pixel geometry. -/
def geo? (s : State) (l : Layout := layout s) : Option Geo := do
  -- also under an overlay (the quick pick is drawn over it; V5 left the cell page
  -- showing)
  if s.cur.kind != .themeEditor then none
  let p ← l.px
  let a := area l
  if a.w == 0 || a.h == 0 then none
  let la := listRect a
  let (x, y) := p.cellPt p.tiles la.x la.y
  let ed := p.editor
  let bot := ed.y + ed.h - min (ed.y + ed.h) 1
  let w := la.w * p.geom.cellW / 100
  let box : PxRect := ⟨x, y, w, bot - min bot y⟩
  let shown := (box.h - min box.h (barH + actH)) / rowH
  let top := listTop s a
  let sel := rowOfSlot (selected s)
  let n := min shown (listH a)
  let first := if n > 0 && sel ≥ top + n then sel + 1 - n else top
  let picker? := (pickerRect s l).filter (!·.isEmpty) |>.map fun r =>
    let (px, py) := p.cellPt p.tiles r.x r.y
    (⟨px, py, r.w * p.geom.cellW / 100, r.h * p.geom.cellH / 100⟩ : PxRect)
  return { box, cells := la, first, shown := n, top, picker? }

/-- Row `k` of the drawn list. -/
def rowRect (G : Geo) (k : Nat) : PxRect := ⟨G.box.x, G.box.y + barH + k * rowH, G.box.w, rowH⟩

/-- A slot row's zones: the key, the foreground chip, the background chip, the flags. -/
def zones (r : PxRect) : PxRect × PxRect × PxRect × PxRect :=
  let flX := r.x + r.w - min (r.x + r.w) (16 + 4 * flagW)
  let bgX := flX - min flX (chipW + 12)
  let fgX := bgX - min bgX (chipW + 8)
  (⟨r.x, r.y, fgX - min fgX r.x, r.h⟩, ⟨fgX, r.y, chipW, r.h⟩, ⟨bgX, r.y, chipW, r.h⟩,
    ⟨flX, r.y, 4 * flagW, r.h⟩)

/-- The bar's buttons and the action row's controls in points: (rect, cell column offset). -/
def barButtons (s : State) (G : Geo) : Array (PxRect × Nat × String) := Id.run do
  let m := s.uiMetrics
  let mut x := G.box.x + 16
  let mut out := #[]
  for (bx, label, _) in buttons do
    let t := (label.drop 1 |>.dropEnd 1).toString
    let w := m.widthPt 13 400 t + 2 * 10
    out := out.push (⟨x, G.box.y + 4, w, 24⟩, bx, t)
    x := x + w + 8
  return out

/-- The slot action row's controls in points: (rect, cell column offset, action, label). -/
def actionButtons (s : State) (G : Geo) (l : Layout := layout s) :
    Array (PxRect × Nat × SlotAction × String) := Id.run do
  let m := s.uiMetrics
  let mut x := G.box.x + 16
  let y := G.box.y + G.box.h - min (G.box.y + G.box.h) (actH - 3)
  let mut out := #[]
  for (bx, _, act) in actionCellsFit (area l) do
    let t := match act with
      | .pickFg =>
        "Foreground…" | .dfltFg => "Default fg" | .pickBg => "Background…" | .dfltBg => "Default bg"
      | .flag j => String.singleton (flagLetters.getD j 'R')
    let w := m.widthPt 12 400 t + (match act with | .flag _ => 12 | _ => 16)
    out := out.push (⟨x, y, w, 22⟩, bx, act, t)
    x := x + w + 6
  return out

/-- The regions of the list's box outside the picker's box (the ops are drawn in each). -/
def clips (G : Geo) : Array PxRect :=
  match G.picker? with
  | none => #[G.box]
  | some pr =>
    let b := G.box
    let top : PxRect := ⟨b.x, b.y, b.w, pr.y - min pr.y b.y⟩
    let bot : PxRect := ⟨b.x, pr.y + pr.h, b.w, b.y + b.h - min (b.y + b.h) (pr.y + pr.h)⟩
    let left : PxRect := ⟨b.x, pr.y, pr.x - min pr.x b.x, pr.h⟩
    let right : PxRect := ⟨pr.x + pr.w, pr.y, b.x + b.w - min (b.x + b.w) (pr.x + pr.w), pr.h⟩
    #[top, bot, left, right].filter (!·.isEmpty)

/-- The ops of a button in `r` labelled `t` in points: `primary` the primary style, else
secondary; `dim` greys it, `on` marks a set flag, `size` is the text size. -/
def button (s : State) (r : PxRect) (t : String) (primary : Bool) (size : Nat := 13)
    (dim : Bool := false) (on : Bool := false) : Array ChromeOp :=
  let th := s.theme
  let m := s.uiMetrics
  let hov := s.hoverPt.any fun (x, y) => r.contains x y
  let (bg, fg) := if primary then
    (if hov then
      s.theme.bgOr .buttonHoverBg (s.theme.bgOr .button th.accent.fg) else
        s.theme.bgOr .button th.accent.fg, s.theme.fgOr .button (.rgb 255 255 255))
    else
      (if hov then
        s.theme.bgOr .toolbarHoverBg th.editor.bg else
          s.theme.bgOr .buttonSecondary th.editor.bg,
            if dim then th.dim.fg else s.theme.fgOr .buttonSecondary th.editor.fg)
  let border := if primary then
    s.theme.bgOr .button th.accent.fg else if on then
      s.theme.fgOr .focusBorder th.accent.fg else s.theme.fgOr .buttonBorder th.borderLine
  #[.rect r.x r.y r.w r.h bg 4, .stroke r.x r.y r.w r.h border 1 4,
    .text
      (r.x +
        (r.w -
          min r.w
          (m.widthPt size
            (if on then
              700 else
                400) t)) / 2) (r.y + (r.h - min r.h (m.lineBox size)) / 2) t size fg
                  (if on then 700 else 400)]

/-- The ops of the slot list in points: the bar, the group headers, the slot rows with their
chips and flags, and the action row. -/
def listOps (s : State) (G : Geo) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let th := s.theme
  let m := s.uiMetrics
  let b := G.box
  let fg := th.editor.fg
  let dim := th.dim.fg
  let line := th.borderLine
  let mut out : Array ChromeOp := #[.rect b.x b.y b.w b.h th.editor.bg]
  for (r, _, t) in barButtons s G do
    out := out ++ button s r t (t == "Save")
  let lastB := ((barButtons s G).back?.map fun (r, _, _) => r.x + r.w).getD (b.x + 16)
  out := out.push (.text (lastB + 16) (b.y + 4 + (24 - min 24 (m.lineBox 13)) / 2)
    (m.ellipsize 13 400 s!"Theme: {s.themeSpec.name}" (b.x + b.w - min (b.x + b.w) (lastB + 32))) 13
      dim)
  let sel := selected s
  let focused := s.focus == .editor
  for k in [0:G.shown] do
    let r := rowRect G k
    match listRows[G.first + k]? with
    | none => pure ()
    | some (.header g) =>
      out :=
        out.push (.text (r.x + 16) (r.y + (rowH - min rowH (m.lineBox 13 600)) / 2 + 2) g 13 fg 600)
    | some (.slot i) =>
      let sl := ThemeSlot.all[i]!
      let st := s.themeSpec.get sl
      let isSel := i == sel
      let hov := s.hoverPt.any fun (x, y) => r.contains x y
      if isSel then
        out := out.push
          (.rect (r.x + 4) r.y (r.w - min r.w 8) r.h
            (if focused then
              s.theme.bgOr .listActiveSel th.tabActiveBg else
                s.theme.bgOr .listInactiveSel th.tabActiveBg) VsM.radiusSmall)
        if focused then
          out := out.push
            (.stroke (r.x + 4) r.y (r.w - min r.w 8) r.h
              (s.theme.fgOr .listFocusOutline th.accent.fg) 1 VsM.radiusSmall)
      else if hov then
        out := out.push
          (.rect (r.x + 4) r.y (r.w - min r.w 8) r.h (s.theme.bgOr .listHover th.tabActiveBg)
            VsM.radiusSmall)
      let (kz, fz, bz, flz) := zones r
      let ty := r.y + (rowH - min rowH (m.lineBox 13)) / 2
      out := out.push
        (.text (kz.x + 16) ty (m.ellipsize 13 400 sl.key (kz.w - min kz.w 24)) 13
          (if isSel && focused then s.theme.fgOr .listActiveSel fg else fg))
      let chip (z : PxRect) (c : Color) (off : Bool) : Array ChromeOp :=
        let cy := z.y + (z.h - 14) / 2
        let sw := if c == .default then
          #[.stroke z.x cy 14 14 dim 1 3, .line (z.x + 2) (cy + 12) (z.x + 12) (cy + 2) dim]
          else #[.rect z.x cy 14 14 c 3, .stroke z.x cy 14 14 line 1 3]
        sw ++
          #[.text (z.x + 20) (z.y + (z.h - min z.h (m.lineBox 12)) / 2) (colorText c) 12
            (if off then th.dim.fg else dim)]
      out := out ++ chip fz st.fg sl.bgOnly ++ chip bz st.bg false
      for j in [0:4] do
        let on := ColorPicker.flagOf st j
        let t := String.singleton (flagLetters.getD j 'R')
        let fx := flz.x + j * flagW
        out := out.push
          (.text
            (fx +
              (flagW -
                min flagW
                (m.widthPt 12
                  (if on then
                    700 else
                      400) t)) / 2) (r.y + (rowH - min rowH (m.lineBox 12)) / 2) t 12
                        (if on then
                          s.theme.fgOr .listHighlight th.accent.fg else
                            th.dim.fg) (if on then 700 else 400))
  -- the slot action row for the selected slot
  let selSl := ThemeSlot.all[sel]!
  let selSt := s.themeSpec.get selSl
  let ay := b.y + b.h - min (b.y + b.h) actH
  out := out.push (.rect (b.x + 8) ay (b.w - min b.w 16) 1 line)
  for (r, _, act, t) in actionButtons s G l do
    let on := match act with | .flag j => ColorPicker.flagOf selSt j | _ => false
    out := out ++ button s r t false 12 (actionDim selSl act) on
  return out

/-- The painter of the slot list in points, clipped around the picker's box; empty outside a
theme editor tab. -/
def ops (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let some G := geo? s l | return #[]
  let body := listOps s G l
  let mut out := #[]
  for c in clips G do
    out := (out.push (.clip c.x c.y c.w c.h) ++ body).push .unclip
  return out

/-- The cell a point on the list stands for (`none`: not on the list, or on the picker). -/
def cellAt? (s : State) (x y : Nat) (l : Layout := layout s) (G? : Option Geo := geo? s l) :
    Option (Nat × Nat) := do
  let G ← G?
  if !G.box.contains x y then none
  if G.picker?.any (·.contains x y) then none
  let a := G.cells
  if let some (_, bx, _) := (barButtons s G).find? (·.1.contains x y) then
    return (a.x + bx + 1, a.y)
  if let some (_, bx, _, _) := (actionButtons s G l).find? (·.1.contains x y) then
    return (a.x + bx + 1, a.y + a.h - 1)
  let k := (y - min y (G.box.y + barH)) / rowH
  if y < G.box.y + barH || k ≥ G.shown then return (s.cols, s.rows)
  let j := G.first + k
  if j < G.top || j - G.top ≥ listH (area l) then return (s.cols, s.rows)
  let row := a.y + 1 + (j - G.top)
  let (_, fgX, bgX, flX) := slotCols (area l)
  let (_, fz, bz, flz) := zones (rowRect G k)
  if fz.contains x y then return (a.x + fgX, row)
  if bz.contains x y then return (a.x + bgX, row)
  if flz.contains x y then return (a.x + flX + min 3 ((x - flz.x) / flagW), row)
  return (a.x + 2, row)

/-- The named targets in points: `theme.list`, `theme.button:<label>`, `theme.action:<label>` and
`theme.slot:<key>` per drawn slot row. -/
def targets (s : State) (l : Layout := layout s) : Array (String × PxRect) := Id.run do
  let some G := geo? s l | return #[]
  let mut out := #[("theme.list", G.box)]
  for (r, _, t) in barButtons s G do out := out.push (s!"theme.button:{t}", r)
  for (r, _, _, t) in actionButtons s G l do
    out := out.push (s!"theme.action:{t.map fun c => if c == ' ' then '_' else c}", r)
  for k in [0:G.shown] do
    if let some (.slot i) := listRows[G.first + k]? then
      out := out.push (s!"theme.slot:{(ThemeSlot.all[i]!).key}", rowRect G k)
  return out

end Ideil.UI.PxThemeEd
