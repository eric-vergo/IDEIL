/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.View
import Ideil.UI.Codicon
import Ideil.UI.PxPick

/-!
# The editor's popups in pixels

VS Code 1.145.2's editor widgets, drawn over the editor (`docs/decisions/WP5-V5-popups.md`); the
reducer keeps its cell boxes (`hoverRect`, `completionRect`: the keys, the wheel, the presses, the
hand pointer), and a point in a pixel box stands for a cell of the reducer's box (`cellAt?`).

**Hover** (`.monaco-editor .monaco-hover`): `editorHoverWidget.background`, a 1 point
`editorHoverWidget.border`, `cornerRadius.large` 8, `shadow-lg`; contents padded 4 / 8, at most 500
wide (`--vscode-hover-maxWidth`); the signature a code block in the editor font (its line height,
Lean's token colours), a rule between it and the docstring (`hr`: the border colour across the
widget, margins 4 / −4), the docstring's Markdown in the UI font at 13 on 19 point lines (code spans
in the editor font on `textCodeBlock.background` r3, bold, links in `textLink.foreground`, bullets
20 in), blocks 8 apart; IDEiL's `Go to Definition` link in VS Code's hover status bar (22 high, 12
point, `editorHoverWidget.statusBarBackground`, a border line above). Taller than its room: the
contents scroll (the wheel, as in the cells) with a slider while the pointer is over it.

**Suggest widget** (`.monaco-editor .suggest-widget`): 430 wide, rows of the editor's line height
in the editor font (`suggestFontSize` / `suggestLineHeight` 0 = the editor's), the kind's codicon
(16, VS Code's `symbolIcon.*Foreground`) 4 in, the label 24 in, the typed characters in
`editorSuggestWidget.focusHighlightForeground` (focused row) / `highlightForeground`; the focused
row on `editorSuggestWidget.selectedBackground` with the `focusOutline`; the box aligned so the
labels start under the word. The focused item's type (`detail`) in the details panel at the right
(VS Code's `suggest-details` with the docs expanded: Lean's labels are plain strings, whose type is
shown only there), else right-aligned dim in the focused row. A list longer than its rows: a slider.

Both open below the anchor's line when they fit, else above when there is more room (the reducer's
rule, in points), kept inside the editor card.
-/

namespace Ideil.UI.PxHover

open Ideil.Term Ideil.Lang

/-- `ChromeOp.text`'s weight plus this is the editor font on its fixed advance
(`c/ideil_gui_uitext.c`: font 1, the line box centred in a line of `round(1.5 em)`). -/
def mono : Nat := 1000

/-- The editor font's em (points). -/
def ePt (g : PxGeom) : Nat := max 6 g.fontPt
/-- The editor font's advance at `size` (points × 100). -/
def monoAdv (g : PxGeom) (size : Nat) : Nat := g.cellW * size / ePt g
/-- Width of `t` in the editor font at `size`, whole points (wide characters two cells). -/
def monoW (g : PxGeom) (size : Nat) (t : String) : Nat :=
    (listWidth t.toList * monoAdv g size + 99) / 100
/-- The editor's line height (points). -/
def lineH (g : PxGeom) : Nat := max 1 (g.cellH / 100)

/-- VS Code's prose metrics in the hover: 13 on 19 (`line-height: 1.5em`). -/
def proseSize : Nat := 13
/-- The line height of the hover's prose (points). -/
def proseLine : Nat := 19
/-- The widest the hover's contents may be (points), `--vscode-hover-maxWidth` 500. -/
def maxInner : Nat := 500
/-- The hover's horizontal padding (points). -/
def padX : Nat := 8
/-- The hover's vertical padding (points). -/
def padY : Nat := 4
/-- The gap between two blocks of the hover (points). -/
def blockGap : Nat := 8
/-- The height of the hover's status row (points), VS Code's 22. -/
def statusRowH : Nat := 22

/-- `color` lightened by 20 % (VS Code's `Color.lighten(0.2)` on these dark greys: each channel
× 1.2): `editorHoverWidget.statusBarBackground`'s default. -/
def lighten20 : Color → Color
  | .rgb r g b =>
    .rgb (min 255 (r.toNat * 6 / 5)).toUInt8 (min 255 (g.toNat * 6 / 5)).toUInt8
      (min 255 (b.toNat * 6 / 5)).toUInt8
  | c => c

/-! ### Laid-out contents (content coordinates: x from the left padding, y from the top padding) -/

/-- One painted element of the hover's contents, in content coordinates (points). -/
inductive Item where
  /-- Text at its line's top-left; `weight` ≥ `mono`: the editor font. -/
  | text (x y : Nat) (t : String) (size : Nat) (color : Color) (weight : Nat := 400)
  /-- A filled rectangle at (`x`, `y`) of size `w × h` with the corner `radius` (points). -/
  | rect (x y w h : Nat) (color : Color) (radius : Nat := 0)
  /-- A separator across the widget at `y`. -/
  | rule (y : Nat)
deriving Repr, BEq, Inhabited

/-- The contents laid out so far: the items, the next block's top and the widest line. -/
structure Flow where
  /-- The placed items. -/
  items : Array Item := #[]
  /-- Where the next block starts. -/
  y : Nat := 0
  /-- The widest line placed. -/
  w : Nat := 0
  /-- A block has been placed (the next one gets `blockGap` above it). -/
  any : Bool := false
deriving Inhabited

/-- One inline run of a paragraph. -/
structure Run where
  /-- The run's text. -/
  t : String
  /-- Whether the run is a code span (drawn in the editor font on a code background). -/
  code : Bool := false
  /-- Whether the run is bold. -/
  bold : Bool := false
  /-- Whether the run is a link (drawn in the link colour). -/
  link : Bool := false
deriving Inhabited

/-- Markdown inlines as runs (code spans, bold, emphasis as plain, links). -/
partial def runsOf (xs : Array MarkdownLex.Inline) (bold link : Bool := false) : Array Run :=
  xs.foldl (init := #[]) fun out x => out ++ match x with
    | .text s => #[{ t := Markdown.decodeEntities s, bold, link }]
    | .code s => #[{ t := s, code := true, bold, link }]
    | .bold s => runsOf (MarkdownLex.inlines s) true link
    | .em s => runsOf (MarkdownLex.inlines s) bold link
    | .link t u =>
      let r := runsOf (MarkdownLex.inlines t) bold true; if r.isEmpty then
        #[{ t := u, link := true }] else r
    | .image alt _ => #[{ t := s!"[image: {Markdown.decodeEntities alt}]" }]
    | .html h => if h.toLower.startsWith "<br" then #[{ t := " " }] else #[]

/-- The words of the runs (a word keeps its run's style; spaces end words). -/
def words (rs : Array Run) : Array (Run × Bool) := Id.run do
  -- (word, a space follows)
  let mut out : Array (Run × Bool) := #[]
  for r in rs do
    if r.code then out := out.push (r, false); continue
    let parts := (r.t.splitOn " ").toArray
    for i in [0:parts.size] do
      let w := parts[i]!
      let sp := i + 1 < parts.size
      if w.isEmpty then
        if sp && !out.isEmpty then out := out.modify (out.size - 1) fun (a, _) => (a, true)
        continue
      out := out.push ({ r with t := w }, sp)
  return out

/-- A paragraph's runs wrapped at `width` from `x0` (continuation lines from `indent`), from the
flow's `y`: its items and height. -/
def paraItems (s : State) (g : PxGeom) (rs : Array Run) (x0 indent width y : Nat)
    (fg link codeBg : Color) : Array Item × Nat × Nat := Id.run do
  let m := s.uiMetrics
  let lb := m.lineBox proseSize
  let ty (ly : Nat) := ly + (proseLine - min proseLine lb) / 2
  let cpad := (proseSize * 4 + 5) / 10  -- `padding: 0 .4em`
  let space := m.widthPt proseSize 400 " "
  let mut out : Array Item := #[]
  let mut x := x0
  let mut ly := y
  let mut widest := 0
  let mut first := true
  for (r, sp) in words rs do
    let wt := if r.bold then 700 else 400
    let w := if r.code then monoW g proseSize r.t + 2 * cpad else m.widthPt proseSize wt r.t
    if !first && x + w > width && x > indent then
      ly := ly + proseLine
      x := indent
    first := false
    if r.code then
      out := out.push (.rect x (ly + 1) w (proseLine - 2) codeBg 3)
      out := out.push
        (.text (x + cpad) (ly + (proseLine - min proseLine (proseSize * 3 / 2)) / 2) r.t proseSize
          (if r.link then link else fg) (mono + (if r.bold then 700 else 400)))
    else
      out := out.push (.text x (ty ly) r.t proseSize (if r.link then link else fg) wt)
    x := x + w
    widest := max widest x
    if sp then x := x + space
  return (out, ly + proseLine - y, widest)

/-- Code lines in the editor font from `y`, Lean's colours when `lean`, wrapped at `width`. -/
def codeItems (s : State) (g : PxGeom) (ls : Array String) (lean : Bool) (width y : Nat)
    (fg : Color) : Array Item × Nat × Nat := Id.run do
  let th := s.theme
  let adv := max 1 (monoAdv g (ePt g))
  let perLine := max 8 (width * 100 / adv)
  let lh := lineH g
  let mut st := Lex.State.normal
  let mut out : Array Item := #[]
  let mut ly := y
  let mut widest := 0
  for line in ls do
    let (segs, st') := if lean then Markdown.leanSegs th st line else (#[(line, ({} : Style))], st)
    st := st'
    -- wrap by cells
    let mut col := 0
    for (t, sty) in segs do
      let c := if sty.fg == .default then fg else sty.fg
      let mut run := ""
      for ch in t.toList do
        let cw := charWidth ch
        if col + cw > perLine then
          if !run.isEmpty then
            out := out.push
              (.text ((col - min col (listWidth run.toList)) * adv / 100) ly run (ePt g) c
                (mono + (if sty.bold then 700 else 400)))
          run := ""
          widest := max widest (col * adv / 100)
          ly := ly + lh
          col := 0
        run := run.push ch
        col := col + cw
      if !run.isEmpty then
        out := out.push
          (.text ((col - min col (listWidth run.toList)) * adv / 100) ly run (ePt g) c
            (mono + (if sty.bold then 700 else 400)))
    widest := max widest ((col * adv + 99) / 100)
    ly := ly + lh
  return (out, ly - y, widest)

/-- Add a block's items to the flow (8 points above every block but the first). -/
def Flow.add (f : Flow) (its : Array Item) (h w : Nat) (gap : Nat := blockGap) : Flow :=
  let y0 := if f.any then f.y + gap else f.y
  { items := f.items ++ its.map (fun
      | .text x y t z c wt => .text x (y + y0) t z c wt
      | .rect x y w h c r => .rect x (y + y0) w h c r
      | .rule y => .rule (y + y0)), y := y0 + h, w := max f.w w, any := true }

/-- The hover's contents laid out at most `width` wide: the signature, a rule, the docstring. -/
def contents (s : State) (g : PxGeom) (h : HoverState) (width : Nat) : Flow := Id.run do
  let th := s.theme
  let fg := s.theme.fgOr .hover th.popup.fg
  let link := s.theme.fgOr .abbrevFg th.accent.fg
  let codeBg := th.currentLineBg  -- `textCodeBlock.background` (#242526 in Dark 2026)
  let codeBg := if codeBg == .default then th.tabActiveBg else codeBg
  let mut f : Flow := {}
  let sig := if h.sig.isEmpty then
    String.intercalate "\n" (h.all.extract 0 h.sigRows).toList else h.sig
  if !sig.trimAscii.isEmpty then
    let (its, hh, ww) := codeItems s g (sig.splitOn "\n").toArray true width 0 fg
    f := f.add its hh ww
  let doc := h.doc.trimAscii.toString
  if doc.isEmpty && h.sig.isEmpty && h.sigRows == 0 then
    -- no structure known: the box's rows as plain prose
    for l in h.all do
      let (its, hh, ww) := paraItems s g #[{ t := l }] 0 0 width 0 fg link codeBg
      f := f.add its hh ww 0
    return f
  if doc.isEmpty then return f
  if f.any then
    -- `hr { margin: 4px -8px -4px }` after the block's 8: the rule 8 below, the text 4 under it
    f := { f with items := f.items.push (.rule (f.y + blockGap)), y := f.y + blockGap + 1 }
    f := { f with any := false, y := f.y + 4 }
  for b in Markdown.parse (doc.splitOn "\n").toArray do
    match b with
    | .para inl | .heading _ inl =>
      let bold := match b with | .heading .. => true | _ => false
      let rs := (runsOf inl).map fun r => { r with bold := r.bold || bold }
      if rs.all (·.t.trimAscii.isEmpty) then continue
      let (its, hh, ww) := paraItems s g rs 0 0 width 0 fg link codeBg
      f := f.add its hh ww
    | .code info ls =>
      let lang := info.toLower
      let (its, hh, ww) :=
        codeItems s g ls (lang == "lean" || lang == "lean4" || lang.isEmpty) width 0 fg
      f := f.add its hh ww
    | .list ordered start items =>
      let mut its : Array Item := #[]
      let mut y := 0
      let mut ww := 0
      let mut k := 0
      for (lv, inl) in items do
        let ind := 20 + 16 * lv
        let marker := if ordered && lv == 0 then s!"{start + k}." else "•"
        if lv == 0 then k := k + 1
        its := its.push
          (.text (ind - min ind 14)
            (y + (proseLine - min proseLine (s.uiMetrics.lineBox proseSize)) / 2) marker proseSize
            fg)
        let (is2, hh, w2) := paraItems s g (runsOf inl) ind ind width y fg link codeBg
        its := its ++ is2
        y := y + hh
        ww := max ww w2
      f := f.add its y ww
    | .quote paras =>
      for p in paras do
        let (its, hh, ww) := paraItems s g (runsOf p) 10 10 width 0 th.dim.fg link codeBg
        f := f.add (#[.rect 0 0 3 hh th.borderLine] ++ its) hh ww
    | .rule =>
      f :=
        { f with items := f.items.push (.rule (f.y + blockGap)), y := f.y + blockGap + 1,
                 any := false }
      f := { f with y := f.y + 4 }
    | .image alt _ =>
      let (its, hh, ww) :=
        paraItems s g #[{ t := s!"[image: {alt}]" }] 0 0 width 0 th.dim.fg link codeBg
      f := f.add its hh ww
    | .table header _ rows =>
      for r in #[header] ++ rows do
        let rs := r.foldl (init := #[]) fun a c => a ++ runsOf c ++ #[{ t := "  " }]
        let (its, hh, ww) := paraItems s g rs 0 0 width 0 fg link codeBg
        f := f.add its hh ww 0
  return f

/-! ### Placement -/

/-- The grid cell the hover hangs from (the reducer's `hoverRect` anchor). -/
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

/-- Room for a popup: the editor card inside its border (the gutter and the infoview included). -/
def area (p : PxLayout) : PxRect :=
  ⟨p.editor.x + 1, p.textTop, p.editor.w - min p.editor.w 2,
    p.editor.y + p.editor.h - min (p.editor.y + p.editor.h) (p.textTop + 1)⟩

/-- A `w × h` box for an anchor line at `(ax, ay)` (its height `lh`) inside `a`: below the line
when it fits there or has the more room, else above; moved left to stay inside; the height cut to
the room. `preferAbove` (the hover: VS Code's `editor.hover.above`, default on) tries
above first, and goes below when it does not fit above and below has the more room. -/
def place (a : PxRect) (ax ay lh w h : Nat) (preferAbove : Bool := false) : PxRect :=
  let w := min w a.w
  let x := max a.x (min ax (a.x + a.w - w))
  let below := a.y + a.h - min (a.y + a.h) (ay + lh)
  let above := ay - min ay a.y
  let goBelow := if preferAbove then !(h ≤ above || above ≥ below) else (h ≤ below || below ≥ above)
  if goBelow then ⟨x, ay + lh, w, min h below⟩
  else ⟨x, ay - min ay (min h above), w, min h above⟩

/-- The open hover's geometry in points: its box, the contents' viewport and scroll, the status
row and the reducer's cell box. -/
structure HoverGeo where
  /-- The hover's box in points. -/
  box : PxRect
  /-- The contents' viewport (inside the padding). -/
  view : PxRect
  /-- The laid-out contents. -/
  flow : Flow
  /-- The contents scrolled by this many points. -/
  off : Nat
  /-- The `Go to Definition` status row. -/
  status? : Option PxRect
  /-- The reducer's box (cells). -/
  cells : Rect
deriving Inhabited

/-- The open hover's geometry; `none` without a hover, while an overlay or a mode covers the
editor, or without pixel geometry. -/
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
  let inner := min maxInner (a.w - min a.w (2 * padX + 2))
  let f := contents s g h inner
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

/-- The painter of the hover: shadow, box, border, the scrolled contents, the slider and the
status row, in points; empty without a hover. -/
def hoverOps (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let some hg := hoverGeo? s l | return #[]
  let th := s.theme
  let b := hg.box
  let bg := s.theme.bgOr .hover th.popup.bg
  let border := s.theme.fgOr .hoverBorder th.borderLine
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
  out := out.push .unclip
  -- the slider (the pointer over the box, contents taller than the view)
  let hov := s.hoverPt.any fun (x, y) => b.contains x y
  if hov && hg.flow.y > v.h && v.h > 0 then
    let th' := hg.flow.y
    let sh := max 20 (v.h * v.h / th')
    let sy := v.y + (v.h - min v.h sh) * hg.off / max 1 (th' - min th' v.h)
    out := out.push
      (.rect (b.x + b.w - min (b.x + b.w) 10) sy 8 sh (s.theme.bgOr .scrollbarSliderBg th.dim.fg) 4)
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

/-! ### The suggest widget -/

/-- VS Code's codicon and colour for a completion kind (`CompletionItemKinds.toIcon`,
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

/-- The width of the suggest widget (points), VS Code's 430. -/
def suggestW : Nat := 430
/-- The width of the suggest widget's details panel (points). -/
def detailsW : Nat := 330

/-- The open suggest widget's geometry in points: its box, row height and count, the details
panel and the reducer's cell box. -/
structure SuggestGeo where
  /-- The list's box in points. -/
  box : PxRect
  /-- A row's height in points: row `i` starts `1 + i * itemH` below the box's top. -/
  itemH : Nat
  /-- The number of visible rows. -/
  rows : Nat
  /-- The details panel's box at the right of the list; `none` when there is no room or no
  detail. -/
  details? : Option PxRect
  /-- The reducer's cell box of the widget. -/
  cells : Rect
deriving Inhabited

/-- The open suggest widget's geometry; `none` without a completion, while an overlay or a mode
covers the editor, or without pixel geometry. -/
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

/-- The positions of `pre`'s characters in `label`: a prefix match (ignoring case), else the fuzzy
match's (`PxPick.matchIdx`, contiguous first). -/
def matchPositions (label pre : String) : Array Nat :=
  if pre.isEmpty then #[] else
  if label.toLower.startsWith pre.toLower then Array.range pre.length else PxPick.matchIdx pre label

/-- The box in points of row `i` of the suggest list `sg`, the rows moved up by `sub` points (the
part of a row the wheel scrolled out, `CompletionState.scrollSub`). -/
def rowRect (sg : SuggestGeo) (i : Nat) (sub : Nat := 0) : PxRect :=
  ⟨sg.box.x + 1, RowScroll.rowY (sg.box.y + 1) sg.itemH sub i, sg.box.w - min sg.box.w 2, sg.itemH⟩

/-- The details panel's contents: the type in the editor font, wrapped (`suggest-details`:
padded 4 / 8 inside a 1 point border). -/
def detailsFlow (s : State) (g : PxGeom) (d : String) : Flow :=
  let (its, hh, ww) := codeItems s g (d.trimAscii.toString.splitOn "\n").toArray true
    (detailsW - 2 * padX - 2) 0 (s.theme.fgOr .suggest s.theme.popup.fg)
  Flow.add {} its hh ww

/-- The painter of the suggest widget: shadow, box, rows with kind icon, label, highlighted
characters and detail, the focused row, the slider and the details panel, in points. -/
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
  let n := c.filtered.size
  if n > sg.rows && sg.rows > 0 then
    let ih := b.h - min b.h 2
    let sh := max 16 (ih * sg.rows / n)
    let sy := b.y + 1 + (ih - min ih sh) * c.scroll / max 1 (n - sg.rows)
    out := out.push
      (.rect (b.x + b.w - min (b.x + b.w) 9) sy 6 sh (s.theme.bgOr .scrollbarSliderBg th.dim.fg) 3)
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

/-- The painters of the popups: the hover's, then the suggest widget's. -/
def ops (s : State) (l : Layout := layout s) : Array ChromeOp := hoverOps s l ++ suggestOps s l

/-- The boxes (web views get holes there). -/
def boxes (s : State) (l : Layout := layout s) : Array PxRect :=
  (hoverGeo? s l).toArray.map (·.box) ++ (suggestGeo? s l).toArray.flatMap fun sg =>
    #[sg.box] ++ (sg.details?.map fun d => { d with h := max d.h sg.box.h }).toArray

/-- The suggest list's drawn row under point `y` (from 0, the first shown; the rows moved up by the
part of a row the wheel scrolled out; `sg.rows` for the row shown in part under them). -/
def suggestRowAt (s : State) (sg : SuggestGeo) (y : Nat) : Nat :=
  let sub := (s.completion?.map (·.scrollSub)).getD 0
  RowScroll.rowAt (sg.box.y + 1) sg.itemH sub y

/-- Whether a point is on the suggest list's row shown in part under its whole rows while it is
scrolled by part of a row (the event stands for the row after the cell `cellAt?` gives). -/
def suggestNextRow (s : State) (x y : Nat) (l : Layout := layout s) : Nat :=
  match suggestGeo? s l with
  | some sg => if sg.box.contains x y && suggestRowAt s sg y ≥ sg.rows then 1 else 0
  | none => 0

/-- The cell a point stands for while a popup is shown: in the suggest widget its row's cell of
the reducer's box, in the hover the reducer's box (its last row on the status row); outside the
boxes a point whose cell is under the reducer's box stands for no cell. -/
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

/-- The wheel over the pixel hover's box: the hover's largest scroll in points
(`HoverState.maxPt`: its contents' height less the view's) is set before the reducer scrolls it.
Taken in the GUI shell (`IdeilGui.Loop.pxEvents`); the events are kept. -/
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
`suggest.row:<i>` and `suggest.item:<label>` per visible row. -/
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
