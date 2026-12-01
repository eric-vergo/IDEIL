/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta
import IdeilGui.Backend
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
glyphs, rules and filled paths, in the frame that first shows them; in the terminal as a Unicode
approximation. The editor was a grid in which one buffer line is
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
  cells per span: ⌈laid-out width / cell width⌉ in the GUI;
                  the source for a formula LeAnTeX rejects;
                  the Unicode approximation in the terminal
        │
  GUI: prepareFrame ─▶ LeAnTeX (texCache) ─▶ Screen.formulas
       ─▶ PxFrame: glyph, rule and path ops in the ink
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
length, and a new formula is laid out in the frame that shows it; only a path's mask over 65,536
pixels is filled in a background task and drawn from the first frame after (below). The panes'
formulas on screen are made sure of every frame (`texEnsureRows`), and a hover's formulas are laid
out into the same cache.

Looking at a formula costs a bounded amount, whatever its source holds
({name}`Ideil.UI.TexMath.layout`; the reasons are IDEiL's, `IDEiL: formula too large to draw (…)`,
{name}`Ideil.UI.TexMath.tooLarge`): every size the formula writes is cut to
{name}`Ideil.UI.TexMath.maxSizeEm` (100 em, KaTeX's `maxSize`, LeAnTeX's `Settings.maxSize`); a
source
longer than {name}`Ideil.UI.TexMath.maxSourceChars` (10,000 characters) or macros expanding past
{name}`Ideil.UI.TexMath.maxTokens` (20,000 tokens, `Settings.maxTokens`), arguments nested in
each other read past {name}`Ideil.UI.TexMath.argumentTokens` (1,000,000 tokens, LeAnTeX's argument
budget) or groups nested past {name}`Ideil.UI.TexMath.maxNesting` (1,000 levels,
`Settings.maxNesting`) is rejected, with IDEiL's reason rather than as KaTeX's error, since KaTeX
has none of these limits; so is a layout
wider or higher than {name}`Ideil.UI.TexMath.maxExtentEm` (1,000 em, the lines stacked as
`stackExtent` stacks them) or with more than {name}`Ideil.UI.TexMath.maxItems` (10,000) items. A
display formula taller than {name Ideil.UI.State.mathRowsMax}`State.mathRowsMax` (200) rows is cut
there (`cutRows`) in the editor's
block rows, the Markdown preview and the infoview
({name Ideil.UI.Infoview.Lay.refresh?}`Infoview.Lay.refresh?`; `Infoview.wrapItems` is
a terminating definition). A hover draws formulas until
{name Ideil.UI.PxHover.opsMax}`PxHover.opsMax` (32,768) operations
(`formulasShown`, `withinBudget`, `Mark`); the formulas after that show their source.

Every formula is laid out with the project's own TeX macros
({name}`Ideil.UI.State.texMacros`, LeAnTeX's `Settings.macros`). A background job
({name}`Ideil.UI.AppJob.readTexMacros`, {name}`Ideil.Project.TexMacros.load`) reads them where the
generated sites read them: the `tex_prelude` literals of a Verso blueprint's Lean files
({name}`Ideil.Project.TexMacros.preludeChunks`) and a leanblueprint folder's TeX files
({name}`Ideil.Project.CodeSiteStatements.texFilesRead`), each definition read by the sites' own
reader ({name}`Ideil.Project.CodeSiteTex.prelude`) and turned into a name and a body
({name}`Ideil.Project.TexMacros.macrosOf`). The text is untrusted: only files inside the project,
through the bounded reader, with caps on the files, the bytes, the definitions and each body; the
job answers "unchanged" when the files' stamp (paths, sizes and times) is the one it was asked with.
The reducer ({name}`Ideil.UI.State.texMacrosKick`) asks when the root or its trust changes, after a
save and when the window gains the focus, one read at a time, and never for a folder in restricted
mode (the job checks again); new definitions drop the laid-out formulas and bump `mathGen`, so the
panes lay theirs out again.

A formula on screen is either laid out ({name}`Ideil.UI.State.texDrawn?`) or rejected
({name}`Ideil.UI.State.texError?`, with KaTeX's message: LeAnTeX rejects exactly the formulas
KaTeX rejects). A laid-out formula takes `⌈width / cell width⌉` cells and a display block
`⌈height / cell height⌉` rows ({name}`Ideil.UI.State.mathShown?`, the layout and the em it is
drawn at); a rejected one shows its source, squiggled while the caret is outside it, and a display
block shows the message on its row.

```lean (name := uiMathFirstEx)
open Ideil.Core Ideil.Term Ideil.UI in
#eval do
  let d : EditorDoc :=
    { buf := .ofString "a $x^2$ b $\\frac{1$",
      doc := { path := "a.md" }, lang := .markdown }
  let g : PxGeom := { winW := 900, winH := 600,
                      cellW := 722, cellH := 1800 }
  let s := { State.ofDoc d with
    pxGeom := some g, mathPreview := true }.prepareFrame
  IO.println s!"cells: {(s.lineMap 0).cells}"
  IO.println s!"laid out, rejected: {s.mathCounts}"
```

```leanOutput uiMathFirstEx
cells: 16
laid out, rejected: (1, 1)
```

The first frame already knows both: `$x^2$` takes the two cells of its laid-out width, and the
formula with the missing brace keeps its nine cells of source.

A formula cut by the right edge of the editor starts at its own cells and stops before the `»`
overflow mark; the partly shown row under the last whole row shows its formulas too. On a display
at 1×, an inline formula that would have to shrink below 70 % to fit its row
({name}`Ideil.UI.State.mathTooTall`) keeps the approximation, since a fraction would be six pixels
high.

LeAnTeX's display list becomes chrome operations from the formula's baseline origin, in
hundredths of a point at an em of the editor font's size × 1.21:

* a glyph of one of KaTeX's twenty fonts: a sub-point glyph in its face (KaTeX's own font files,
  given to the backend as glyph faces at start-up), at a size rounded to a quarter of a device
  pixel; mirrored material (`\reflectbox`) reflected; a character those fonts lack (`‖`, `•`,
  another script inside `\text`, an emoji) is drawn from the font the system picks for it, at that
  font's advance (below);
* a rule (fraction bars, borders, backgrounds, dashes): a sub-point rule;
* a path (the surd of a root, stacked and stretchy delimiters, stretchy accents and arrows, braces,
  the strokes of `\cancel`): a mask filled in Lean at device pixels
  ({api}`Ideil.Core.PathFill`: SVG's path grammar and viewport rules, the non-zero fill rule,
  exact along sixteen sample lines per pixel row) in its rectangle snapped to device pixels, as a
  browser snaps an element's box, and cut by its clip; the shell fills a mask the backend does not
  hold before it draws the frame, and a bitmap operation draws the stored mask tinted, in
  operation order. The shell fills the masks a frame draws itself up to `fillFramePx` pixels in
  all, each at most `fillSyncPx` (65,536) pixels; a larger one is filled by a background task (at
  most `fillTasksMax` at once) and drawn from the first frame after it; a mask over
  {name}`Ideil.UI.TexMath.maskClipPx` pixels is cut to the part shown
  ({name}`Ideil.UI.TexMath.fitShown`, called from
  {name Ideil.UI.PxFrame.formulaOps}`PxFrame.formulaOps`, which returns the masks
  too), and `Render.frame` says when another frame is wanted because masks are not filled yet.

An item without a colour of its own takes the ink when the frame is placed
({name}`Ideil.UI.PxFrame.formulaOps`), so a theme change, or each step of a colour drag in the
theme designer, recolours every formula in the same frame. An inline formula sits on the row's
text baseline, kept within a quarter row above and below (scaled down to fit when taller), a
display formula at the line's indent plus two cells, centred in its rows; the origin is put on a
whole device pixel, so a mask's pixels fall on the screen's.

KaTeX has metrics only for its own fonts. A browser lays a character they lack out at the advance
of the fallback font that draws it, and IDEiL does the same
({name}`Ideil.UI.TexMath.Advances`): a formula is first laid out with the characters whose advance
is still unknown, the frame lists them ({name}`Ideil.UI.State.texWants`), the GUI shell measures
each once in the font that draws it ({name IdeilGui.Backend.glyphAdvance}`Backend.glyphAdvance`, in
hundred-thousandths of an em) and
{name}`Ideil.UI.State.texMeasured` lays those formulas out again before the frame is drawn. The
measured advances are kept for the run; the terminal never needs them.

# Hovers and the Infoview
%%%
tag := "arch-ui-math-panes"
%%%

With the math preview on, the GUI draws the formulas of hovers and of the infoview's messages with
the same layout, cache and path fill. The pixel hover ({api}`Ideil.UI.HoverFlow`) takes the
docstring's formulas out before its Markdown is parsed (as the preview does) and lays each out at
the prose's size × 1.21 as an inline box: a line is as high as the prose line or its tallest
formula, the formulas on the text's baseline; a display formula is a centred block. The infoview
({name}`Ideil.UI.Infoview.messageLines`) shows a message's inline formula over no-break cells under
a math span and a display formula as a block of rows, drawn over them like the preview's
({name}`Ideil.UI.State.mathOverRow`). A pane asks how each formula is drawn through
{name}`Ideil.UI.State.mathLook?`, which answers with an {name}`Ideil.UI.Infoview.MathAns`: drawn,
with its cells, its rows and the cells after which an inline formula may break; failed, with
KaTeX's message; or pending, which only the terminal answers (it shows the approximation). A
failed formula shows its source, delimiters included, in the error colour and underlined
({name}`Ideil.UI.Infoview.mathFailStyle`). The terminal shows hovers and messages as written.

An inline formula wider than its pane breaks between its parts, after a relation or a binary
operator at its top level, as a browser breaks KaTeX's output: the line wrapping keeps the cells of
one piece together, and each piece is drawn from its own first cell. A display formula wider than
the pane is drawn once, flush left, and cut at the pane's edge.

A display formula's span sits on its head row only. When that row is scrolled above the first row
a pane shows while the formula's lower rows are still in view, the preview and the infoview draw it
from there: {name}`Ideil.UI.State.mathOverAbove` looks back at most
{name}`Ideil.UI.State.mathRowsMax` rows for such a head, and the formula is placed in its whole
block ({name}`Ideil.Term.FormulaDraw.above`, the rows above the first shown one, honoured by
{name}`Ideil.UI.PxFrame.formulaOrigin`) and cut at the pane, so a block scrolls out row by row and
a formula taller than the view keeps the pane drawn. The smoke flow `math_scrolled`
({file}`tests/gui/math_scrolled_mouse.txt` on {file}`tests/fixtures/math/Scrolled.md`) checks the
ink in the
formula's column after zero to three wheel notches.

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
preview uses the same scanner, keys and layout: its formulas are taken out before the Markdown is
parsed, so `*`, `_` and backslashes inside TeX are not Markdown, and put back as runs of cells under
a math span over which the GUI draws the formula.

`IDEIL_MATH_PREVIEW=on|off` overrides the saved setting for one run without changing it.

# Testing
%%%
tag := "arch-ui-math-tests"
%%%

The display map is unit-tested on its conversions, the identity property (every existing suite
runs with the preview on and off), the reveal rule and the rows; the reducer side on laid-out and
rejected formulas and the caret's vertical moves; the GUI scripts render real formulas and compare
them with golden images; the probe `math` prints `ready R failed F drawn D` (the formulas laid out
and rejected, and the ones drawn in the frame). {file}`tests/gui/math_parity.sh` draws formulas of
every
path kind at 1x and 2x and compares their pixels with stored shots of KaTeX in a browser
({file}`tests/fixtures/math/katex-ref/`; new references need KaTeX 0.19.1 in a browser, so `--regen`
refuses); {file}`LeanTests/TexBackend.lean` checks the fill, the operations, recolouring and the
cost of
a frame, and {file}`LeanTests/MathEdges.lean` the wide formulas in the panes, the rejected ones, the
fallback advances and the operation store (`IDEIL_MATH_EDGES_ONLY=1` runs only it).
{file}`LeanTests/TexMacros.lean` checks the project-macro reader and the reducer side (a fixture
project, links out of it, a FIFO, a changed file, restricted mode), the fuzz target `tex-macros`
the reader on any text, and the smoke flow `tex_macros` a project's formulas drawn in a window and
a macro added and saved taking effect.
{file}`LeanTests/MathCost.lean` (`IDEIL_MATH_COST_ONLY=1`) checks that a formula costs a bounded
amount
in the editor, the preview, a hover and the infoview and that one too large to draw shows its
source with the reason, and the smoke flow `math_masks` fills masks in a real window.
{file}`tests/gui/math_parity.sh` refuses an output folder it did not make (it marks its own with
`.math-parity-out`).

# Modules
%%%
tag := "arch-ui-math-modules"
%%%

: {api}`Ideil.UI.DisplayMap`

  `LineMap`, `ViewRows` and the reveal rule.

: {api}`Ideil.UI.State.Math`

  The preview's view of the active tab: whether it applies, the revealed spans, the laid-out
  formulas, the line maps and rows of the editor.

: {api}`Ideil.UI.TexMath`, {api}`Ideil.Core.PathFill`, {api}`Ideil.Core.CssColor`

  LeAnTeX's display lists as drawing operations; the path fill; CSS colours.

: {api}`Ideil.Project.TexMacros`, {api}`Ideil.UI.RunTexMacros`

  A project's own TeX macros: the reader and the reducer side.

: {api}`Ideil.UI.HoverItems`, {api}`Ideil.UI.HoverFlow`

  The pixel hover's laid-out contents, formulas included, and their cache.

: {api}`Ideil.UI.MathView`

  The formula under a cell and its hover, the drawn formulas' rectangles (the scripted GUI's
  `math:<i>` targets) and the counts of the `math` probe.
