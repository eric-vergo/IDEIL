/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.DisplayMap
import Ideil.UI.State.Access

/-!
# Math preview state

The math preview's view of the active tab: whether it applies (`mathActive`), which spans the
caret, the selection and the diagnostics reveal, the formulas LeAnTeX lays out (`texDrawn?`,
`mathShown?`) and their errors, and the display map (`lineMap`, `viewRows`, `editorCellOff?`,
`mathBlockAt?`, `displaySpan?`) that turns buffer lines into screen rows when display math takes
rows of its own.

## Implementation notes

In the GUI a formula LeAnTeX draws takes the cells and rows of its laid-out size at once, in the
frame that first shows it. A span LeAnTeX rejects (KaTeX rejects it with the same message) shows
its source; in the terminal, and in the GUI for an inline formula too tall for its row at 1×, a
concealed span shows a Unicode approximation (`placeholderCells` wide, one block row for display
math).

## References

* `docs/decisions/WP6-M1-display-map.md`: the display map.
* `docs/decisions/WP7-TX4-lean-math.md`: the formulas LeAnTeX lays out.
* `docs/decisions/WP7-TX8-web-math-removed.md`: LeAnTeX as the only engine.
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

/-- KaTeX's message as the hover and the block row show it: `KaTeX: ` once (KaTeX's own messages
start with `KaTeX parse error: `); IDEiL's own (a formula too large to draw,
`TexMath.tooLarge`, which starts with `IDEiL: `) as it is. -/
def mathErrorText (e : String) : String :=
  if e.startsWith "IDEiL: " then e else
  let e := (e.dropPrefix? "KaTeX parse error: ").map (·.toString) |>.getD e
  let e := (e.dropPrefix? "KaTeX: ").map (·.toString) |>.getD e
  s!"KaTeX: {e}"

/-! ### Formulas LeAnTeX lays out -/

/-- At most this many formulas are kept laid out (`texCache`); past it only the ones this frame
needs are kept. -/
def texKeep : Nat := 4096

/-- LeAnTeX draws formulas: the GUI, with pixel geometry (the terminal shows the
approximation). -/
def mathLeanOn (s : State) : Bool := s.pxGeom.isSome

/-- The formulas' em in hundredths of a point: the editor font's size × 1.21 (KaTeX's
`font-size: 1.21em`). -/
def mathEm (s : State) : Nat := (s.pxGeom.map (·.fontPt)).getD 12 * 121

/-- The backing scale, percent. -/
def mathDpi (s : State) : Nat := (s.pxGeom.map (·.dpi)).getD 100

/-- Formula `tex` as LeAnTeX lays it out: from `texCache`, else laid out now (with the measured
advances, `texAdv`, and the project's macros, `texMacros`). -/
def texLook (s : State) (tex : String) (display : Bool) : TexMath.Entry :=
  (s.texCache[TexMath.key tex display]?).getD
    (TexMath.layout tex display s.texAdv s.texMacros.defs)

/-- The layout of formula `tex` in the GUI, when LeAnTeX lays it out (a glyph its faces lack at
the advance of the font that draws it). -/
def texDrawn? (s : State) (tex : String) (display : Bool) : Option TexMath.Laid :=
  if !s.mathLeanOn then none else
  match s.texLook tex display with
  | .ok l => some l
  | .error _ => none

/-- LeAnTeX's message for formula `tex` in the GUI when it rejects the formula (KaTeX's message
for it: KaTeX rejects the same formulas). -/
def texError? (s : State) (tex : String) (display : Bool) : Option String :=
  if !s.mathLeanOn then none else
  match s.texLook tex display with
  | .error m => some m
  | .ok _ => none

/-- The em a formula is drawn at: the editor's; an inline formula taller than its row and a
quarter row above and below is scaled down to fit them. -/
def texEmFor (s : State) (l : TexMath.Laid) (display : Bool) : Nat :=
  let em := s.mathEm
  match s.pxGeom with
  | some g =>
    let band := g.cellH * 3 / 2
    let ext := l.extent em
    if display || ext ≤ band || ext == 0 then em else max 1 (em * band / ext)
  | none => em

/-- An inline formula `h` points high that would have to shrink below 70 % to fit its row (it is
fitted into the row and a quarter row above and below, `texEmFor`) on a 1× display: too small to
read there (a fraction is 6 pixels high), so the span keeps the Unicode approximation. At 2× the
shrunk formula stays readable and is drawn. -/
def mathTooTall (s : State) (sp : Ideil.Lang.MathScan.MathSpan) (h : Nat) : Bool :=
  match s.pxGeom with
  | some g => !sp.display && g.dpi < 200 && h * 100 * 14 > g.cellH * 30
  | none => false

/-- How span `sp` is drawn in the GUI: LeAnTeX's layout and the em (hundredths of a point) it is
drawn at; `none` (the approximation, or the source) for a formula LeAnTeX rejects and for an
inline formula too tall for its row at 1× (`mathTooTall`). -/
def mathShown? (s : State) (sp : Ideil.Lang.MathScan.MathSpan) : Option (TexMath.Laid × Nat) := do
  let l ← s.texDrawn? sp.tex sp.display
  if s.mathTooTall sp ((l.extent s.mathEm + 99) / 100) then none
  else some (l, s.texEmFor l sp.display)

/-- KaTeX's message for span `sp` when LeAnTeX rejects it (the span shows its source,
squiggled). -/
def mathError? (s : State) (sp : Ideil.Lang.MathScan.MathSpan) : Option String :=
  s.texError? sp.tex sp.display

/-- Cells of `cellW` (points × 100) that `w` hundredths of a point take (at least 1). -/
def cellsOfPt100 (w cellW : Nat) : Nat := max 1 ((w + cellW - 1) / max cellW 1)

/-- The most rows a formula takes: the editor's block rows of a display formula, and a formula's
rows in a pane (the Markdown preview, the infoview); a taller one is cut at them (`cutRows`), as a
wide one is cut at the pane, so a pane's rows stay bounded whatever a formula's height. -/
def mathRowsMax : Nat := 200

/-- `clip` (cells) cut to the rows `[y, y + h)`: what a formula taller than its rows is drawn
in. -/
def cutRows (clip : Option (Nat × Nat × Nat × Nat)) (y h : Nat) : Option (Nat × Nat × Nat × Nat) :=
  clip.map fun (cx, cy, cw, ch) =>
    let top := max cy y
    (cx, top, cw, min (cy + ch) (y + h) - min (min (cy + ch) (y + h)) top)

/-- The cells a concealed span takes: the width LeAnTeX laid it out at, else the Unicode
approximation's (`placeholderCells`). -/
def mathCells (s : State) (sp : Ideil.Lang.MathScan.MathSpan) : Nat :=
  if sp.display then 0 else
  match s.mathShown? sp, s.pxGeom with
  | some (l, em), some g => cellsOfPt100 (l.widthAt em) g.cellW
  | _, _ => placeholderCells sp

/-- The block rows a display span takes below its line: the height LeAnTeX laid it out at, else
one. -/
def mathBlockRows (s : State) (sp : Ideil.Lang.MathScan.MathSpan) : Nat :=
  match s.mathShown? sp, s.pxGeom with
  | some (l, em), some g => min mathRowsMax (cellsOfPt100 (l.extent em) g.cellH)
  | _, _ => 1

/-- The ops of the formula LeAnTeX draws for span `sp` (`none` when it does not draw it). -/
def mathSized? (s : State) (sp : Ideil.Lang.MathScan.MathSpan) : Option TexMath.Sized :=
  (s.mathShown? sp).map fun (l, em) => l.sizedAt em s.mathDpi

/-- The ops of formula `tex` when LeAnTeX draws it (a Markdown preview's: no span, no row fit). -/
def texSized? (s : State) (tex : String) (display : Bool) : Option TexMath.Sized :=
  (s.texDrawn? tex display).map fun l => l.sizedAt (s.texEmFor l display) s.mathDpi

/-- The cells after which formula `z` may break in a pane of cells `cellW` wide (points × 100): its
`breaks`, each in the cell it falls in (a piece ending there may reach into the next cell, which
is the end of its row). -/
def breakCells (z : TexMath.Sized) (cellW : Nat) : Array Nat :=
  z.breaks.map (· / max cellW 1)

/-- The drawing of a formula in a pane of cells (the Markdown preview, the infoview's messages):
`none` with the math preview off; else, in the GUI, the formula's key, cells, rows and the cells
after which it may break (`breakCells`) as LeAnTeX lays it out, or `failed` with LeAnTeX's message
for one it rejects; `pending` in the terminal (the caller shows the source or its
approximation). -/
def mathLook? (s : State) : Option Infoview.MathLook :=
  if !s.mathPreview then none else some fun tex display =>
    match s.pxGeom with
    | none => .pending
    | some g =>
      match s.texLook tex display with
      | .ok l =>
        let em := s.texEmFor l display
        let br := if display then #[] else breakCells (l.sizedAt em s.mathDpi) g.cellW
        .drawn (TexMath.key tex display) (cellsOfPt100 (l.widthAt em) g.cellW)
          (min mathRowsMax (cellsOfPt100 (l.extent em) g.cellH)) br
      | .error e => .failed e

/-- A fingerprint of what `mathLook?` answers: the geometry and the generation of the formulas'
layouts (`mathGen`); a pane laid out with formulas is laid out again when it changes. -/
def mathSig (s : State) : UInt64 :=
  let g := s.pxGeom.getD { winW := 0, winH := 0, cellW := 0, cellH := 0 }
  mixHash (hash s.mathGen)
    (mixHash (hash g.fontPt) (mixHash (hash g.cellW) (mixHash (hash g.cellH) (hash g.dpi))))

/-- The formula LeAnTeX laid out (`z`) drawn in the cell rectangle `x y w h`, placed by `place`
(`FormulaDraw.place`), cut at `clip`, in the editor's foreground. -/
def texDraw (s : State) (z : TexMath.Sized) (x y w h place : Nat)
    (clip : Option (Nat × Nat × Nat × Nat)) : Ideil.Term.FormulaDraw :=
  { x, y, w, h, place, clip, width := z.width, ascent := z.ascent, descent := z.descent,
    ops := z.ops, masks := z.masks, color := s.theme.editor.fg, wants := z.missing }

/-- `scr` with the formulas of one row of a pane of cells (its `math` and `mathBlock` spans,
`Markdown.LB.math`, `Infoview.messageLines`): the row on screen row `y`, its cell 0 at column `x0`,
`w` cells wide, cut at `clip`; each drawn once, by LeAnTeX over its no-break spaces. An inline
formula broken over rows draws on each row the piece between its breaks
(`TexMath.Sized.piece`; the span's `col` is the piece's first cell in the formula), flush left;
a formula wider than what the row shows of it starts at its first cell (flush left), cut at the
row's end and at `clip`. With `above` > 0 the row is that many rows above screen row `y`, out of
the pane (`mathOverAbove`): only its display formulas are drawn, from row `y` on, placed in their
whole block (`FormulaDraw.above`). -/
def mathOverRow (s : State) (scr : Ideil.Term.Screen) (spans : Array (Nat × Nat × SpanRef))
    (x0 y w : Nat) (clip : Option (Nat × Nat × Nat × Nat)) (above : Nat := 0) :
    Ideil.Term.Screen := Id.run do
  let mut scr := scr
  let cellW := (s.pxGeom.map (·.cellW)).getD 1
  for (c0, c1, ref) in spans do
    if let some key := ref.name? then
      let inl := ref.kind == "math"
      -- a row above the pane shows only the display blocks that reach into it
      if ref.isMath && c0 < w && (above == 0 || (!inl && ref.line > above)) then
        let (dx, dw) := (x0 + c0, min c1 w - c0)
        -- the block's rows, and those of them from row `y` on
        let full := if inl then 1 else max ref.line 1
        let dh := full - min full above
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
            let cl := if wide || !whole then rowClip else clip
            -- a display formula taller than its rows (`mathRowsMax`) is cut at them
            let cellH := (s.pxGeom.map (·.cellH)).getD 1
            let cl := if !inl && z.ascent + z.descent > full * cellH then cutRows cl y dh else cl
            let d := { s.texDraw z dx y dw dh place cl with above }
            scr := { scr with formulas := scr.formulas.push d }
          | none => pure ()
        | none => pure ()
  return scr

/-- `scr` with the display formulas of a pane of cells whose head row lies above its first shown
row but whose block reaches into the view: the rows `first - k` for `k` from 1 to
`mathRowsMax - 1`, not below row `lowest` (a pane's own rows start there), each by
`mathOverRow` with `above := k`, its spans `spansAt` (the pane's spans by row), the first shown
row on screen row `y` and cut at `clip`. A block's span sits on its head row only (`mathBlock`,
`line` its rows), so without this a formula vanishes once its head row scrolls out though its
lower rows are still shown. At most `mathRowsMax - 1` rows are looked at, whatever the pane's
length. -/
def mathOverAbove (s : State) (scr : Ideil.Term.Screen)
    (spansAt : Nat → Array (Nat × Nat × SpanRef)) (first lowest x0 y w : Nat)
    (clip : Option (Nat × Nat × Nat × Nat)) : Ideil.Term.Screen := Id.run do
  let mut scr := scr
  for k in [1:mathRowsMax] do
    if first < lowest + k then break
    let sp := spansAt (first - k)
    if sp.any fun (_, _, ref) => ref.isMath && ref.kind != "math" && ref.line > k then
      scr := s.mathOverRow scr sp x0 y w clip (above := k)
  return scr

/-! ### Advances of other fonts' glyphs -/

/-- The characters of the formulas of frame `scr` whose advance in the font that draws them is
still to be measured (`FormulaDraw.wants`), once each, in order of first want (a set of those seen
keeps it linear in the wants). -/
def texWants (s : State) (scr : Ideil.Term.Screen) : Array (String × Char) :=
  (scr.formulas.foldl (init := (#[], ({} : Std.HashSet (String × Char)))) fun acc d =>
    d.wants.foldl (init := acc) fun (out, seen) k =>
      if s.texAdv.contains k || seen.contains k then (out, seen)
      else (out.push k, seen.insert k)).1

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
the math preview is active and the line ends spans. A span LeAnTeX rejects shows its source; a
drawn one takes the cells of its laid-out width. `also` is revealed too (a vertical move landing in
it). With the render limit off for the editor a long line is the windowed identity
(`LineMap.identityAll`). -/
def lineMapAt (s : State) (line origin : Nat) (also : Option Ideil.Lang.MathScan.MathSpan := none) :
    LineMap :=
  let text := s.buf.getLine line
  -- the render limit turned off for this editor (`EditorDoc.renderAll`): a long line is drawn
  -- whole as the scroll reaches it, its formulas as source
  if s.cur.renderAll && Text.cutForView text then LineMap.identityAll line text origin else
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
