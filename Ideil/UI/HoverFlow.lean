/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.HoverItems
import Ideil.UI.State.Engine
import Ideil.UI.Markdown

/-!
# The contents of the pixel hover, laid out

The contents of the pixel hover (`Ideil.UI.PxHover` draws them) as a flow of items in content
coordinates. The signature is a code block in the editor font. Then comes a rule, and then the
Markdown of the docstring in the UI font at 13 on 19 point lines (`docs/design/chrome.md`).

**Formulas.** With the math preview on, LeAnTeX lays out the formulas of the docstring at the size
of the prose × 1.21 (the `font-size: 1.21em` of KaTeX). It finds them with the Markdown rules of
`MathScan`, outside code. IDEiL places them as inline boxes. The height of a line is the larger of
the prose line and the height and depth of the formulas. Its formulas are on the baseline of the
text. A display formula is a separate block, centered. A formula that LeAnTeX rejects (KaTeX also
rejects it) shows its source.

**The cache.** `prepareHoverFlow` (from `State.prepareFrame`) lays out the open hover when it
opened. It also lays it out again when its contents, width, theme, fonts or the drawing of its
formulas changed (`FlowKey.fits`). It keeps the flow in `State.hoverFlow`. Each frame and event
reads it (`contentsCached`).
-/

namespace Ideil.UI.PxHover

open Ideil.Term Ideil.Lang

/-- The weight of `ChromeOp.text` plus this value is the editor font on its fixed advance. In
`IdeilGui.LowerText.textFold`, it is font 1, with the line box centered in a line of
`round(1.5 em)`. -/
def mono : Nat := 1000

/-- The em of the editor font (points). -/
def ePt (g : PxGeom) : Nat := max 6 g.fontPt
/-- The advance of the editor font at `size` (points × 100). -/
def monoAdv (g : PxGeom) (size : Nat) : Nat := g.cellW * size / ePt g
/-- The width of `t` in the editor font at `size`, in full points (wide characters are two cells).
-/
def monoW (g : PxGeom) (size : Nat) (t : String) : Nat :=
    (listWidth t.toList * monoAdv g size + 99) / 100
/-- The line height of the editor (points). -/
def lineH (g : PxGeom) : Nat := max 1 (g.cellH / 100)

/-- The prose metrics of VS Code in the hover: 13 on 19 (`line-height: 1.5em`). -/
def proseSize : Nat := 13
/-- The line height of the prose of the hover (points). -/
def proseLine : Nat := 19
/-- The maximum width of the contents of the hover (points), `--vscode-hover-maxWidth` 500. -/
def maxInner : Nat := 500
/-- The horizontal padding of the hover (points). -/
def padX : Nat := 8
/-- The vertical padding of the hover (points). -/
def padY : Nat := 4
/-- The gap between two blocks of the hover (points). -/
def blockGap : Nat := 8
/-- The em of the formulas in the hover, in hundredths of a point: the size of the prose × 1.21. -/
def mathEm : Nat := proseSize * 121

/-- One inline run of a paragraph. -/
structure Run where
  /-- The text of the run (for a formula, its source, shown when the formula is not drawn). -/
  t : String
  /-- True if the run is a code span (drawn in the editor font on a code background). -/
  code : Bool := false
  /-- True if the run is bold. -/
  bold : Bool := false
  /-- True if the run is a link (drawn in the link color). -/
  link : Bool := false
  /-- A formula: its TeX, and if it is display math. -/
  math : Option (String × Bool) := none
deriving Inhabited

/-- A formula for which a mark of a docstring stands (`Markdown.markMath`). -/
structure Mark where
  /-- The TeX. -/
  tex : String
  /-- True if the formula is display math. -/
  display : Bool
  /-- The source as written (shown when the formula is not drawn). -/
  src : String
  /-- True if the formula is drawn, because it is in the budget of the hover (`withinBudget`). If
  false, its source shows. -/
  draw : Bool := true
deriving Inhabited

/-- The formulas for which the marks of a docstring stand, by mark index. -/
abbrev Marks := Array Mark

/-- Text that can hold formula marks, as runs: the text between them, and a formula run for each.
-/
def markRuns (s : String) (fm : Marks) (bold link : Bool) : Array Run := Id.run do
  if fm.isEmpty || !s.any (Markdown.mathIdx? · |>.isSome) then
    return #[{ t := Markdown.decodeEntities s, bold, link }]
  let mut out : Array Run := #[]
  let mut run := ""
  for c in s.toList do
    match Markdown.mathIdx? c >>= (fm[·]?) with
    | some mk =>
      if !run.isEmpty then out := out.push { t := Markdown.decodeEntities run, bold, link }
      run := ""
      out := out.push
        { t := mk.src, bold, link, math := if mk.draw then some (mk.tex, mk.display) else none }
    | none => run := run.push c
  if !run.isEmpty then out := out.push { t := Markdown.decodeEntities run, bold, link }
  return out

/-- Markdown inlines as runs (code spans, bold, emphasis as plain, links, formulas `fm`). -/
partial def runsOf (xs : Array MarkdownLex.Inline) (bold link : Bool := false) (fm : Marks := #[]) :
    Array Run :=
  xs.foldl (init := #[]) fun out x => out ++ match x with
    | .text s => markRuns s fm bold link
    | .code s => #[{ t := s, code := true, bold, link }]
    | .bold s => runsOf (MarkdownLex.inlines s) true link fm
    | .em s => runsOf (MarkdownLex.inlines s) bold link fm
    | .link t u =>
      let r := runsOf (MarkdownLex.inlines t) bold true fm; if r.isEmpty then
        #[{ t := u, link := true }] else r
    | .image alt _ => #[{ t := s!"[image: {Markdown.decodeEntities alt}]" }]
    | .html h => if h.toLower.startsWith "<br" then #[{ t := " " }] else #[]

/-- The words of the runs. A word keeps the style of its run, and spaces end words. A code span and
a formula are one word each. -/
def words (rs : Array Run) : Array (Run × Bool) := Id.run do
  -- (word, a space follows)
  let mut out : Array (Run × Bool) := #[]
  for r in rs do
    if r.code || r.math.isSome then out := out.push (r, false); continue
    let parts := (r.t.splitOn " ").toArray
    for i in [0:parts.size] do
      let w := parts[i]!
      let sp := i + 1 < parts.size
      if w.isEmpty then
        if sp && !out.isEmpty then out := out.modify (out.size - 1) fun (a, _) => (a, true)
        continue
      out := out.push ({ r with t := w }, sp)
  return out

/-- The drawing of formula `tex` in the hover: the ops of LeAnTeX at the em of the hover. It is
`none` (its source) for a formula that LeAnTeX rejects. -/
def shapeOf? (s : State) (tex : String) (display : Bool) : Option TexMath.Sized :=
  (s.texDrawn? tex display).map fun l => l.sizedAt mathEm s.mathDpi

/-- The items of a line before it is placed. The y is relative to the top of the line, with the
baseline at that of the text. It also holds the extent of the line above and below that baseline
(hundredths of a point). -/
structure LineAcc where
  /-- The items. Text y is in points from the top of the line, and formula y is in hundredths (the
baseline). -/
  items : Array Item := #[]
  /-- The largest extent above the baseline. -/
  asc : Nat := 0
  /-- The largest extent below the baseline. -/
  desc : Nat := 0

/-- The items of a line `acc` placed at `ly` (points). They move down by what the formulas need
above the baseline of the text. `base` is in hundredths below the top of the line, and `lineH` is
the prose line. It gives the items and the height of the line (points). -/
def LineAcc.place (acc : LineAcc) (ly base lineH : Nat) : Array Item × Nat :=
  let shift := acc.asc - min acc.asc base
  let shiftPt := (shift + 99) / 100
  let h := max (lineH * 100) (shiftPt * 100 + base + max acc.desc (lineH * 100 - base))
  (acc.items.map fun
    | .text x y t z c wt => .text x (y + ly + shiftPt) t z c wt
    | .rect x y w h c r => .rect x (y + ly + shiftPt) w h c r
    | .rule y => .rule (y + ly + shiftPt)
    | .formula x y z c => .formula x (y + ly * 100 + shiftPt * 100) z c,
    (h + 99) / 100)

/-- The runs of a paragraph, wrapped at `width` from `x0` (continuation lines from `indent`), from
the `y` of the flow. It gives its items and height. Each line is as high as the prose line or its
formulas, the larger of the two. A display formula is a separate line, centered. -/
def paraItems (s : State) (g : PxGeom) (rs : Array Run) (x0 indent width y : Nat)
    (fg link codeBg : Color) : Array Item × Nat × Nat := Id.run do
  let m := s.uiMetrics
  let lb := m.lineBox proseSize
  let ty := (proseLine - min proseLine lb) / 2
  -- the text's baseline below the line's top: four fifths of the line box below its top
  let base := (ty + lb * 4 / 5) * 100
  let cpad := (proseSize * 4 + 5) / 10  -- `padding: 0 .4em`
  let space := m.widthPt proseSize 400 " "
  let mut out : Array Item := #[]
  let mut acc : LineAcc := { asc := base, desc := proseLine * 100 - base }
  let mut x := x0
  let mut ly := y
  let mut widest := 0
  let mut first := true
  let blank : LineAcc := { asc := base, desc := proseLine * 100 - base }
  for (r, sp) in words rs do
    let shape? := r.math.bind fun (tex, d) => shapeOf? s tex d
    -- a display formula drawn: the line so far, then the formula's block
    if let (some (_, true), some sh) := (r.math, shape?) then
      if !acc.items.isEmpty then
        let (its, h) := acc.place ly base proseLine
        out := out ++ its
        ly := ly + h
      out := out.push (.formula 0 (ly * 100 + sh.ascent) sh true)
      ly := ly + (sh.ascent + sh.descent + 99) / 100
      widest := max widest ((sh.width + 99) / 100)
      acc := blank
      x := indent
      first := true
      continue
    let wt := if r.bold then 700 else 400
    let w := match shape? with
      | some sh => (sh.width + 99) / 100
      | none => if r.code then monoW g proseSize r.t + 2 * cpad else m.widthPt proseSize wt r.t
    if !first && x + w > width && x > indent then
      let (its, h) := acc.place ly base proseLine
      out := out ++ its
      ly := ly + h
      acc := blank
      x := indent
    first := false
    match shape? with
    | some sh =>
      acc := { items := acc.items.push (.formula (x * 100) base sh),
               asc := max acc.asc sh.ascent, desc := max acc.desc sh.descent }
    | none =>
      if r.code then
        let ct := Item.text (x + cpad) ((proseLine - min proseLine (proseSize * 3 / 2)) / 2) r.t
          proseSize (if r.link then link else fg) (mono + (if r.bold then 700 else 400))
        acc := { acc with items := (acc.items.push (.rect x 1 w (proseLine - 2) codeBg 3)).push ct }
      else
        let tt := Item.text x ty r.t proseSize (if r.link then link else fg) wt
        acc := { acc with items := acc.items.push tt }
    x := x + w
    widest := max widest x
    if sp then x := x + space
  if !acc.items.isEmpty || ly == y then
    let (its, h) := acc.place ly base proseLine
    out := out ++ its
    ly := ly + h
  return (out, ly - y, widest)

/-- Code lines in the editor font from `y`, with the colors of Lean when `lean`, wrapped at
`width`. -/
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

/-- Adds the items of a block to the flow (8 points above each block except the first). -/
def Flow.add (f : Flow) (its : Array Item) (h w : Nat) (gap : Nat := blockGap) : Flow :=
  let y0 := if f.any then f.y + gap else f.y
  { f with
    items := f.items ++ its.map (fun
      | .text x y t z c wt => .text x (y + y0) t z c wt
      | .rect x y w h c r => .rect x (y + y0) w h c r
      | .rule y => .rule (y + y0)
      | .formula x y z c => .formula x (y + y0 * 100) z c),
    y := y0 + h, w := max f.w w, any := true }

/-- With the math preview on, the lines of the docstring with its formulas marked
(`Markdown.markMath`). It also gives what the marks stand for (TeX, display, the source as written).
Else it gives the lines as they are. -/
def markDoc (s : State) (lines : Array String) : Array String × Marks :=
  if !s.mathPreview then (lines, #[]) else
  let fs := Markdown.formulas lines
  if fs.isEmpty then (lines, #[]) else
  let src (sp : Ideil.Lang.MathScan.MathSpan) : String :=
    if sp.singleLine then
      String.ofList (((lines.getD sp.line "").toList.drop sp.start).take (sp.stop - sp.start))
    else (if sp.display then "$$" ++ sp.tex ++ "$$" else "$" ++ sp.tex ++ "$")
  (Markdown.markMath lines fs,
    fs.map fun sp => { tex := sp.tex, display := sp.display, src := src sp })

/-- The maximum number of formula ops that a hover draws (the formulas of a docstring, in order).
The formulas past them show their source. Thus a hover stays in its share of the op store of the
GUI, for any docstring of a dependency. -/
def opsMax : Nat := 32768

/-- `fm` with the formulas past the budget of the hover marked to show their source. IDEiL counts
the formulas in order, each by the ops with which LeAnTeX draws it (`shapeOf?`). A formula that
LeAnTeX rejects costs none. It draws them while the count stays in `opsMax`. -/
def withinBudget (s : State) (fm : Marks) : Marks := Id.run do
  let mut left := opsMax
  let mut out : Marks := #[]
  for mk in fm do
    let n := ((shapeOf? s mk.tex mk.display).map (·.ops.size)).getD 0
    if n ≤ left then
      left := left - n
      out := out.push mk
    else
      left := 0
      out := out.push { mk with draw := false }
  return out

/-- The contents of the hover laid out at most `width` wide: the signature, a rule, the docstring.
-/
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
  let (lines, fm) := markDoc s (doc.splitOn "\n").toArray
  let fm := withinBudget s fm
  for b in Markdown.parse lines do
    match b with
    | .para inl | .heading _ inl =>
      let bold := match b with | .heading .. => true | _ => false
      let rs := (runsOf inl (fm := fm)).map fun r => { r with bold := r.bold || bold }
      if rs.all (fun r => r.math.isNone && r.t.trimAscii.isEmpty) then continue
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
        let (is2, hh, w2) := paraItems s g (runsOf inl (fm := fm)) ind ind width y fg link codeBg
        its := its ++ is2
        y := y + hh
        ww := max ww w2
      f := f.add its y ww
    | .quote paras =>
      for p in paras do
        let (its, hh, ww) :=
          paraItems s g (runsOf p (fm := fm)) 10 10 width 0 th.dim.fg link codeBg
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
        let rs := r.foldl (init := #[]) fun a c => a ++ runsOf c (fm := fm) ++ #[{ t := "  " }]
        let (its, hh, ww) := paraItems s g rs 0 0 width 0 fg link codeBg
        f := f.add its hh ww 0
  return f

/-! ### The cache -/

/-- The space for a popup: the editor card in its border (with the gutter and the infoview). -/
def area (p : PxLayout) : PxRect :=
  ⟨p.editor.x + 1, p.textTop, p.editor.w - min p.editor.w 2,
    p.editor.y + p.editor.h - min (p.editor.y + p.editor.h) (p.textTop + 1)⟩

/-- The width in points of the contents of the hover in the space `a`: at most `maxInner`. -/
def innerOf (a : PxRect) : Nat := min maxInner (a.w - min a.w (2 * padX + 2))

/-- What the contents of hover `h`, `width` points wide, depend on in `s` (`FlowKey`). -/
def flowKey (s : State) (g : PxGeom) (h : HoverState) (width : Nat) : FlowKey :=
  { sig := h.sig, doc := h.doc, all := h.all, sigRows := h.sigRows, width, theme := s.theme,
    metrics := s.uiMetrics, geom := (g.fontPt, g.cellW, g.cellH, g.dpi),
    mathSig := if s.mathPreview then s.mathSig else 0 }

/-- The contents of hover `h`, `width` points wide. They are the ones that `prepareHoverFlow` kept,
while they fit, else IDEiL lays them out now. -/
def contentsCached (s : State) (g : PxGeom) (h : HoverState) (width : Nat) : Flow :=
  match s.hoverFlow with
  | some (k, f) => if k.fits (flowKey s g h width) then f else contents s g h width
  | none => contents s g h width

/-- The open hover, kept in `State.hoverFlow`. It is laid out again for the next frame when what it
was laid out for changed, or when it opened in this frame. Nothing is kept without a hover. Before
the flow is laid out, `ensure` lays out each formula of the docstring into the formula cache
(`State.texEnsure`). Thus the flow and its budget (`withinBudget`) find each formula there. A
formula is laid out one time, for any number of layouts of the hover. -/
def prepareHoverFlow (s : State) (ensure : State → String → Bool → State := fun s _ _ => s) :
    State :=
  match s.hover?, (layout s).px with
  | some h, some p =>
    let w := innerOf (area p)
    let key := flowKey s p.geom h w
    if s.hoverFlow.any (·.1.fits key) then s else
    let (_, fm) := markDoc s (h.doc.trimAscii.toString.splitOn "\n").toArray
    let s := fm.foldl (fun s mk => ensure s mk.tex mk.display) s
    { s with hoverFlow := some (key, contents s p.geom h w) }
  | _, _ => if s.hoverFlow.isSome then { s with hoverFlow := none } else s

end Ideil.UI.PxHover
