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
the display map (`lineMap`, `viewRows`, `editorCellOff?`, `mathBlockAt?`, `displaySpan?`) that
turns buffer lines into screen rows when display math takes rows of its own.

## Implementation notes

Without bitmaps (the terminal, or the GUI before KaTeX answered) a concealed span shows a Unicode
approximation (`placeholderCells` wide, one block row for display math); a span with a bitmap
takes the bitmap's cells and rows; a span KaTeX failed on shows its source.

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

/-- What is known of span `sp`'s bitmap (`none`: nothing asked yet, or no bitmaps). -/
def mathImg? (s : State) (sp : Ideil.Lang.MathScan.MathSpan) : Option MathImg :=
  if !s.mathBitmaps then none else s.mathImgs[s.mathKeyOf sp.tex sp.display]?

/-- An inline bitmap `h` points high that would have to shrink below 70 % to fit its row (the
renderer fits an inline formula into the row and a quarter row above and below) on a 1× display:
too small to read there (a fraction is 6 pixels high), so the span keeps the Unicode
approximation. At 2× the shrunk bitmap stays readable and is drawn. -/
def mathTooTall (s : State) (sp : Ideil.Lang.MathScan.MathSpan) (h : Nat) : Bool :=
  match s.pxGeom with
  | some g => !sp.display && g.dpi < 200 && h * 100 * 14 > g.cellH * 30
  | none => false

/-- The key of span `sp` when its bitmap is drawn. -/
def mathReadyKey? (s : State) (sp : Ideil.Lang.MathScan.MathSpan) : Option String :=
  match s.mathImg? sp with
  | some (.ready _ h) => if s.mathTooTall sp h then none else some (s.mathKeyOf sp.tex sp.display)
  | _ => none

/-- KaTeX's message for span `sp` when it failed (the span shows its source, squiggled). -/
def mathError? (s : State) (sp : Ideil.Lang.MathScan.MathSpan) : Option String :=
  match s.mathImg? sp with
  | some (.failed e) => if e.isEmpty then none else some e
  | _ => none

/-- KaTeX's message as the hover and the block row show it: `KaTeX: ` once (KaTeX's own messages
start with `KaTeX parse error: `). -/
def mathErrorText (e : String) : String :=
  let e := (e.dropPrefix? "KaTeX parse error: ").map (·.toString) |>.getD e
  let e := (e.dropPrefix? "KaTeX: ").map (·.toString) |>.getD e
  s!"KaTeX: {e}"

/-- The cells a concealed span takes: its bitmap's width once drawn, else the Unicode
approximation's (`placeholderCells`). -/
def mathCells (s : State) (sp : Ideil.Lang.MathScan.MathSpan) : Nat :=
  if sp.display then 0 else
  match s.mathImg?  sp, s.pxGeom with
  | some (.ready w h), some g =>
    if s.mathTooTall sp h then placeholderCells sp else MathImg.cellsFor w g.cellW
  | _, _ => placeholderCells sp

/-- The block rows a display span takes below its line: its bitmap's height once drawn, else one. -/
def mathBlockRows (s : State) (sp : Ideil.Lang.MathScan.MathSpan) : Nat :=
  match s.mathImg? sp, s.pxGeom with
  | some (.ready _ h), some g => MathImg.rowsFor h g.cellH
  | _, _ => 1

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
