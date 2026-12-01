/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.View
import Ideil.UI.Codicon
import Ideil.UI.PxPick
import Ideil.UI.HoverFlow

/-!
# The popups of the editor in pixels

The editor widgets of VS Code 1.145.2, drawn over the editor (`docs/design/chrome.md`). The reducer
keeps its cell boxes (`hoverRect`, `completionRect`) for the keys, the wheel, the presses and the
hand pointer. A point in a pixel box stands for a cell of the box of the reducer (`cellAt?`).

**Hover** (`.monaco-editor .monaco-hover`):

* The box has `editorHoverWidget.background`, a 1 point `editorHoverWidget.border`,
  `cornerRadius.large` 8 and `shadow-lg`.
* The contents have a padding of 4 / 8, and are at most 500 wide (`--vscode-hover-maxWidth`).
* The signature is a code block in the editor font, with its line height and the token colors of
  Lean.
* A rule is between the signature and the docstring (`hr`: the border color across the widget,
  margins 4 / −4).
* The Markdown of the docstring is in the UI font at 13, on 19 point lines. Code spans are in the
  editor font on `textCodeBlock.background` r3. There are bold text, links in `textLink.foreground`,
  and bullets 20 in. Blocks are 8 apart.
* The `Go to Definition` link of IDEiL is in the hover status bar of VS Code (22 high, 12 point,
  `editorHoverWidget.statusBarBackground`, a border line above).

The box is at most its room, and at most half the editor (at least 250 points high). Taller contents
scroll (with the wheel, as in the cells), with a slider when the pointer is over the box.

**Suggest widget** (`.monaco-editor .suggest-widget`):

* The widget is 430 wide. The rows have the line height of the editor, in the editor font
  (`suggestFontSize` and `suggestLineHeight` 0 mean the value of the editor).
* The codicon of the kind (16, `symbolIcon.*Foreground` of VS Code) is 4 in, and the label is 24 in.
* The typed characters are in `editorSuggestWidget.focusHighlightForeground` (focused row) or
  `highlightForeground`.
* The focused row is on `editorSuggestWidget.selectedBackground`, with the `focusOutline`.
* The box is aligned so that the labels start under the word.
* The type (`detail`) of the focused item is in the details panel at the right. This is the
  `suggest-details` of VS Code with the docs expanded. The labels of Lean are plain strings, and
  only that panel shows their type. Otherwise, the type is right-aligned and dim in the focused row.
* A list longer than its rows has a slider.

The suggest widget opens below its line when it fits there or has more room there. Otherwise, it
opens above. The hover first tries to open above its line (`editor.hover.above` of VS Code, on by
default). It opens below when it does not fit above and there is more room below (`place`). Both
stay inside the editor card. They move left to stay inside, and are cut to the room.
-/

namespace Ideil.UI.PxHover

open Ideil.Term Ideil.Lang

/-- The height of the status row of the hover (points), 22 as in VS Code. -/
def statusRowH : Nat := 22

/-- `color` made 20 % lighter (`Color.lighten(0.2)` of VS Code on these dark grays: each channel ×
1.2). This is the default of `editorHoverWidget.statusBarBackground`. -/
def lighten20 : Color → Color
  | .rgb r g b =>
    .rgb (min 255 (r.toNat * 6 / 5)).toUInt8 (min 255 (g.toNat * 6 / 5)).toUInt8
      (min 255 (b.toNat * 6 / 5)).toUInt8
  | c => c

/-! ### Placement -/

/-- The grid cell from which the hover hangs (the `hoverRect` anchor of the reducer). -/
def anchorCell? (s : State) (l : Layout) (h : HoverState) : Option (Nat × Nat) :=
  match h.infoAt? with
  | some (_, c) =>
    let rc := hoverRect s l h
    if rc.isEmpty then none else
    -- the box is under or over the anchor's infoview row
    let inf := l.infoview
    some
      (inf.x + 1 + c,
        if rc.y > 0 && rc.y + rc.h ≤ inf.y + inf.h && rc.y ≥ 1 then rc.y - 1 else rc.y)
  | none => cellOf s l h.anchor

/-- A `w × h` box for an anchor line at `(ax, ay)` with height `lh`, inside `a`.

* The box goes below the line when it fits there or has more room there. Otherwise, it goes above.
* The box moves left to stay inside, and its height is cut to the room.
* With `preferAbove` (the hover: `editor.hover.above` of VS Code, on by default), the box first
  tries above. It goes below when it does not fit above and there is more room below. -/
def place (a : PxRect) (ax ay lh w h : Nat) (preferAbove : Bool := false) : PxRect :=
  let w := min w a.w
  let x := max a.x (min ax (a.x + a.w - w))
  let below := a.y + a.h - min (a.y + a.h) (ay + lh)
  let above := ay - min ay a.y
  let goBelow := if preferAbove then !(h ≤ above || above ≥ below) else (h ≤ below || below ≥ above)
  if goBelow then ⟨x, ay + lh, w, min h below⟩
  else ⟨x, ay - min ay (min h above), w, min h above⟩

/-- The geometry of the open hover in points. It has its box, the viewport and scroll of the
contents, the status row and the cell box of the reducer. -/
structure HoverGeo where
  /-- The box of the hover in points. -/
  box : PxRect
  /-- The viewport of the contents (inside the padding). -/
  view : PxRect
  /-- The laid-out contents. -/
  flow : Flow
  /-- The contents scrolled by this many points. -/
  off : Nat
  /-- The `Go to Definition` status row. -/
  status? : Option PxRect
  /-- The box of the reducer (cells). -/
  cells : Rect
deriving Inhabited

/-- The geometry of the open hover. The value is `none` without a hover, when an overlay or a mode
covers the editor, or without pixel geometry. -/
def hoverGeo? (s : State) (l : Layout := layout s) : Option HoverGeo := do
  if s.overlay.isSome || s.mode != .normal then none
  let h ← s.hover?
  let p ← l.px
  let g := p.geom
  let rc := hoverRect s l h
  if rc.isEmpty then none
  let (ac, ar) ← anchorCell? s l h
  let ts := p.tiles
  let (ax, ay) := p.cellPt ts ac ar
  let a := area p
  let inner := innerOf a
  let f := contentsCached s g h inner
  let statusH := if h.hasLink then statusRowH + 1 else 0
  let natH := 2 + 2 * padY + f.y + statusH
  -- VS Code's content hover: at most its room; here also at most half the editor (≥ 250)
  let cap := max 250 (a.h / 2)
  let w := max 80 (f.w + 2 * padX + 2)
  let w := if h.hasLink then
    max w (s.uiMetrics.widthPt 12 400 HoverState.linkText + 2 * padX + 18) else w
  let box := place a (ax - min ax padX) ay (lineH g) w (min natH cap) (preferAbove := true)
  let viewH := box.h - min box.h (2 + 2 * padY + statusH)
  let view : PxRect := ⟨box.x + 1 + padX, box.y + 1 + padY, box.w - min box.w (2 + 2 * padX), viewH⟩
  let maxOff := f.y - min f.y viewH
  -- the wheel's points (`HoverState.scrollPt`); a row scroll as its share of the contents
  let off := if h.scrollPt > 0 then min maxOff h.scrollPt
    else if h.maxScroll == 0 then 0 else min maxOff (h.scroll * maxOff / h.maxScroll)
  let status? := if h.hasLink then
    some
      ⟨box.x + 1, box.y + box.h - min (box.y + box.h) (statusRowH + 1), box.w - min box.w 2,
        statusRowH⟩ else none
  return { box, view, flow := f, off, status?, cells := rc }

/-- The formulas of the hover on the screen. For each formula, these are its ops at its place in the
view of the contents, in the ink `fg`. A formula out of view has no ops. They are cut to the view,
with the masks that they draw (`TexMath.fitShown`: a large mask is cut to what is shown). -/
def formulasShown (s : State) (hg : HoverGeo) (fg : Color) : Array ChromeOp × Array MaskSpec :=
  Id.run do
  let v := hg.view
  let mut ops : Array ChromeOp := #[]
  let mut masks : Array MaskSpec := #[]
  for it in hg.flow.items do
    if let .formula x y z center := it then
      -- the baseline origin on a whole device pixel; out of view: nothing
      let top : Int := (v.y : Int) * 100 + y - z.ascent - (hg.off : Int) * 100
      let vy : Int := (v.y : Int) * 100
      if top + z.ascent + z.descent < vy || top > vy + (v.h : Int) * 100 then
        continue
      let cx := if center then (v.w * 100 - min (v.w * 100) z.width) / 2 else 0
      let ox := TexMath.snapPt s.mathDpi ((v.x : Int) * 100 + x + cx)
      let oy := TexMath.snapPt s.mathDpi (top + z.ascent)
      ops := ops ++ z.ops.filterMap fun op => (TexMath.inked fg op).translateSub ox oy
      masks := masks ++ z.masks
  let dpi := s.mathDpi
  let dev (n : Nat) : Int := (n * dpi / 100 : Nat)
  return TexMath.fitShown ops masks dpi (dev v.x, dev v.y, dev (v.x + v.w), dev (v.y + v.h))

/-- The slider of the hover, when its contents are taller than its view. It has the band and the
thumb (at least 20 high). The band is the height of the view at the right edge of the box, 8 points
wide. The thumb is at the share of the position of the contents (`HoverGeo.off`). The value is
`none` when the contents fit. -/
def hoverSlider? (hg : HoverGeo) : Option (PxRect × PxRect) := do
  let v := hg.view
  let b := hg.box
  let total := hg.flow.y
  if total ≤ v.h || v.h == 0 then none
  let sh := min v.h (max 20 (v.h * v.h / total))
  let x := b.x + b.w - min (b.x + b.w) 10
  return (⟨x, v.y, 8, v.h⟩, ⟨x, v.y + (v.h - min v.h sh) * hg.off / (total - v.h), 8, sh⟩)

/-- The painter of the hover, in points: shadow, box, border, the scrolled contents, the slider and
the status row. Empty without a hover. -/
def hoverOps (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let some hg := hoverGeo? s l | return #[]
  let th := s.theme
  let b := hg.box
  let bg := s.theme.bgOr .hover th.popup.bg
  let border := s.theme.fgOr .hoverBorder th.borderLine
  let fg := s.theme.fgOr .hover th.popup.fg
  let mut out : Array ChromeOp := #[.shadow b.x b.y b.w b.h (.rgb 0 0 0) VsM.radius 12 36,
    .rect b.x b.y b.w b.h bg VsM.radius]
  let v := hg.view
  out := out.push (.clip b.x v.y b.w v.h)
  for it in hg.flow.items do
    match it with
    | .text x y t z c wt =>
      if y + 24 < hg.off || y > hg.off + v.h then continue
      out := out.push (.text (v.x + x) (v.y + y - min (v.y + y) hg.off) t z c wt)
    | .rect x y w h c r =>
      if y + h < hg.off || y > hg.off + v.h then continue
      out := out.push (.rect (v.x + x) (v.y + y - min (v.y + y) hg.off) w h c r)
    | .rule y =>
      if y < hg.off || y > hg.off + v.h then continue
      out := out.push (.rect (b.x + 1) (v.y + y - min (v.y + y) hg.off) (b.w - min b.w 2) 1 border)
    | .formula .. => pure ()  -- `formulasShown`, after the text
  out := out ++ (formulasShown s hg fg).1
  out := out.push .unclip
  -- the slider (the pointer over the box, contents taller than the view)
  let hov := s.hoverPt.any fun (x, y) => b.contains x y
  if hov then
    if let some (_, t) := hoverSlider? hg then
      out := out.push (.rect t.x t.y t.w t.h (s.theme.bgOr .scrollbarSliderBg th.dim.fg) 4)
  if let some r := hg.status? then
    -- the status row in the box's bottom corners (rounded with it)
    out := out.push (.rect r.x r.y r.w r.h (lighten20 bg) (VsM.radius - 1))
    out := out.push (.rect r.x r.y r.w (r.h / 2) (lighten20 bg))
    out := out.push (.rect r.x (r.y - min r.y 1) r.w 1 border)
    let link := s.theme.fgOr .abbrevFg th.accent.fg
    let ty := r.y + (r.h - min r.h (s.uiMetrics.lineBox 12)) / 2
    let lhov := s.hoverPt.any fun (x, y) => r.contains x y
    let lc := if lhov then s.theme.fgOr .linkActive link else link
    out := out.push (.text (r.x + padX) ty HoverState.linkText 12 lc)
  out := out.push (.stroke b.x b.y b.w b.h border 1 VsM.radius)
  return out

/-- The masks that the formulas of the hover draw (`ChromeOp.bitmap`), and the characters that still
must have their advance measured. These are one `FormulaDraw` without ops, for the shell
(`IdeilGui.Render.fillMasks`, `State.texWants`). Nothing without formulas. -/
def formulaMasks (s : State) (l : Layout := layout s) : Array FormulaDraw :=
  match hoverGeo? s l with
  | some hg =>
    let ms := (formulasShown s hg .default).2
    let ws := hg.flow.items.foldl (init := #[]) fun w it => match it with
      | .formula _ _ z _ => w ++ z.missing
      | _ => w
    if ms.isEmpty && ws.isEmpty then #[]
    else #[{ x := 0, y := 0, w := 0, h := 0, masks := ms, wants := ws }]
  | none => #[]

/-! ### The suggest widget -/

/-- The codicon and color of VS Code for a completion kind (`CompletionItemKinds.toIcon`,
`symbolIcon.*Foreground`). -/
def kindIcon (s : State) (k : String) : Nat × Color :=
  let fg := s.theme.fgOr .suggest s.theme.popup.fg
  let purple : Color := .rgb 0xB1 0x80 0xD7
  let blue : Color := .rgb 0x75 0xBE 0xFF
  let orange : Color := .rgb 0xEE 0x9D 0x28
  match k with
  | "function" => (Codicon.cp "symbol-method", purple)
  | "variable" => (Codicon.cp "symbol-variable", blue)
  | "field" => (Codicon.cp "symbol-field", blue)
  | "type" => (Codicon.cp "symbol-class", orange)
  | "namespace" => (Codicon.cp "symbol-namespace", fg)
  | "keyword" | "tactic" => (Codicon.cp "symbol-keyword", fg)
  | "theorem" => (Codicon.cp "symbol-event", orange)  -- Lean's `event` items
  | "constant" => (Codicon.cp "symbol-constant", fg)
  | _ => (Codicon.cp "symbol-text", fg)

/-- The width of the suggest widget (points), 430 as in VS Code. -/
def suggestW : Nat := 430
/-- The width of the details panel of the suggest widget (points). -/
def detailsW : Nat := 330

/-- The geometry of the open suggest widget in points: its box, row height and count, the details
panel and the cell box of the reducer. -/
structure SuggestGeo where
  /-- The box of the list in points. -/
  box : PxRect
  /-- The height of a row in points. Row `i` starts `1 + i * itemH` below the top of the box. -/
  itemH : Nat
  /-- The number of visible rows. -/
  rows : Nat
  /-- The box of the details panel at the right of the list, or `none` when there is no room or no
  detail. -/
  details? : Option PxRect
  /-- The cell box of the widget in the reducer. -/
  cells : Rect
deriving Inhabited

/-- The geometry of the open suggest widget. The value is `none` without a completion, when an
overlay or a mode covers the editor, or without pixel geometry. -/
def suggestGeo? (s : State) (l : Layout := layout s) : Option SuggestGeo := do
  if s.overlay.isSome || s.mode != .normal then none
  let c ← s.completion?
  let p ← l.px
  let g := p.geom
  let rc := completionRect s l c
  if rc.isEmpty then none
  let (ac, ar) ← cellOf s l c.prefixStart
  let (ax, ay) := p.cellPt p.tiles ac ar
  let ih := lineH g
  let rows := max c.rows 1
  let a := area p
  -- the label (24 in, past the border) under the word
  let box := place a (ax - min ax 25) ay ih suggestW (rows * ih + 2)
  let rows := min rows ((box.h - min box.h 2) / ih)
  let box := { box with h := rows * ih + 2 }
  -- the details panel at the right when there is room, its top at the list's
  let det := c.selected?.bind (·.detail?) |>.filter (!·.trimAscii.isEmpty)
  let details? := det.bind fun _ =>
    if box.x + box.w + detailsW ≤ a.x + a.w then some ⟨box.x + box.w, box.y, detailsW, 0⟩ else none
  return { box, itemH := ih, rows, details?, cells := rc }

/-- The slider of the suggest list, when the list is longer than its rows. It has these values:

* the band (inside the border of the box at its right edge, 6 points wide);
* the thumb (at least 16 high), at the share of the position of the list in points;
* that position, from its first row and the part of that row scrolled out
  (`CompletionState.scrollSub`);
* the deepest position (the first row of the last page), in points.

The value is `none` when all rows fit. -/
def suggestSlider? (sg : SuggestGeo) (c : CompletionState) : Option (PxRect × PxRect × Nat × Nat) :=
  do
  let n := c.filtered.size
  if n ≤ sg.rows || sg.rows == 0 then none
  let b := sg.box
  let ih := b.h - min b.h 2
  let sh := min ih (max 16 (ih * sg.rows / n))
  let mx := (n - sg.rows) * sg.itemH
  let pos := min mx (c.scroll * sg.itemH + c.scrollSub)
  let x := b.x + b.w - min (b.x + b.w) 9
  return (⟨x, b.y + 1, 6, ih⟩, ⟨x, b.y + 1 + (ih - min ih sh) * pos / max 1 mx, 6, sh⟩, pos, mx)

/-- The positions of the characters of `pre` in `label`. This is a prefix match (case is ignored).
Otherwise, it is the fuzzy match (`PxPick.matchIdx`, contiguous first). -/
def matchPositions (label pre : String) : Array Nat :=
  if pre.isEmpty then #[] else
  if label.toLower.startsWith pre.toLower then Array.range pre.length else PxPick.matchIdx pre label

/-- The box in points of row `i` of the suggest list `sg`. The rows are moved up by `sub` points,
the part of a row that the wheel scrolled out (`CompletionState.scrollSub`). -/
def rowRect (sg : SuggestGeo) (i : Nat) (sub : Nat := 0) : PxRect :=
  ⟨sg.box.x + 1, RowScroll.rowY (sg.box.y + 1) sg.itemH sub i, sg.box.w - min sg.box.w 2, sg.itemH⟩

/-- The contents of the details panel. This is the type in the editor font, wrapped
(`suggest-details`: padding 4 / 8 inside a 1 point border). -/
def detailsFlow (s : State) (g : PxGeom) (d : String) : Flow :=
  let (its, hh, ww) := codeItems s g (d.trimAscii.toString.splitOn "\n").toArray true
    (detailsW - 2 * padX - 2) 0 (s.theme.fgOr .suggest s.theme.popup.fg)
  Flow.add {} its hh ww

/-- The painter of the suggest widget, in points. It draws the shadow, the box, the rows, the
focused row, the slider and the details panel. Each row has a kind icon, a label, highlighted
characters and a detail. -/
def suggestOps (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let some sg := suggestGeo? s l | return #[]
  let some c := s.completion? | return #[]
  let some p := l.px | return #[]
  let g := p.geom
  let th := s.theme
  let m := s.uiMetrics
  let b := sg.box
  let bg := s.theme.bgOr .suggest th.popup.bg
  let fg := s.theme.fgOr .suggest th.popup.fg
  let border := s.theme.fgOr .suggestBorder th.borderLine
  let selBg := s.theme.bgOr .suggestSelBg th.popupSel.bg
  let outline := s.theme.fgOr .listFocusOutline th.accent.fg
  let hl := s.theme.fgOr .suggestHighlight fg
  let focusHl := s.theme.fgOr .listHighlight th.accent.fg
  -- `box-shadow: 0 2px 8px widget.shadow`
  let mut out : Array ChromeOp := #[.shadow b.x (b.y + 2) b.w b.h (.rgb 0 0 0) VsM.radius 8 92,
    .rect b.x b.y b.w b.h bg VsM.radius]
  let pre := ((Completion.prefixOf s.buf c.prefixStart).getD "")
  let ep := ePt g
  let adv := monoAdv g ep
  out := out.push (.clip (b.x + 1) (b.y + 1) (b.w - min b.w 2) (b.h - min b.h 2))
  -- scrolled by part of a row: the rows moved up by it, the row after them shown in part
  let sub := c.scrollSub
  for i in [0:sg.rows + (if sub > 0 then 1 else 0)] do
    let k := c.scroll + i
    let some it := c.filtered[k]? >>= (c.items[·]?) | continue
    let r := rowRect sg i sub
    let focused := k == c.sel
    let hov := s.hoverPt.any fun (x, y) => r.contains x y
    if focused then
      let rad := if i == 0 || i + 1 == sg.rows then VsM.radius - 1 else 0
      out := out.push (.rect r.x r.y r.w r.h selBg rad)
      out := out.push (.stroke r.x r.y r.w r.h outline 1 rad)
    else if hov then
      out := out.push
        (.rect r.x r.y r.w r.h (s.theme.bgOr .listHover selBg)
          (if i == 0 || i + 1 == sg.rows then VsM.radius - 1 else 0))
    let (cp, ic) := kindIcon s it.kind
    if m.icons then
      out :=
        out.push (.icon cp (r.x + 4) (r.y + (r.h - min r.h 16) / 2) 16 (if focused then fg else ic))
    -- the label, the typed characters highlighted (bold, VS Code's `.highlight`)
    let lx := r.x + 24
    let detail := ((it.detail?.getD "").splitOn "\n").headD ""
    let inline := focused && sg.details?.isNone && !detail.isEmpty
    let room := r.w - min r.w (24 + 10)
    let pos := matchPositions it.label pre
    let cs := it.label.toList.toArray
    let maxCells := room * 100 / max adv 1
    let mut col := 0
    for j in [0:cs.size] do
      let ch := cs[j]!
      if col + charWidth ch > maxCells then break
      let on := pos.contains j
      let cc := if on then (if focused then focusHl else hl) else fg
      out := out.push
        (.text (lx + col * adv / 100) r.y (String.singleton ch) ep cc
          (mono + (if on then 700 else 400)))
      col := col + charWidth ch
    if inline then
      let lw := (listWidth it.label.toList * adv + 99) / 100
      let dsz := ep * 85 / 100  -- `font-size: 85%`
      let dw := monoW g dsz detail
      let avail := room - min room (lw + 12)
      if avail > 24 then
        let d := if dw ≤ avail then
          detail else
            String.ofList (detail.toList.take (avail * 100 / max 1 (monoAdv g dsz) - 1)) ++ "…"
        let dw := monoW g dsz d
        out := out.push
          (.text (r.x + r.w - min (r.x + r.w) (10 + dw)) (r.y + (r.h - min r.h (dsz * 3 / 2)) / 2) d
            dsz fg (mono + 400))
  out := out.push .unclip
  -- a slider when the list is longer than its rows
  if let some (_, t, _, _) := suggestSlider? sg c then
    out := out.push (.rect t.x t.y t.w t.h (s.theme.bgOr .scrollbarSliderBg th.dim.fg) 3)
  out := out.push (.stroke b.x b.y b.w b.h border 1 VsM.radius)
  -- the details panel
  if let some d0 := sg.details? then
    if let some det := c.selected?.bind (·.detail?) then
      let f := detailsFlow s g det
      let h := min (f.y + 2 * padY + 2) (max b.h (lineH g * 4))
      let d : PxRect := { d0 with h := max h (lineH g + 2 * padY + 2) }
      out := out ++
        #[.shadow d.x (d.y + 2) d.w d.h (.rgb 0 0 0) VsM.radius 8 92,
          .rect d.x d.y d.w d.h bg VsM.radius]
      out := out.push (.clip d.x (d.y + 1) d.w (d.h - min d.h 2))
      for it in f.items do
        if let .text x y t z cc wt := it then
          out := out.push (.text (d.x + 1 + padX + x) (d.y + 1 + padY + y) t z cc wt)
      out := out.push .unclip
      out := out.push (.stroke d.x d.y d.w d.h border 1 VsM.radius)
  return out

/-! ### Hooks -/

/-- The painters of the popups: first the painter of the hover, then the painter of the suggest
widget. -/
def ops (s : State) (l : Layout := layout s) : Array ChromeOp := hoverOps s l ++ suggestOps s l

/-- The boxes (web views get holes there). -/
def boxes (s : State) (l : Layout := layout s) : Array PxRect :=
  (hoverGeo? s l).toArray.map (·.box) ++ (suggestGeo? s l).toArray.flatMap fun sg =>
    #[sg.box] ++ (sg.details?.map fun d => { d with h := max d.h sg.box.h }).toArray

/-- The drawn row of the suggest list under point `y`. Rows count from 0, the first shown row. The
rows are moved up by the part of a row that the wheel scrolled out. The value `sg.rows` stands for
the row shown in part under them. -/
def suggestRowAt (s : State) (sg : SuggestGeo) (y : Nat) : Nat :=
  let sub := (s.completion?.map (·.scrollSub)).getD 0
  RowScroll.rowAt (sg.box.y + 1) sg.itemH sub y

/-- 1 if a point is on the row of the suggest list that is shown in part under its whole rows, else
0. Such a row is there when the list is scrolled by part of a row. With 1, the event stands for the
row after the cell that `cellAt?` gives. -/
def suggestNextRow (s : State) (x y : Nat) (l : Layout := layout s) : Nat :=
  match suggestGeo? s l with
  | some sg => if sg.box.contains x y && suggestRowAt s sg y ≥ sg.rows then 1 else 0
  | none => 0

/-- The cell that a point stands for when a popup is shown:

* In the suggest widget, the cell of its row in the box of the reducer.
* In the hover, the box of the reducer (its last row on the status row).
* Outside the boxes, a point whose cell is under the box of the reducer stands for no cell. -/
def cellAt? (s : State) (x y : Nat) (other : Option (Nat × Nat)) (l : Layout := layout s)
    (sg? : Option SuggestGeo := suggestGeo? s l) (hg? : Option HoverGeo := hoverGeo? s l) : Option
      (Nat × Nat) := do
  if sg?.isNone && hg?.isNone then none
  if let some sg := sg? then
    if sg.box.contains x y then
      let i := min (suggestRowAt s sg y) (sg.rows - min sg.rows 1)
      return (sg.cells.x + 1, sg.cells.y + min i (sg.cells.h - min sg.cells.h 1))
    if (sg.details?.map fun d => { d with h := max d.h sg.box.h }).any (·.contains x y) then
      return (sg.cells.x + 1, sg.cells.y)
  if let some hg := hg? then
    if hg.box.contains x y then
      let onStatus := hg.status?.any fun r => r.y ≤ y
      return (hg.cells.x,
        if onStatus then hg.cells.y + hg.cells.h - min hg.cells.h 1 else hg.cells.y)
  let under (c : Nat × Nat) :=
    (sg?.any fun sg => sg.cells.contains c.1 c.2) || (hg?.any fun hg => hg.cells.contains c.1 c.2)
  match other with
  | some c => if under c then return (s.cols, s.rows) else none
  | none => none

/-- The wheel over the box of the pixel hover. The largest scroll of the hover in points is set
before the reducer scrolls it. This is `HoverState.maxPt`, the height of the contents less the
height of the view. The GUI shell takes the events (`IdeilGui.Loop.pxEvents`), and keeps them. -/
def wheelEvents (s : State) (ms : Array Ideil.Term.Mouse) : State × Array Ideil.Term.Mouse :=
  let s := ms.foldl (init := s) fun s m =>
    if m.kind != .wheelUp && m.kind != .wheelDown then s else
    match m.pt, s.hover?, hoverGeo? s with
    | some (x, y), some h, some hg =>
      if !hg.box.contains x y then s else
      { s with hover? := some { h with maxPt := hg.flow.y - min hg.flow.y hg.view.h } }
    | _, _, _ => s
  (s, ms)

/-- The named targets in points: `hover`, `hover.link`, `suggest`, `suggest.details`, and
`suggest.row:<i>` and `suggest.item:<label>` for each visible row. -/
def targets (s : State) (l : Layout := layout s) : Array (String × PxRect) := Id.run do
  let mut out : Array (String × PxRect) := #[]
  if let some hg := hoverGeo? s l then
    out := out.push ("hover", hg.box)
    if let some r := hg.status? then out := out.push ("hover.link", r)
  if let some sg := suggestGeo? s l then
    out := out.push ("suggest", sg.box)
    if let some d := sg.details? then
      out := out.push ("suggest.details", { d with h := max d.h sg.box.h })
    if let some c := s.completion? then
      for i in [0:sg.rows] do
        out := out.push (s!"suggest.row:{i}", rowRect sg i)
        if let some it := c.filtered[c.scroll + i]? >>= (c.items[·]?) then
          out := out.push
            (s!"suggest.item:{it.label.map fun ch => if ch == ' ' then '_' else ch}", rowRect sg i)
  return out

end Ideil.UI.PxHover
