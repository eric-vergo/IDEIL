/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.PxThemeEd

/-!
# The color picker of the theme editor in pixels

`docs/design/theme-designer.md`. The picker (`ColorPicker.draw`, a `boxW × boxH` cell box over the
slot list) is drawn as a VS Code widget over its cells:

* the widget background with its border, r6 and `shadow-lg`;
* the title in the UI font (13 semibold), with OK and Cancel as `check` and `close` icon actions;
* the hue strip as one continuous band, with a ring that marks the hue;
* the new and old swatches as rounded chips;
* the saturation and lightness grid as square swatches, with a ring on the selection;
* the R, G and B fields and the hex as VS Code inputs (`input.background`, `input.border`, the
  focused field `focusBorder`), with `chevron-left / right` nudges;
* the flags as toggle buttons;
* OK as a primary button, and Cancel and Default as secondary buttons.

Each part is drawn over the cells that it stands for. Thus the cell rules of the picker
(`Picker.press`, the wheel, the drag on the grid) take the points without change.
-/

namespace Ideil.UI.PxPicker

open Ideil.Term ColorPicker

/-- The geometry of the open color picker: its box in points, the size of a cell, the picker and its
cell box. -/
structure Geo where
  /-- The box in points. -/
  box : PxRect
  /-- The width of a cell in points. -/
  cw : Nat
  /-- The height of a cell in points. -/
  ch : Nat
  /-- The picker state. -/
  p : Picker
  /-- The cell box of the picker. -/
  cells : Rect
deriving Inhabited

/-- The geometry of the open picker. The value is `none` outside a theme editor tab with a picker,
or without pixel geometry. -/
def geo? (s : State) (l : Layout := layout s) : Option Geo := do
  if s.cur.kind != .themeEditor then none
  let p ← s.cur.themeEd.picker
  let px ← l.px
  let r ← ThemeEditor.pickerRect s l
  if r.isEmpty then none
  let (x, y) := px.cellPt px.tiles r.x r.y
  let cw := px.geom.cellW / 100
  let ch := px.geom.cellH / 100
  return { box := ⟨x, y, r.w * px.geom.cellW / 100, r.h * px.geom.cellH / 100⟩, cw, ch, p,
           cells := r }

/-- Cells `[c, c + n)` of row `r` of the box, in points. -/
def cellsAt (G : Geo) (c r n : Nat) : PxRect :=
  ⟨G.box.x + c * G.box.w / boxW, G.box.y + r * G.ch, (c + n) * G.box.w / boxW - c * G.box.w / boxW,
    G.ch⟩

/-- The color picker, in points. It has the shadow, box, title with the OK and Cancel actions, the
hue strip, the swatches, the grid, the fields and the flags. Empty without a picker. -/
def pickerOps (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let some G := geo? s l | return #[]
  let th := s.theme
  let m := s.uiMetrics
  let b := G.box
  let p := G.p
  let wbg := s.theme.bgOr .widget th.tabActiveBg
  let line := s.theme.fgOr .widgetBorder th.borderLine
  let fg := th.editor.fg
  let rows := G.cells.h
  let mut out : Array
    ChromeOp :=
    #[.shadow b.x b.y b.w b.h (.rgb 0 0 0) 6 12 36, .rect b.x b.y b.w b.h wbg 6,
      .stroke b.x b.y b.w b.h line 1 6]
  let mid (r : PxRect) (sz : Nat) (wt : Nat := 400) : Nat :=
    r.y + (r.h - min r.h (m.lineBox sz wt)) / 2
  -- the title and its OK / Cancel actions
  let t0 := cellsAt G 1 0 titleW
  let fieldName := match p.field with | .fg => "foreground" | .bg => "background"
  out := out.push
    (.text t0.x (mid t0 13 600) (m.ellipsize 13 600 s!"{p.slot.key} · {fieldName}" t0.w) 13 fg 600)
  if m.icons then
    for (bt, bx, bw, _) in titleCells do
      let r := cellsAt G bx 0 bw
      if s.hoverPt.any (fun (x, y) => r.contains x y) then
        out := out.push
          (.rect r.x r.y r.w r.h (s.theme.bgOr .toolbarHoverBg th.tabActiveBg) VsM.radiusSmall)
      out := out.push
        (.icon
          (Codicon.cp
            (if bt ==
              .ok then
              "check" else
                "close")) (r.x + (r.w - min r.w 16) / 2) (r.y + (r.h - min r.h 16) / 2) 16
                  (s.theme.fgOr .iconFg fg))
  -- the hue strip (row 1) and its marker (row 2)
  let strip := cellsAt G 1 hueRow hueCells
  out := out.push (.rect strip.x strip.y strip.w (2 * G.ch) wbg)
  for i in [0:hueCells] do
    let r := cellsAt G (1 + i) hueRow 1
    out :=
      out.push (.rect r.x (r.y + 3) r.w (r.h - min r.h 6) (colorOf (hslToRgb (hueOf i, 100, 50))))
  let hc := cellsAt G (1 + p.hueCell) hueRow 1
  out := out.push
    (.stroke (hc.x - min hc.x 1) (hc.y + 1) (hc.w + 2) (hc.h - min hc.h 2)
      (if p.focus ==
        .hueStrip then s.theme.fgOr .focusBorder th.accent.fg else .rgb 255 255 255) 2 2)
  -- new / old swatches
  let old := match p.field with | .fg => p.orig.fg | .bg => p.orig.bg
  for (x, c, lab) in #[(27, p.color, "new"), (33, old, "old")] do
    let r := cellsAt G x hueRow 5
    if c == .default then
      out := out ++
        #[.stroke r.x (r.y + 2) r.w (r.h - min r.h 4) th.dim.fg 1 3,
          .line (r.x + 2) (r.y + r.h - 3) (r.x + r.w - 2) (r.y + 3) th.dim.fg]
    else
      out := out ++
        #[.rect r.x (r.y + 2) r.w (r.h - min r.h 4) c 3,
          .stroke r.x (r.y + 2) r.w (r.h - min r.h 4) line 1 3]
    let lr := cellsAt G x (hueRow + 1) 5
    out := out ++
      #[.rect lr.x lr.y lr.w lr.h wbg,
        .text (lr.x + (lr.w - min lr.w (m.widthPt 11 400 lab)) / 2) (mid lr 11) lab 11 th.dim.fg]
  -- the grid (rows 3-10)
  let (h, _, _) := p.hsl
  let (gi, gj) := p.gridCell
  for j in [0:gridRows] do
    if gridRow + j ≥ rows then break
    for i in [0:gridCols] do
      let r := cellsAt G (1 + 2 * i) (gridRow + j) 2
      out := out.push (.rect r.x r.y r.w r.h (colorOf (hslToRgb (h, gridS i, gridL j))))
  if gridRow + gj < rows then
    let r := cellsAt G (1 + 2 * gi) (gridRow + gj) 2
    out := out ++
      #[.stroke (r.x + 1) (r.y + 1) (r.w - min r.w 2) (r.h - min r.h 2) (.rgb 255 255 255) 2 3,
      .stroke r.x r.y r.w r.h (.rgb 0 0 0) 1 3]
  -- the fields (row 11)
  if fieldRow < rows then
    let fr := cellsAt G 0 fieldRow boxW
    out := out.push (.rect (fr.x + 1) fr.y (fr.w - min fr.w 2) fr.h wbg)
    let (cr, cg, cb) := p.rgb
    let ibg := s.theme.bgOr .input th.editor.bg
    for (f, fx, fw) in fieldCells do
      let isHex := f == .hex
      let r := if isHex then cellsAt G fx fieldRow fw else cellsAt G (fx + 1) fieldRow (fw - 2)
      let err := isHex && !p.hexErr.isEmpty
      let bd := if err then
        (th.diag .error).fg else if p.focus == f then
          s.theme.fgOr .focusBorder th.accent.fg else s.theme.fgOr .inputBorder th.borderLine
      out := out ++ #[.rect r.x r.y r.w r.h ibg 2, .stroke r.x r.y r.w r.h bd 1 2]
      let t := match f with
        | .r => s!"R {cr}" | .g => s!"G {cg}" | .b => s!"B {cb}"
        | _ => if p.hexInput.isEmpty then hexOf (cr, cg, cb) else "#" ++ p.hexInput
      out := out.push (.text (r.x + 4) (mid r 12) t 12 fg)
      if !isHex && m.icons then
        for (dx, nm) in #[(fx, "chevron-left"), (fx + fw - 1, "chevron-right")] do
          let nr := cellsAt G dx fieldRow 1
          out := out.push
            (.icon (Codicon.cp nm) (nr.x + (nr.w - min nr.w 12) / 2)
              (nr.y + (nr.h - min nr.h 12) / 2) 12 th.dim.fg)
    if !p.hexErr.isEmpty then
      let er := cellsAt G invalidCol fieldRow (boxW - invalidCol)
      out := out.push (.text (er.x + 2) (mid er 12) "invalid" 12 (th.diag .error).fg)
  -- the flags (row 12)
  if flagRow < rows then
    let fr := cellsAt G 0 flagRow boxW
    out := out.push (.rect (fr.x + 1) fr.y (fr.w - min fr.w 2) fr.h wbg)
    for (i, fx, fw, _) in flagCells do
      let r := cellsAt G fx flagRow fw
      let on := flagOf p.style i
      let lab := match i with | 0 => "Bold" | 1 => "Italic" | 2 => "Underline" | _ => "Reverse"
      out := out ++
        PxThemeEd.button s ⟨r.x, r.y + 1, r.w, r.h - min r.h 2⟩ lab false 12 false
        (on || (p.focus == .flags && s.cur.themeEd.flagsCol == i))
  -- the buttons (row 13)
  if buttonRow < rows then
    let br := cellsAt G 0 buttonRow boxW
    out := out.push (.rect (br.x + 1) br.y (br.w - min br.w 2) (br.h - min br.h 1) wbg)
    for (bt, bx, bw, _) in buttonCells do
      let r := cellsAt G bx buttonRow bw
      let lab := match bt with | .ok => "OK" | .cancel => "Cancel" | .dflt => "Default"
      let w := max r.w (m.widthPt 12 400 lab + 16)
      out := out ++ PxThemeEd.button s ⟨r.x, r.y + 1, w, r.h - min r.h 2⟩ lab (bt == .ok) 12
    if p.hexErr.isEmpty then
      let hr := cellsAt G 29 buttonRow (boxW - 30)
      out := out.push (.text hr.x (mid hr 11) "Tab: next field" 11 th.dim.fg)
  return out

/-- The number of color segments in which a strip of the card is drawn. -/
def stripSegs : Nat := 16

/-- The color of segment `i` of `stripSegs` of a strip. This is component `k` of `o` at the center
of the segment, brought into sRGB (`Color.gamutMap`). -/
def segColor (k : ThemeEditor.Comp) (o : Ideil.Core.Color.OkLch) (i : Nat) : Color :=
  let v := k.top * (i.toFloat + 0.5) / stripSegs.toFloat
  ThemeRules.ofRgb (Ideil.Core.Color.Rgb.ofOkLch (k.set o v))

/-- The OKLCH strips of the card (GUI), drawn over the rows `Comp.row` of the card. For each
component, a strip has these items:

* its name;
* a band of the colors that the component reaches when the other components stay the same;
* a ring at the value, the value, and the `◂` `▸` nudges.

For a default or palette color, one line tells that there is no OKLCH value. -/
def stripOps (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  if s.frontEnd != .gui || s.cur.kind != .themeEditor then return #[]
  let some G := PxThemeEd.geo? s l | return #[]
  let some cr := ThemeEditor.cardRect? s G.rg | return #[]
  let th := s.theme
  let m := s.uiMetrics
  let wfg := s.theme.fgOr .widget th.editor.fg
  let line := s.theme.fgOr .widgetBorder th.borderLine
  let mut out : Array ChromeOp := #[]
  match ThemeEditor.selRgb? s with
  | none =>
    if cr.h > 3 then
      let r := G.ptL ⟨cr.x + 1, cr.y + 2, cr.w - min cr.w 2, 1⟩
      out := out.push (.text r.x (PxThemeEd.mid s r 11) "not an explicit colour: no OKLCH value" 11
        th.dim.fg)
  | some c =>
    let o := c.toOkLch
    let (x0, n, minus, plus) := ThemeEditor.stripCols cr.w
    for k in ThemeEditor.Comp.all do
      if k.row + (ThemeEditor.cardRows s.cur.themeEd.sel).size ≥ cr.h then continue
      let y := cr.y + k.row
      let lr := G.ptL ⟨cr.x + 1, y, 2, 1⟩
      out := out.push (.text lr.x (PxThemeEd.mid s lr 11 600) k.label 11 th.dim.fg 600)
      let band := PxThemeEd.inset (G.ptL ⟨cr.x + x0, y, n, 1⟩) 0 4
      if band.w ≥ stripSegs then
        for i in [0:stripSegs] do
          let sx := band.x + i * band.w / stripSegs
          let ex := band.x + (i + 1) * band.w / stripSegs
          out := out.push (.rect sx band.y (ex - sx) band.h (segColor k o i))
        out := out.push (.stroke band.x band.y band.w band.h line 1 3)
        let f := k.get o / k.top
        let f := if f < 0 then 0 else if f > 1 then 1 else f
        let mx := band.x + (f * band.w.toFloat).toUInt64.toNat
        out := out ++ #[.stroke (mx - min mx 3) (band.y - min band.y 2) 6 (band.h + 4)
          (.rgb 255 255 255) 2 2, .stroke (mx - min mx 4) (band.y - min band.y 3) 8 (band.h + 6)
          (.rgb 0 0 0) 1 3]
      let v := k.get o
      let vt := ThemeEditor.compText v (k == .h)
      let vr := G.ptL ⟨cr.x + x0 + n + 1, y, minus - min minus (x0 + n + 1), 1⟩
      out := out.push (.text vr.x (PxThemeEd.mid s vr 11) vt 11 wfg)
      if m.icons then
        for (cx, nm) in #[(minus, "chevron-left"), (plus, "chevron-right")] do
          let r := G.ptL ⟨cr.x + cx, y, 1, 1⟩
          if PxThemeEd.hovered s r then
            out := out.push (.rect r.x r.y r.w r.h (s.theme.bgOr .toolbarHoverBg th.tabActiveBg)
              VsM.radiusSmall)
          out := out.push (.icon (Codicon.cp nm) (r.x + (r.w - min r.w 12) / 2)
            (PxThemeEd.mid s r 12) 12 th.dim.fg)
  return out

/-- The painter of the picker, in points: the OKLCH strips of the card, and the color picker over
them. -/
def ops (s : State) (l : Layout := layout s) : Array ChromeOp := stripOps s l ++ pickerOps s l

/-- The named targets in points: `picker`, `picker.button:<OK|Cancel|Default>`, `picker.hue` and
`picker.grid`. -/
def targets (s : State) (l : Layout := layout s) : Array (String × PxRect) := Id.run do
  let some G := geo? s l | return #[]
  let mut out := #[("picker", G.box)]
  for (bt, bx, bw, _) in buttonCells do
    out := out.push
      (s!"picker.button:{match bt with | .ok => "OK" | .cancel => "Cancel" | .dflt => "Default"}",
        cellsAt G bx buttonRow bw)
  out := out.push ("picker.hue", cellsAt G 1 hueRow hueCells)
  out := out.push
    ("picker.grid",
      ⟨G.box.x + G.box.w / boxW, G.box.y + gridRow * G.ch, 2 * gridCols * G.box.w / boxW,
        gridRows * G.ch⟩)
  return out

end Ideil.UI.PxPicker
