/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta
import Ideil.UI.App

open Verso.Genre Manual
open Verso.Genre.Manual.InlineLean
open IdeilManual

#doc (Manual) "Math Preview" =>
%%%
tag := "arch-ui-math"
htmlSplit := .never
%%%

With the math preview on (the default), the TeX in Lean comments and docstrings, in Markdown and in
Verso documents is shown as rendered math: in the GUI typeset in Lean by LeAnTeX and drawn as
glyphs, rules and filled paths (KaTeX's bitmaps from a web view for the few formulas it does not lay
out), in the terminal as a Unicode approximation. The editor was a grid in which one buffer line is
one screen row and a buffer column is a cell; rendered math breaks both, since a formula's picture
is not as wide as its source and a display formula wants rows of its own. This chapter describes how
the editor keeps the buffer as the truth and the screen a function of it: the scanner finds the
formulas, a *display map* says where buffer columns and lines land on screen, and the drawn
formulas only ever change how many cells a formula takes.

```
  MathScan (per line, cached)   the spans of the text that are TeX
        │
  LineMap per visible line      text segments, concealed spans
  ViewRows for the editor       (line, sub-row) per screen row
        │
  cells per span: ⌈laid-out width / cell width⌉ for a formula
                  LeAnTeX lays out (the GUI, at once); the
                  Unicode approximation in the terminal, or
                  until a KaTeX bitmap is drawn
        │
  GUI: prepareFrame ─▶ LeAnTeX ─▶ glyph, rule and path ops
       (the rest: mathRequests ─▶ KaTeX ─▶ mathResults)
```

# Finding the Formulas
%%%
tag := "arch-ui-math-scan"
%%%

The scanner is {api}`Ideil.Lang.MathScan` ({ref "arch-lang-math"}[Math in Comments and Markdown]):
per kind of text, which delimiters open a formula and where formulas may appear. Its results are
cached in the document beside the highlight cache and filled only by `prepareFrame`, from the first
changed line to the bottom of the screen; the Lean comment regions come from the lexer states the
highlight cache has just made valid, so there is no second lexer. With the preview off nothing is
scanned and nothing costs anything.

# The Display Map
%%%
tag := "arch-ui-math-map"
%%%

A {name}`Ideil.UI.LineMap` describes one visible line from the horizontal scroll on as
*segments* ({name}`Ideil.UI.Seg`): runs of buffer columns drawn as text, and concealed spans drawn
as some number of cells of rendered math. {name}`Ideil.UI.LineMap.toDisplay` converts a buffer
column to a cell offset and {name}`Ideil.UI.LineMap.toBuffer` a cell back to a column, with a
fraction for where in the cell a click fell; every place that converts between the two — the
cursor, a click, a drag, the pop-ups' anchors, scrolling the caret into view, the context menu —
goes through these two functions.

```lean (name := uiLineMapEx)
open Ideil.UI in
#eval
  let line := "where $a^2+b^2$ holds"
  let spans :=
    (Ideil.Lang.MathScan.scanLines .markdown #[line])[0]!
  let m := LineMap.build 0 line spans 0 (fun _ => false)
  (m.segs.size, m.toDisplay 6, m.toDisplay 15, m.toBuffer 7,
   m.cells)
```

```leanOutput uiLineMapEx
(3, 6, 11, 6, 17)
```

`$a^2+b^2$`, columns 6 to 15 of the buffer, is concealed and drawn as the five cells of its
approximation, `a²+b²`: column 15 lands at cell 11, a click in the formula lands at its start, and
the line takes 17 cells instead of 21.

Three properties make the map safe to introduce into an editor that already worked:

* *The identity map is the old layout.* A line without formulas, or every line with the preview
  off, gets one text segment, and every function on it reduces to the plain-text formulas used
  before, so the frames are byte-identical and every existing test is unaffected.
* *The scroll stays a buffer column.* The map is applied after the horizontal scroll, and a span
  the scroll cuts is shown as source.
* *Decorations stay keyed by buffer columns* ({ref "arch-ui-views-rows"}[The Editor Rows]), so
  selections, diagnostics and find matches in text segments are unchanged.

A span is *revealed* — shown as its source, which is what makes editing it possible — when the caret
is inside it, when the selection, a diagnostic or the current find match touches it, or when the
scroll cuts it ({name}`Ideil.UI.spanRevealed`). The rule is per span, not per line: the formula
being edited shows its TeX while the others on the line stay rendered. A diagnostic reveals a span
rather than underlining a picture, so the error's text stays readable and its squiggle exact.

# Display Rows
%%%
tag := "arch-ui-math-rows"
%%%

A display formula takes rows of its own *below* the line that holds it. {name}`Ideil.UI.ViewRows`
lists the editor's screen rows from the scroll line on, each a pair of a buffer line and a sub-row;
without math every row is its own line. Two simplifications keep the change small: the scroll
position stays a buffer line, and the top row is always a line's first row (a block belongs to the
line above it, and the view never scrolls into the middle of one). The rows depend only on the
spans and the setting, not on the caret, so a display block stays in place while its source is
being edited and the text never jumps vertically as the caret moves. Page Up and Page Down count
rows; the scrollbar's thumb counts lines, since counting rows would need the formulas of the whole
document.

Moving the caret up or down across a formula keeps the column the user sees: the vertical goal is
kept in display cells, and on a line where the goal falls inside a concealed span the caret lands
at the matching column of the revealed source.

# Bitmaps
%%%
tag := "arch-ui-math-bitmaps"
%%%

A formula LeAnTeX does not draw ({ref "arch-ui-math-lean"}[Math Laid Out in Lean]; all of them
with `IDEIL_MATH_ENGINE=katex`, as in the example below) is rendered by KaTeX into a bitmap that
the backend keeps under a
*key* ({name}`Ideil.UI.MathImg.key`): a hash of everything that changes the pixels — the TeX,
display or inline, the font size, the ink colour and the backing scale — so a theme change or a zoom
asks for new bitmaps (the old one is shown until the new one arrives) and the old ones age out of
the backend's cache. The state keeps only what the
layout needs, per key: on its way, ready at a size in points, or failed with KaTeX's message
({name}`Ideil.UI.MathImg`).

Before each frame the GUI shell asks {name}`Ideil.UI.State.mathRequests` for the formulas on
screen whose key is unknown, marks them pending and hands them to the renderer, never waiting for
it; the answers come back through {name}`Ideil.UI.State.mathResults` on a later frame
({ref "arch-gui-math"}[The Math Renderer]). A drawn formula then takes `⌈width / cell width⌉`
cells and a display block `⌈height / cell height⌉` rows. The arrival of a bitmap is the only
moment the layout of a line changes by itself, and only the formula's line and the rows below it
move.

```lean (name := uiMathBitmapEx)
open Ideil.Core Ideil.Term Ideil.UI in
#eval do
  let d : EditorDoc :=
    { buf := .ofString "a $x^2$ b",
      doc := { path := "a.md" }, lang := .markdown }
  let g : PxGeom := { winW := 900, winH := 600,
                      cellW := 722, cellH := 1800 }
  let s := { State.ofDoc d with
    pxGeom := some g, mathRender := true,
    mathPreview := true, mathEngine := .katex }
  let (s, reqs) := s.prepareFrame.mathRequests
  for (q : MathReq) in reqs do
    IO.println s!"render {q.tex}, display {q.display}"
  IO.println s!"cells before: {(s.lineMap 0).cells}"
  let r : MathResult :=
    { key := reqs[0]!.key, ok := true, w := 20, h := 14 }
  let s := (s.mathResults #[r]).prepareFrame
  IO.println s!"cells after: {(s.lineMap 0).cells}"
```

```leanOutput uiMathBitmapEx
render x^2, display false
cells before: 6
cells after: 7
```

Until the bitmap arrives the formula takes the two cells of `x²`; the 20-point bitmap needs three
cells of 7.22 points. A formula KaTeX rejects is shown as its source with an error squiggle while
the caret is outside it, and a hover over it shows KaTeX's message; a bitmap the backend evicted
is forgotten and asked for again when it is next on screen. A resting pointer over a rendered
formula opens a hover with its source, answered by the reducer, not the engine.

# Math Laid Out in Lean
%%%
tag := "arch-ui-math-lean"
%%%

In the GUI, {name}`Ideil.UI.State.prepareTexGroup` (a step of `prepareFrame`) lays out every
formula the next frame shows with LeAnTeX, synchronously: the editor's from the first row on
screen to the row after the text area, line by line, so that the block rows of a line's display
formulas are known before the rows below it are counted; a Markdown preview's once after each
render. A formula is laid out once per source and display mode
({name}`Ideil.UI.TexMath.layout`); its drawing operations are made once per size and backing scale
({name}`Ideil.UI.TexMath.Laid.at`) and kept beside it in the state's cache, which holds at most
{name}`Ideil.UI.State.texKeep` formulas. The work is the lines on screen, whatever the document's
length, and a new formula is drawn in the frame that shows it: no pending state, no placeholder,
no late re-layout.

LeAnTeX's display list becomes chrome operations from the formula's baseline origin, in
hundredths of a point at an em of the editor font's size × 1.21:

* a glyph of one of KaTeX's twenty fonts: a sub-point glyph in its face (KaTeX's own font files,
  given to the backend as glyph faces at start-up), at a size rounded to a quarter of a device
  pixel; mirrored material (`\reflectbox`) reflected;
* a rule (fraction bars, borders, backgrounds, dashes): a sub-point rule;
* a path (the surd of a root, stacked and stretchy delimiters, stretchy accents and arrows, braces,
  the strokes of `\cancel`): a mask filled in Lean at device pixels
  ({api}`Ideil.Core.PathFill`: SVG's path grammar and viewport rules, the non-zero fill rule,
  exact along sixteen sample lines per pixel row) in its rectangle snapped to device pixels, as a
  browser snaps an element's box, and cut by its clip; the shell fills a mask the backend does not
  hold before it draws the frame, and a bitmap operation draws the stored mask tinted, in
  operation order.

An item without a colour of its own takes the ink when the frame is placed
({name}`Ideil.UI.PxFrame.formulaOps`), so a theme change, or each step of a colour drag in the
theme designer, recolours every formula in the same frame. An inline formula sits on the row's
text baseline, kept within a quarter row above and below (scaled down to fit when taller), a
display formula at the line's indent plus two cells, centred in its rows; the origin is put on a
whole device pixel, so a mask's pixels fall on the screen's.

`IDEIL_MATH_ENGINE` chooses: `auto` (the default) draws with LeAnTeX every formula it lays out with
KaTeX's own metrics for each glyph and hands the rest to KaTeX's web view (a formula it rejects
too, where KaTeX gives the same message); `lean` draws every formula with LeAnTeX and shows its
messages; `katex` keeps the web view for all. A formula still drawn by the web view keeps showing
its previous picture while the one for a new ink colour is on its way, never its source.

# Hovers and the Infoview
%%%
tag := "arch-ui-math-panes"
%%%

With the math preview on, the GUI draws the formulas of hovers and of the infoview's messages with
the same engine switch, cache and path fill. The pixel hover ({api}`Ideil.UI.HoverFlow`) takes the
docstring's formulas out before its Markdown is parsed (as the preview does) and lays each out at
the prose's size × 1.21 as an inline box: a line is as high as the prose line or its tallest
formula, the formulas on the text's baseline; a display formula is a centred block. The infoview
({name}`Ideil.UI.Infoview.messageLines`) shows a message's inline formula over no-break cells under
a math span and a display formula as a block of rows, drawn over them like the preview's
({name}`Ideil.UI.State.mathOverRow`). A formula LeAnTeX does not draw is KaTeX's bitmap once drawn
and its source until then, or when KaTeX rejects it too. The terminal shows hovers and messages as
written.

The three panes keep their layout across frames, keyed by what it depends on and laid out again only
when that changes: the infoview's in the tab ({name}`Ideil.UI.Infoview.Lay`: the goals, the
messages, the collapsed parts, the title's fields, the width, the theme and the formulas' drawing,
{name}`Ideil.UI.State.mathSig`), the hover's in the state ({name}`Ideil.UI.PxHover.FlowKey`), the
Markdown preview's with its render (its width, its lines and the theme). Each check compares the
parts a frame does not replace by pointer first ({name}`Ideil.Core.sameOrEq`,
{name}`Ideil.Core.samePtr`), so scrolling lays nothing out and a frame costs the same whatever the
content's length; a layout that does not fit is never used, and laying out afresh gives the same
rows.

# Typing TeX
%%%
tag := "arch-ui-math-typing"
%%%

The editor's Unicode abbreviations start with a backslash, as TeX commands do. With the preview on,
a backslash typed inside a formula, or after an odd number of unescaped `$` in a comment, docstring
or Markdown text, does not start an abbreviation, so `\sum` stays TeX; elsewhere, and with the
preview off, abbreviations work as before. The test is the scanner's
({name}`Ideil.Lang.MathScan.inMathAt`), lexing the line on the fly when the frame's spans are stale.

# The Terminal and Markdown
%%%
tag := "arch-ui-math-terminal"
%%%

The terminal draws the same map with the approximation as text
({ref "arch-lang-tex"}[TeX as Unicode]), in the editor's foreground colour so that it stands out
from the comment around it, and a display block as one row of the approximation. The Markdown
preview uses the same scanner, keys and renderer: its formulas are taken out before the Markdown is
parsed, so `*`, `_` and backslashes inside TeX are not Markdown, and put back as runs of cells under
a math span over which the GUI lays the bitmap.

`IDEIL_MATH_PREVIEW=on|off` overrides the saved setting for one run without changing it,
`IDEIL_KATEX=off` turns the web view off, and `IDEIL_MATH_ENGINE=katex` with it keeps the
approximation in the GUI.

# Testing
%%%
tag := "arch-ui-math-tests"
%%%

The display map is unit-tested on its conversions, the identity property (every existing suite
runs with the preview on and off), the reveal rule and the rows; the reducer side on requests,
answers, evictions, failures and the caret's vertical moves; the GUI scripts render real formulas
and compare them with golden images; the probe `math` reports how many formulas are ready, pending,
failed and drawn. `tests/gui/math_parity.sh` draws formulas of every path kind with both engines
at 1x and 2x and compares their pixels; `LeanTests/TexBackend.lean` checks the fill, the
operations, the engines, recolouring and the cost of a frame.

# Modules
%%%
tag := "arch-ui-math-modules"
%%%

: {api}`Ideil.UI.DisplayMap`

  `LineMap`, `ViewRows` and the reveal rule.

: {api}`Ideil.UI.State.Math`

  The preview's view of the active tab: whether it applies, the revealed spans, the bitmaps, the
  line maps and rows of the editor.

: {api}`Ideil.UI.TexMath`, {api}`Ideil.Core.PathFill`, {api}`Ideil.Core.CssColor`

  LeAnTeX's display lists as drawing operations; the path fill; CSS colours.

: {api}`Ideil.UI.HoverItems`, {api}`Ideil.UI.HoverFlow`

  The pixel hover's laid-out contents, formulas included, and their cache.

: {api}`Ideil.UI.MathImg`, {api}`Ideil.UI.MathView`

  The bitmaps as the reducer sees them, the requests and answers; collecting the formulas on screen,
  applying answers, the hover over a formula.
