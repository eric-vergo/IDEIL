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

With the math preview on (the default), IDEiL shows the TeX in Lean comments and docstrings, in
Markdown and in Verso documents as rendered math:

* In the GUI, LeAnTeX typesets it in Lean, and IDEiL draws it as glyphs, rules and filled paths, in
  the frame that first shows it.
* In the terminal, IDEiL shows a Unicode approximation.

The editor was a grid in which one buffer line is one screen row, and a buffer column is a cell.
Rendered math breaks both rules. The picture of a formula is not as wide as its source, and a
display formula takes its own rows. This chapter describes how the editor keeps the buffer as the
truth and the screen as a function of it:

* The scanner finds the formulas.
* A *display map* tells where buffer columns and lines go on the screen.
* The drawn formulas only change how many cells a formula takes.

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

The scanner is {api}`Ideil.Lang.MathScan` ({ref "arch-lang-math"}[Math in Comments and Markdown]).
For each kind of text, it knows which delimiters open a formula and where formulas can occur. IDEiL
keeps its results in a cache in the document, next to the highlight cache.

Only `prepareFrame` fills them, from the first changed line to the bottom of the screen. The Lean
comment regions come from the lexer states that the highlight cache just made valid. Thus there is
no second lexer. With the preview off, IDEiL scans nothing, and the preview costs nothing.

# The Display Map
%%%
tag := "arch-ui-math-map"
%%%

A {name}`Ideil.UI.LineMap` describes one visible line from the horizontal scroll on as *segments*
({name}`Ideil.UI.Seg`). A segment is a run of buffer columns drawn as text, or a concealed span
drawn as a number of cells of rendered math. {name}`Ideil.UI.LineMap.toDisplay` converts a buffer
column to a cell offset. {name}`Ideil.UI.LineMap.toBuffer` converts a cell back to a column, with a
fraction for the position of a click in the cell.

Each place that converts between the two goes through these two functions. These places are the
cursor, a click, a drag and the anchors of the pop-ups. Others are the scroll that brings the caret
into view, and the context menu.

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

`$a^2+b^2$`, columns 6 to 15 of the buffer, is concealed, and drawn as the five cells of its
approximation, `a²+b²`. Column 15 goes to cell 11, and a click in the formula goes to its start.
The line takes 17 cells instead of 21.

Three properties make the map safe in an editor that already worked:

* *The identity map is the old layout.* A line without formulas, or each line with the preview
  off, gets one text segment. Each function on it reduces to the plain-text formulas of the old
  layout. Thus the frames are byte-identical, and no existing test changes.
* *The scroll stays a buffer column.* IDEiL applies the map after the horizontal scroll, and shows a
  span that the scroll cuts as source.
* *Decorations keep the buffer column as their key* ({ref "arch-ui-views-rows"}[The Editor Rows]).
  Thus selections, diagnostics and find matches in text segments do not change.

A span is *revealed*, that is, shown as its source, so that you can edit it. This occurs when the
caret is in it, or when the selection, a diagnostic or the current find match touches it. It also
occurs when the scroll cuts it ({name}`Ideil.UI.spanRevealed`).

The rule is for each span, not for each line. The formula that you edit shows its TeX, and the
others on the line stay rendered. A diagnostic reveals a span, and does not underline a picture.
Thus the text of the error stays readable, and its squiggle exact.

# Display Rows
%%%
tag := "arch-ui-math-rows"
%%%

A display formula takes its own rows *below* the line that holds it. {name}`Ideil.UI.ViewRows`
lists the screen rows of the editor from the scroll line on. Each row is a pair of a buffer line and
a sub-row. Without math, each row is its own line. Two simplifications keep the change small:

* The scroll position stays a buffer line.
* The top row is always the first row of a line. A block is part of the line above it, and the view
  never scrolls into the middle of a block.

The rows depend only on the spans and the setting, not on the caret. Thus a display block stays in
place while you edit its source, and the text never jumps vertically when the caret moves. Page Up
and Page Down count rows. The thumb of the scrollbar counts lines, because a count of rows needs
the formulas of the full document.

A caret move up or down across a formula keeps the column that the user sees. IDEiL keeps the
vertical goal in display cells. On a line where the goal is in a concealed span, the caret goes to
the matching column of the revealed source.

# Math Laid Out in Lean
%%%
tag := "arch-ui-math-lean"
%%%

In the GUI, {name}`Ideil.UI.State.prepareTexGroup` (a step of `prepareFrame`) lays out with
LeAnTeX, synchronously, each formula that the next frame shows:

* in the editor, from the first row on the screen to the row after the text area, line by line.
  Thus IDEiL knows the block rows of the display formulas of a line before it counts the rows below
  it.
* in a Markdown preview, one time after each render.

IDEiL lays out a formula one time for each source and display mode
({name}`Ideil.UI.TexMath.layout`). It makes its drawing operations one time for each size and
backing scale ({name}`Ideil.UI.TexMath.Laid.at`). It keeps them next to it in the cache of the
state. The cache holds at most {name}`Ideil.UI.State.texKeep` formulas.

The work is the lines on the screen, for any length of the document. IDEiL lays out a new formula
in the frame that shows it. Only the mask of a path over 65,536 pixels is filled in a background
task, and drawn from the first frame after it (below). IDEiL makes sure of the formulas of the panes
on the screen in each frame (`texEnsureRows`). It lays out the formulas of a hover into the same
cache.

A formula costs a bounded amount, for any source ({name}`Ideil.UI.TexMath.layout`). The reasons
are those of IDEiL, `IDEiL: formula too large to draw (…)` ({name}`Ideil.UI.TexMath.tooLarge`):

* IDEiL cuts each size that the formula writes to {name}`Ideil.UI.TexMath.maxSizeEm` (100 em, the
  `maxSize` of KaTeX, the `Settings.maxSize` of LeAnTeX).
* IDEiL rejects a formula in these cases:
  * a source longer than {name}`Ideil.UI.TexMath.maxSourceChars` (10,000 characters)
  * macros that expand past {name}`Ideil.UI.TexMath.maxTokens` (20,000 tokens, `Settings.maxTokens`)
  * arguments nested in each other that read past {name}`Ideil.UI.TexMath.argumentTokens`
    (1,000,000 tokens, the argument budget of LeAnTeX)
  * groups nested past {name}`Ideil.UI.TexMath.maxNesting` (1,000 levels, `Settings.maxNesting`)
  * a layout wider or higher than {name}`Ideil.UI.TexMath.maxExtentEm` (1,000 em, with the lines
    stacked as `stackExtent` stacks them)
  * a layout with more than {name}`Ideil.UI.TexMath.maxItems` (10,000) items.

  It gives the reason of IDEiL, not the error of KaTeX, because KaTeX has none of these limits.
* IDEiL cuts a display formula taller than {name Ideil.UI.State.mathRowsMax}`State.mathRowsMax`
  (200) rows there (`cutRows`). This applies in the block rows of the editor, the Markdown preview
  and the infoview ({name Ideil.UI.Infoview.Lay.refresh?}`Infoview.Lay.refresh?`;
  `Infoview.wrapItems` is a terminating definition).
* A hover draws formulas until {name Ideil.UI.PxHover.opsMax}`PxHover.opsMax` (32,768) operations
  (`formulasShown`, `withinBudget`, `Mark`). The formulas after that show their source.

IDEiL lays out each formula with the own TeX macros of the project
({name}`Ideil.UI.State.texMacros`, the `Settings.macros` of LeAnTeX). A background job
({name}`Ideil.UI.AppJob.readTexMacros`, {name}`Ideil.Project.TexMacros.load`) reads them where the
generated sites read them:

* the `tex_prelude` literals of the Lean files of a Verso blueprint
  ({name}`Ideil.Project.TexMacros.preludeChunks`)
* the TeX files of a leanblueprint folder ({name}`Ideil.Project.CodeSiteStatements.texFilesRead`).

The reader of the sites themselves ({name}`Ideil.Project.CodeSiteTex.prelude`) reads each
definition, and IDEiL changes it into a name and a body ({name}`Ideil.Project.TexMacros.macrosOf`).
The text is untrusted. The job reads only files in the project, through the bounded reader, with
caps on the files, the bytes, the definitions and each body. The job answers "unchanged" when the
stamp of the files (paths, sizes and times) is the stamp with which it was asked.

The reducer ({name}`Ideil.UI.State.texMacrosKick`) asks when the root or its trust changes, after a
save, and when the window gets the focus. It asks for one read at a time, and never for a folder in
restricted mode. The job checks this again. New definitions drop the laid-out formulas and
increase `mathGen`. Thus the panes lay out their formulas again.

A formula on the screen is either laid out ({name}`Ideil.UI.State.texDrawn?`) or rejected
({name}`Ideil.UI.State.texError?`, with the message of KaTeX). LeAnTeX rejects exactly the formulas
that KaTeX rejects. A laid-out formula takes `⌈width / cell width⌉` cells, and a display block takes
`⌈height / cell height⌉` rows ({name}`Ideil.UI.State.mathShown?`: the layout, and the em at which
it is drawn). A rejected formula shows its source, with a squiggle while the caret is outside it. A
display block shows the message on its row.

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

The first frame already knows both. `$x^2$` takes the two cells of its laid-out width, and the
formula with the missing brace keeps its nine cells of source.

A formula cut by the right edge of the editor starts at its own cells, and stops before the `»`
overflow mark. The partly shown row under the last whole row also shows its formulas. On a display
at 1×, an inline formula keeps the approximation if it must shrink below 70 % to fit its row
({name}`Ideil.UI.State.mathTooTall`). The reason is that a fraction then is six pixels high.

The display list of LeAnTeX becomes chrome operations from the baseline origin of the formula, in
hundredths of a point. The em is the size of the editor font × 1.21:

* A glyph of one of the twenty fonts of KaTeX becomes a sub-point glyph in its face. The faces are
  the own font files of KaTeX, given to the backend as glyph faces at start-up. The size is rounded
  to a quarter of a device pixel. IDEiL reflects mirrored material (`\reflectbox`). Some characters
  are not in those fonts: `‖`, `•`, a different script in `\text`, an emoji. It draws such a
  character from the font that the system selects for it, at the advance of that font (below).
* A rule (fraction bars, borders, backgrounds, dashes) becomes a sub-point rule.
* A path becomes a mask, filled in Lean at device pixels. Paths are the surd of a root, stacked and
  stretchy delimiters, stretchy accents and arrows, braces, and the strokes of `\cancel`. The fill
  ({api}`Ideil.Core.PathFill`) uses the path grammar and viewport rules of SVG and the non-zero fill
  rule. It is exact along sixteen sample lines for each pixel row. The mask is in its rectangle
  snapped to device pixels, as a browser snaps the box of an element, and cut by its clip.

The shell fills a mask that the backend does not hold before it draws the frame. A bitmap operation
draws the stored mask tinted, in operation order. The shell fills the masks that a frame draws
itself, up to `fillFramePx` pixels in all, each at most `fillSyncPx` (65,536) pixels. A background
task fills a larger mask (at most `fillTasksMax` at the same time), and IDEiL draws it from the
first frame after that.

IDEiL cuts a mask over {name}`Ideil.UI.TexMath.maskClipPx` pixels to the part shown
({name}`Ideil.UI.TexMath.fitShown`). {name Ideil.UI.PxFrame.formulaOps}`PxFrame.formulaOps` calls
it, and also returns the masks. `Render.frame` tells when IDEiL wants a different frame because
masks are not filled yet.

An item without its own color takes the ink when the frame is placed
({name}`Ideil.UI.PxFrame.formulaOps`). Thus a theme change, or each step of a color drag in the
theme designer, changes the color of each formula in the same frame.

An inline formula is on the text baseline of the row. It stays in a quarter row above and below, and
is scaled down to fit when it is taller. A display formula is at the indent of the line plus two
cells, centered in its rows. IDEiL puts the origin on a whole device pixel. Thus the pixels of a
mask fall on the pixels of the screen.

KaTeX has metrics only for its own fonts. A browser lays out a character that they do not have at
the advance of the fallback font that draws it. IDEiL does the same
({name}`Ideil.UI.TexMath.Advances`):

1. IDEiL first lays out a formula with the characters whose advance is still unknown.
2. The frame lists them ({name}`Ideil.UI.State.texWants`).
3. The GUI shell measures each one one time in the font that draws it
   ({name IdeilGui.Backend.glyphAdvance}`Backend.glyphAdvance`, in hundred-thousandths of an em).
4. {name}`Ideil.UI.State.texMeasured` lays out those formulas again before the frame is drawn.

IDEiL keeps the measured advances for the run. The terminal never uses them.

# Hovers and the Infoview
%%%
tag := "arch-ui-math-panes"
%%%

With the math preview on, the GUI draws the formulas of hovers and of the messages of the infoview.
It uses the same layout, cache and path fill:

* The pixel hover ({api}`Ideil.UI.HoverFlow`) takes the formulas of the docstring out before it
  parses its Markdown, as the preview does. It lays out each formula at the size of the prose × 1.21
  as an inline box. A line is as high as the prose line or as its tallest formula, and the formulas
  are on the baseline of the text. A display formula is a centered block.
* The infoview ({name}`Ideil.UI.Infoview.messageLines`) shows the inline formula of a message over
  no-break cells under a math span. It shows a display formula as a block of rows, drawn over them
  like those of the preview ({name}`Ideil.UI.State.mathOverRow`).

A pane asks how each formula is drawn through {name}`Ideil.UI.State.mathLook?`. The answer is an
{name}`Ideil.UI.Infoview.MathAns`:

* drawn, with its cells, its rows, and the cells after which an inline formula can break
* failed, with the message of KaTeX
* pending. Only the terminal answers this, and it shows the approximation.

A failed formula shows its source, with the delimiters, in the error color and underlined
({name}`Ideil.UI.Infoview.mathFailStyle`). The terminal shows hovers and messages as written.

An inline formula wider than its pane breaks between its parts, after a relation or a binary
operator at its top level. A browser breaks the output of KaTeX in the same way. The line wrapping
keeps the cells of one part together, and IDEiL draws each part from its own first cell. IDEiL draws
a display formula wider than the pane one time, flush left, and cuts it at the edge of the pane.

The span of a display formula is only on its head row. Assume that that row is scrolled above the
first row that a pane shows, while the lower rows of the formula are still in view. Then the preview
and the infoview draw it from there.

{name}`Ideil.UI.State.mathOverAbove` looks back at most {name}`Ideil.UI.State.mathRowsMax` rows for
such a head. IDEiL puts the formula in its full block ({name}`Ideil.Term.FormulaDraw.above`, the
rows above the first shown row, which {name}`Ideil.UI.PxFrame.formulaOrigin` obeys) and cuts it at
the pane. Thus a block scrolls out row by row, and a formula taller than the view keeps the pane
drawn. The smoke flow `math_scrolled` ({file}`tests/gui/math_scrolled_mouse.txt` on
{file}`tests/fixtures/math/Scrolled.md`) checks the ink in the column of the formula after zero to
three wheel notches.

The three panes keep their layout across frames. Its key is what it depends on, and IDEiL lays it
out again only when that changes:

* the infoview, in the tab ({name}`Ideil.UI.Infoview.Lay`). The key holds the goals, the messages,
  the collapsed parts and the fields of the title. It also holds the width, the theme and the
  drawing of the formulas ({name}`Ideil.UI.State.mathSig`)
* the hover, in the state ({name}`Ideil.UI.PxHover.FlowKey`)
* the Markdown preview, with its render: its width, its lines and the theme.

Each check compares the parts that a frame does not replace by pointer first
({name}`Ideil.Core.sameOrEq`, {name}`Ideil.Core.samePtr`). Thus a scroll lays out nothing, and a
frame costs the same for any length of the content. IDEiL never uses a layout that does not fit,
and a new layout gives the same rows.

# Typing TeX
%%%
tag := "arch-ui-math-typing"
%%%

The Unicode abbreviations of the editor start with a backslash, as TeX commands do. With the preview
on, a backslash typed in a formula does not start an abbreviation. The same is true after an odd
number of unescaped `$` in a comment, docstring or Markdown text.

Thus `\sum` stays TeX. In other places, and with the preview off, abbreviations work as usual. The
test is the test of the scanner ({name}`Ideil.Lang.MathScan.inMathAt`). It lexes the line
immediately when the spans of the frame are stale.

# The Terminal and Markdown
%%%
tag := "arch-ui-math-terminal"
%%%

The terminal draws the same map with the approximation as text
({ref "arch-lang-tex"}[TeX as Unicode]). It uses the foreground color of the editor, so that the
approximation stands out from the comment around it. It shows a display block as one row of the
approximation.

The Markdown preview uses the same scanner, keys and layout. It takes its formulas out before it
parses the Markdown. Thus `*`, `_` and backslashes in TeX are not Markdown. It puts them back as
runs of cells under a math span, over which the GUI draws the formula.

`IDEIL_MATH_PREVIEW=on|off` overrides the saved setting for one run, without a change to it.

# Testing
%%%
tag := "arch-ui-math-tests"
%%%

These tests cover the math preview:

* Unit tests of the display map: its conversions, the identity property, the reveal rule and the
  rows. For the identity property, each existing suite runs with the preview on and off.
* Tests of the reducer side, on laid-out and rejected formulas and on the vertical moves of the
  caret.
* The GUI scripts render real formulas and compare them with golden images. The probe `math` prints
  `ready R failed F drawn D`: the formulas laid out and rejected, and those drawn in the frame.
* {file}`tests/gui/math_parity.sh` draws formulas of each path kind at 1x and 2x. It compares their
  pixels with stored shots of KaTeX in a browser ({file}`tests/fixtures/math/katex-ref/`). New
  references need KaTeX 0.19.1 in a browser, so `--regen` refuses. The script refuses an output
  folder that it did not make. It marks its own folder with `.math-parity-out`.
* {file}`LeanTests/TexBackend.lean` checks the fill, the operations, the color change and the cost
  of a frame.
* {file}`LeanTests/MathEdges.lean` checks the wide formulas in the panes, the rejected formulas,
  the fallback advances and the operation store. `IDEIL_MATH_EDGES_ONLY=1` runs only this suite.
* {file}`LeanTests/TexMacros.lean` checks the reader of project macros and the reducer side: a
  fixture project, links out of it, a FIFO, a changed file, restricted mode. The fuzz target
  `tex-macros` tests the reader on any text. The smoke flow `tex_macros` draws the formulas of a
  project in a window, and checks that a macro added and saved takes effect.
* {file}`LeanTests/MathCost.lean` (`IDEIL_MATH_COST_ONLY=1`) checks that a formula costs a bounded
  amount in the editor, the preview, a hover and the infoview. It also checks that a formula too
  large to draw shows its source with the reason.
* The smoke flow `math_masks` fills masks in a real window.

# Modules
%%%
tag := "arch-ui-math-modules"
%%%

: {api}`Ideil.UI.DisplayMap`

  `LineMap`, `ViewRows` and the reveal rule.

: {api}`Ideil.UI.State.Math`

  The view of the preview on the active tab. This is if it applies, the revealed spans, the laid-out
  formulas, and the line maps and rows of the editor.

: {api}`Ideil.UI.TexMath`, {api}`Ideil.Core.PathFill`, {api}`Ideil.Core.CssColor`

  The display lists of LeAnTeX as drawing operations. The path fill. CSS colors.

: {api}`Ideil.Project.TexMacros`, {api}`Ideil.UI.RunTexMacros`

  The own TeX macros of a project: the reader and the reducer side.

: {api}`Ideil.UI.HoverItems`, {api}`Ideil.UI.HoverFlow`

  The laid-out contents of the pixel hover, formulas included, and their cache.

: {api}`Ideil.UI.MathView`

  The formula under a cell and its hover, and the rectangles of the drawn formulas (the `math:<i>`
  targets of the scripted GUI). Also the counts of the `math` probe.
