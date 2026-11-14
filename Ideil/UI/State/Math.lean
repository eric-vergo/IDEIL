/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.DisplayMap
import Ideil.UI.State.Access

/-!
# Math preview state

The math preview's view of the active tab: whether it applies (`mathActive`), which spans the
caret, the selection and the diagnostics reveal, the rendered bitmaps, their keys and errors, and
the formulas LeAnTeX lays out (`texDrawn?`, `mathShown?`), and the display map (`lineMap`,
`viewRows`, `editorCellOff?`, `mathBlockAt?`, `displaySpan?`) that turns buffer lines into screen
rows when display math takes rows of its own.

## Implementation notes

In the GUI a formula LeAnTeX draws (`MathEngine`) takes the cells and rows of its laid-out size
at once. Otherwise, without a bitmap (the terminal, or the GUI before KaTeX answered) a concealed
span shows a Unicode approximation (`placeholderCells` wide, one block row for display math); a
span with a bitmap takes the bitmap's cells and rows; a span KaTeX failed on shows its source.
While the bitmap for a new ink colour is on its way, the one for the old colour is shown.

## References

* `docs/decisions/WP6-M1-display-map.md`: the display map.
* `docs/decisions/WP6-M2-renderer.md`: the bitmap renderer.
-/

namespace Ideil.UI

open Ideil.Core

namespace State

/-- The math preview applies to the active tab: the setting is on and the tab is a text tab of a
language with math (Lean, Markdown). -/
def mathActive (s : State) : Bool :=
  s.mathPreview && s.cur.kind == .text && Ideil.Lang.MathScan.DocLang.ofLang s.cur.lang != .none

/-- The ranges that reveal a math span besides the caret and the selection: the diagnostics and the
current find match. -/
def mathTouch (s : State) : Array (Pos × Pos) :=
  let ds := s.diagnostics.map fun d => (d.start, d.stop)
  match s.find?.bind fun f => if f.forPath != s.doc.path then none else f.currentMatch? with
  | some m => ds.push m
  | none => ds

/-- Whether span `sp` shows its source (`spanRevealed` with the active tab's caret, selection,
diagnostics, find match and horizontal scroll). -/
def revealed (s : State) (sp : Ideil.Lang.MathScan.MathSpan) : Bool :=
  spanRevealed sp s.buf.cur s.selection? s.mathTouch s.scrollCol

/-! ### Bitmaps -/

/-- Bitmaps are drawn for this state: the renderer is there and the window has pixel geometry. -/
def mathBitmaps (s : State) : Bool := s.mathRender && s.pxGeom.isSome

/-- The key of the bitmap of formula `tex` (`display`: display math): it includes the editor
font's size and foreground and the backing scale, so a change of any redraws it. -/
def mathKeyOf (s : State) (tex : String) (display : Bool) : String :=
  let g := s.pxGeom.getD { winW := 0, winH := 0, cellW := 0, cellH := 0 }
  MathImg.key tex display g.fontPt s.theme.editor.fg g.dpi

/-- The key of formula `tex`'s bitmap without the ink colour (`mathPrev`'s keys). -/
def mathKeyAnyInk (s : State) (tex : String) (display : Bool) : String :=
  let g := s.pxGeom.getD { winW := 0, winH := 0, cellW := 0, cellH := 0 }
  MathImg.key tex display g.fontPt .default g.dpi

/-- The bitmap of formula `tex` to show and what is known of it: its own; while that is on its way
(or not asked yet), the last one drawn of the formula in another ink colour (a theme change keeps
the old picture until the new one arrives); `none`: nothing known, or no bitmaps. -/
def mathImgKeyOf? (s : State) (tex : String) (display : Bool) : Option (String × MathImg) :=
  if !s.mathBitmaps then none else
  let k := s.mathKeyOf tex display
  let own := s.mathImgs[k]?
  match own with
  | some (.ready ..) | some (.failed _) => own.map (k, ·)
  | _ =>
    let older := (s.mathPrev[s.mathKeyAnyInk tex display]?).getD #[]
    let drawn (k' : String) : Option (String × MathImg) :=
      match s.mathImgs[k']? with
      | some (MathImg.ready w h) => some (k', MathImg.ready w h)
      | _ => none
    match older.findSome? drawn with
    | some r => some r
    | none => own.map (k, ·)

/-- `mathImgKeyOf?` of span `sp`'s formula. -/
def mathImgKey? (s : State) (sp : Ideil.Lang.MathScan.MathSpan) : Option (String × MathImg) :=
  s.mathImgKeyOf? sp.tex sp.display

/-- What is known of span `sp`'s bitmap (`none`: nothing asked yet, or no bitmaps). -/
def mathImg? (s : State) (sp : Ideil.Lang.MathScan.MathSpan) : Option MathImg :=
  (s.mathImgKey? sp).map (·.2)

/-- An inline bitmap `h` points high that would have to shrink below 70 % to fit its row (the
renderer fits an inline formula into the row and a quarter row above and below) on a 1× display:
too small to read there (a fraction is 6 pixels high), so the span keeps the Unicode
approximation. At 2× the shrunk bitmap stays readable and is drawn. -/
def mathTooTall (s : State) (sp : Ideil.Lang.MathScan.MathSpan) (h : Nat) : Bool :=
  match s.pxGeom with
  | some g => !sp.display && g.dpi < 200 && h * 100 * 14 > g.cellH * 30
  | none => false

/-- KaTeX's message as the hover and the block row show it: `KaTeX: ` once (KaTeX's own messages
start with `KaTeX parse error: `). -/
def mathErrorText (e : String) : String :=
  let e := (e.dropPrefix? "KaTeX parse error: ").map (·.toString) |>.getD e
  let e := (e.dropPrefix? "KaTeX: ").map (·.toString) |>.getD e
  s!"KaTeX: {e}"

/-! ### Formulas LeAnTeX lays out -/

/-- At most this many formulas are kept laid out (`texCache`); past it only the ones this frame
needs are kept. -/
def texKeep : Nat := 4096

/-- LeAnTeX draws formulas: the GUI with pixel geometry, unless `IDEIL_MATH_ENGINE=katex`. -/
def mathLeanOn (s : State) : Bool := s.mathEngine != .katex && s.pxGeom.isSome

/-- The formulas' em in hundredths of a point: the editor font's size × 1.21 (KaTeX's
`font-size: 1.21em`). -/
def mathEm (s : State) : Nat := (s.pxGeom.map (·.fontPt)).getD 12 * 121

/-- The backing scale, percent. -/
def mathDpi (s : State) : Nat := (s.pxGeom.map (·.dpi)).getD 100

/-- Formula `tex` as LeAnTeX lays it out: from `texCache`, else laid out now (with the measured
advances, `texAdv`). -/
def texLook (s : State) (tex : String) (display : Bool) : TexMath.Entry :=
  (s.texCache[TexMath.key tex display]?).getD (TexMath.layout tex display s.texAdv)

/-- The layout of formula `tex` when LeAnTeX draws it: it is laid out, and with the engine `auto`
and the bitmaps there, every glyph has KaTeX's own metrics (else the KaTeX bitmap draws it; with
no bitmaps LeAnTeX draws it, its other glyphs at the advance of the font that draws them). -/
def texDrawn? (s : State) (tex : String) (display : Bool) : Option TexMath.Laid :=
  if !s.mathLeanOn then none else
  match s.texLook tex display with
  | .ok l => if s.mathEngine == .lean || l.exact || !s.mathBitmaps then some l else none
  | .error _ => none

/-- LeAnTeX's message for formula `tex` with the engine `lean`, and with `auto` when there are no
bitmaps (with them a formula LeAnTeX rejects goes to KaTeX, whose message is the same). -/
def texError? (s : State) (tex : String) (display : Bool) : Option String :=
  if !s.mathLeanOn || (s.mathEngine != .lean && s.mathBitmaps) then none else
  match s.texLook tex display with
  | .error m => some m
  | .ok _ => none

/-- The em a formula is drawn at: the editor's; an inline formula taller than its row and a
quarter row above and below is scaled down to fit them (as its bitmap is). -/
def texEmFor (s : State) (l : TexMath.Laid) (display : Bool) : Nat :=
  let em := s.mathEm
  match s.pxGeom with
  | some g =>
    let band := g.cellH * 3 / 2
    let ext := l.extent em
    if display || ext ≤ band || ext == 0 then em else max 1 (em * band / ext)
  | none => em

/-- How span `sp` is drawn in the GUI. -/
inductive MathShown where
  /-- By LeAnTeX, at an em of `em` hundredths of a point. -/
  | tex (l : TexMath.Laid) (em : Nat)
  /-- As the bitmap `key`, `w × h` points. -/
  | bitmap (key : String) (w h : Nat)
deriving Inhabited

/-- How span `sp` is drawn in the GUI: by LeAnTeX, or as its bitmap once drawn; `none` (the
approximation, or the source) otherwise and for an inline formula too tall for its row at 1×
(`mathTooTall`). -/
def mathShown? (s : State) (sp : Ideil.Lang.MathScan.MathSpan) : Option MathShown :=
  match s.texDrawn? sp.tex sp.display with
  | some l =>
    if s.mathTooTall sp ((l.extent s.mathEm + 99) / 100) then none
    else some (.tex l (s.texEmFor l sp.display))
  | none =>
    match s.mathImgKey? sp with
    | some (k, .ready w h) => if s.mathTooTall sp h then none else some (.bitmap k w h)
    | _ => none

/-- The key of span `sp` when it is drawn: `TexMath.key` for a formula LeAnTeX draws, else its
bitmap's. -/
def mathReadyKey? (s : State) (sp : Ideil.Lang.MathScan.MathSpan) : Option String :=
  match s.mathShown? sp with
  | some (.tex ..) => some (TexMath.key sp.tex sp.display)
  | some (.bitmap k ..) => some k
  | none => none

/-- KaTeX's message for span `sp` when it failed (the span shows its source, squiggled): LeAnTeX's
with the engine `lean`, else the bitmap renderer's. -/
def mathError? (s : State) (sp : Ideil.Lang.MathScan.MathSpan) : Option String :=
  match s.texError? sp.tex sp.display with
  | some e => some e
  | none =>
    if (s.texDrawn? sp.tex sp.display).isSome then none else
    match s.mathImg? sp with
    | some (.failed e) => if e.isEmpty then none else some e
    | _ => none

/-- Cells of `cellW` (points × 100) that `w` hundredths of a point take (at least 1). -/
def cellsOfPt100 (w cellW : Nat) : Nat := max 1 ((w + cellW - 1) / max cellW 1)

/-- The cells a concealed span takes: its drawn width (LeAnTeX's, or its bitmap's once drawn),
else the Unicode approximation's (`placeholderCells`). -/
def mathCells (s : State) (sp : Ideil.Lang.MathScan.MathSpan) : Nat :=
  if sp.display then 0 else
  match s.mathShown? sp, s.pxGeom with
  | some (.tex l em), some g => cellsOfPt100 (l.widthAt em) g.cellW
  | some (.bitmap _ w _), some g => MathImg.cellsFor w g.cellW
  | _, _ => placeholderCells sp

/-- The block rows a display span takes below its line: its drawn height (LeAnTeX's, or its
bitmap's once drawn), else one. -/
def mathBlockRows (s : State) (sp : Ideil.Lang.MathScan.MathSpan) : Nat :=
  match s.mathShown? sp, s.pxGeom with
  | some (.tex l em), some g => cellsOfPt100 (l.extent em) g.cellH
  | some (.bitmap _ _ h), some g => MathImg.rowsFor h g.cellH
  | _, _ => 1

/-- The ops of the formula LeAnTeX draws for span `sp` (`none` when it does not draw it). -/
def mathSized? (s : State) (sp : Ideil.Lang.MathScan.MathSpan) : Option TexMath.Sized :=
  match s.mathShown? sp with
  | some (.tex l em) => some (l.sizedAt em s.mathDpi)
  | _ => none

/-- The ops of formula `tex` when LeAnTeX draws it (a Markdown preview's: no span, no row fit). -/
def texSized? (s : State) (tex : String) (display : Bool) : Option TexMath.Sized :=
  (s.texDrawn? tex display).map fun l => l.sizedAt (s.texEmFor l display) s.mathDpi

/-- The cells after which formula `z` may break in a pane of cells `cellW` wide (points × 100): its
`breaks`, each in the cell it falls in (a piece ending there may reach into the next cell, which
is the end of its row). -/
def breakCells (z : TexMath.Sized) (cellW : Nat) : Array Nat :=
  z.breaks.map (· / max cellW 1)

/-- The drawing of a formula in a pane of cells (the Markdown preview, the infoview's messages):
`none` with the math preview off; else, with pixel geometry, a formula's key, cells, rows and the
cells after which it may break (`breakCells`), at once for one LeAnTeX draws and once its bitmap is
drawn for the others; `failed` with the message for one both engines reject (`mathError?`'s
rule); `pending` otherwise and in the terminal (the caller shows its source or its
approximation). -/
def mathLook? (s : State) : Option Infoview.MathLook :=
  if !s.mathPreview then none else some fun tex display =>
    match s.pxGeom with
    | none => .pending
    | some g =>
      match s.texDrawn? tex display with
      | some l =>
        let em := s.texEmFor l display
        let br := if display then #[] else breakCells (l.sizedAt em s.mathDpi) g.cellW
        .drawn (TexMath.key tex display) (cellsOfPt100 (l.widthAt em) g.cellW)
          (cellsOfPt100 (l.extent em) g.cellH) br
      | none =>
        match s.texError? tex display with
        | some e => .failed e
        | none =>
          match s.mathImgKeyOf? tex display with
          | some (key, .ready w h) =>
            .drawn key (MathImg.cellsFor w g.cellW) (MathImg.rowsFor h g.cellH)
          | some (_, .failed e) => if e.isEmpty then .pending else .failed e
          | _ => .pending

/-- A fingerprint of what `mathLook?` answers: the engine, the geometry and the bitmaps known
(`mathGen`); a pane laid out with formulas is laid out again when it changes. -/
def mathSig (s : State) : UInt64 :=
  let g := s.pxGeom.getD { winW := 0, winH := 0, cellW := 0, cellH := 0 }
  let engine : Nat := match s.mathEngine with | .lean => 1 | .katex => 2 | .auto => 3
  mixHash (hash s.mathGen) (mixHash (hash engine)
    (mixHash (hash g.fontPt) (mixHash (hash g.cellW) (mixHash (hash g.cellH) (hash g.dpi)))))

/-- The formula LeAnTeX laid out (`z`) drawn in the cell rectangle `x y w h`, placed as an
`ImageDraw` of its bitmap would be (`place`), cut at `clip`, in the editor's foreground. -/
def texDraw (s : State) (z : TexMath.Sized) (x y w h place : Nat)
    (clip : Option (Nat × Nat × Nat × Nat)) : Ideil.Term.FormulaDraw :=
  { x, y, w, h, place, clip, width := z.width, ascent := z.ascent, descent := z.descent,
    ops := z.ops, masks := z.masks, color := s.theme.editor.fg, wants := z.missing }

/-- `scr` with the formulas of one row of a pane of cells (its `math` and `mathBlock` spans,
`Markdown.LB.math`, `Infoview.messageLines`): the row on screen row `y`, its cell 0 at column `x0`,
`w` cells wide, cut at `clip`; each drawn once, by LeAnTeX over its no-break spaces, else as its
bitmap. An inline formula broken over rows draws on each row the piece between its breaks
(`TexMath.Sized.piece`; the span's `col` is the piece's first cell in the formula), flush left;
a formula wider than what the row shows of it starts at its first cell (flush left), cut at the
row's end and at `clip`. -/
def mathOverRow (s : State) (scr : Ideil.Term.Screen) (spans : Array (Nat × Nat × SpanRef))
    (x0 y w : Nat) (clip : Option (Nat × Nat × Nat × Nat)) : Ideil.Term.Screen := Id.run do
  let mut scr := scr
  let cellW := (s.pxGeom.map (·.cellW)).getD 1
  for (c0, c1, ref) in spans do
    if let some key := ref.name? then
      if ref.isMath && c0 < w then
        let inl := ref.kind == "math"
        let (dx, dw) := (x0 + c0, min c1 w - c0)
        let dh := if inl then 1 else max ref.line 1
        -- the row's end and the pane: what a formula wider than its cells there is cut at
        let rowClip := clip.map fun (cx, cy, cw, ch) =>
          (cx, cy, min cw (x0 + w - min (x0 + w) cx), ch)
        match (TexMath.ofKey? key).bind fun (t, d) => s.texSized? t d with
        | some z =>
          -- the piece this row shows: from the break at its first cell to the break at its end
          let bs := z.breaks
          let atCell (c : Nat) : Option Nat := bs.find? (· / max cellW 1 == c)
          let xa := if !inl || ref.col == 0 then some 0 else atCell ref.col
          let xb := if inl then (atCell (ref.col + (c1 - c0))).getD z.width else z.width
          match xa with
          | some xa =>
            let whole := xa == 0 && xb == z.width
            let wide : Bool := decide (z.width > dw * cellW)
            let place := if !inl then 2 else if whole && !wide then 1 else 9
            let z := if whole then z else
              { z with ops := z.piece xa xb, width := xb - min xb xa }
            let d := s.texDraw z dx y dw dh place (if wide || !whole then rowClip else clip)
            scr := { scr with formulas := scr.formulas.push d }
          | none => pure ()
        | none =>
          -- a bitmap is not broken: its first piece shows it, cut at the row's end when wider
          if ref.col == 0 then
            let wide : Bool := match s.mathImgs[key]? with
              | some (MathImg.ready bw _) => decide (MathImg.cellsFor bw cellW > dw)
              | _ => false
            let place := if !inl then 2 else if wide then 9 else 1
            let d : Ideil.Term.ImageDraw :=
              { src := .mem key, x := dx, y, w := dw, h := dh, place,
                clip := if wide then rowClip else clip }
            scr := { scr with images := scr.images.push d }
  return scr

/-! ### Advances of other fonts' glyphs -/

/-- The characters of the formulas of frame `scr` whose advance in the font that draws them is
still to be measured (`FormulaDraw.wants`), once each. -/
def texWants (s : State) (scr : Ideil.Term.Screen) : Array (String × Char) :=
  scr.formulas.foldl (init := #[]) fun acc d =>
    d.wants.foldl (init := acc) fun acc k =>
      if s.texAdv.contains k || acc.contains k then acc else acc.push k

/-- `s` with the advances `got` measured (`texAdv`): the formulas laid out without one of them
are laid out again (dropped from `texCache`; the panes' and the hover's layouts follow
`mathGen`). The caller prepares the frame again. -/
def texMeasured (s : State) (got : Array ((String × Char) × Option Nat)) : State :=
  if got.isEmpty then s else
  let adv := got.foldl (fun m (k, v) => m.insert k v) s.texAdv
  let cache := s.texCache.filter fun _ e => match e with
    | .ok l => l.missing.isEmpty
    | .error _ => true
  { s with texAdv := adv, texCache := cache, mathGen := s.mathGen + 1, hoverFlow := none }

/-! ### The display map -/

/-- The display map of buffer line `line` shown from buffer column `origin`: the identity unless
the math preview is active and the line ends spans. A span KaTeX failed on shows its source; a
drawn one takes its bitmap's cells. `also` is revealed too (a vertical move landing in it). -/
def lineMapAt (s : State) (line origin : Nat) (also : Option Ideil.Lang.MathScan.MathSpan := none) :
    LineMap :=
  let text := s.buf.getLine line
  if !s.mathActive then LineMap.identity line text origin else
  let spans := s.cur.math.on line
  if spans.isEmpty then LineMap.identity line text origin else
  let touch := s.mathTouch
  let sel := s.selection?
  let cur := s.buf.cur
  LineMap.build line text spans origin (fun sp => spanRevealed sp cur sel touch origin ||
    (s.mathError? sp).isSome || also == some sp) s.mathCells

/-- The display map of buffer line `line` at the editor's horizontal scroll. -/
def lineMap (s : State) (line : Nat) : LineMap := s.lineMapAt line s.scrollCol

/-- Block rows below line `l` (display math ending on it; 0 with the preview off). -/
def mathExtraRows (s : State) (l : Nat) : Nat :=
  if !s.mathActive then 0 else
  ((s.cur.math.on l).filter (·.display)).foldl (fun n sp => n + s.mathBlockRows sp) 0

/-- The editor's screen rows for a text area of `h` rows. -/
def viewRows (s : State) (h : Nat) : ViewRows :=
  if !s.mathActive then ViewRows.build s.scrollLine h s.buf.lineCount
  else ViewRows.build s.scrollLine h s.buf.lineCount s.mathExtraRows

/-- The cell of buffer position `p` in a text area of `h` rows, as offsets `(cells right of the
area's left edge, row)`, when its line is on screen and `p` is not left of the horizontal scroll
(the caller checks the width). The one mapping behind the cursor, `cellOf`, popups and menus. -/
def editorCellOff? (s : State) (h : Nat) (p : Pos) : Option (Nat × Nat) :=
  if p.col < s.scrollCol then none else
  if !s.mathActive then
    if p.line < s.scrollLine || p.line ≥ s.scrollLine + h then none else
    some ((s.lineMap p.line).toDisplay p.col, p.line - s.scrollLine)
  else
  (s.viewRows h).rowOf? p.line |>.map fun r => ((s.lineMap p.line).toDisplay p.col, r)

/-- Block row `k` (from 1) below line `l`: the display span it shows and the row inside that span's
block (from 0). -/
def mathBlockAt? (s : State) (l k : Nat) : Option (Ideil.Lang.MathScan.MathSpan × Nat) := Id.run do
  let mut acc := 0
  for sp in (s.cur.math.on l).filter (·.display) do
    let n := s.mathBlockRows sp
    if k ≤ acc + n then return some (sp, k - 1 - acc)
    acc := acc + n
  return none

/-- The display span shown on block row `k` (from 1) below line `l`. -/
def displaySpan? (s : State) (l k : Nat) : Option Ideil.Lang.MathScan.MathSpan :=
  (s.mathBlockAt? l k).map (·.1)

end State

end Ideil.UI
