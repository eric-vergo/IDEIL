/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta
import Ideil.UI.App
import Ideil.UI.PxFrame
import Ideil.UI.EngineWorkers

open Verso.Genre Manual
open Verso.Genre.Manual.InlineLean
open IdeilManual

#doc (Manual) "Layout and Cell Views" =>
%%%
tag := "arch-ui-views"
htmlSplit := .never
%%%

A frame is a pure function of the state. First the *layout* says where every pane goes, in cells;
then `prepareFrame` brings the caches a frame needs up to date; then the *views* draw the state
into a {name}`Ideil.Term.Screen` ({ref "arch-term-screen"}[The Screen]). The terminal shows that
grid as it is. The GUI shows the same grid, composed with its pixel chrome
({ref "arch-ui-chrome"}[Pixel Chrome and Hit Testing]), so everything in this chapter is drawn by
both front ends.

# The Layout
%%%
tag := "arch-ui-views-layout"
%%%

In the terminal the layout is computed in cells. {name}`Ideil.UI.Layout.compute` is geometry and
nothing else: from the layout preferences
({name}`Ideil.UI.LayoutPrefs`: which panes are shown and how wide, the panel's height, the command
bar, the chrome switches), the window size, the number of open documents and the build panel, it
computes a {name}`Ideil.UI.Layout`, one {name}`Ideil.UI.Rect` per pane:

```
| command bar (GUI, or IDEIL_COMMAND_BAR)                      |
| side | tab bar (with 2+ documents)                | infoview |
| bar  | breadcrumbs                                |          |
|      | gutter | text …                            |          |
|      |-- panel (tabs, then the active tab's body) ----------|
|      | find bar (when open)                                  |
| message line                                                 |
| status bar                                                   |
```

{name}`Ideil.UI.layout` feeds it the state, and every view, every mouse rule and every
scroll computation reads the same rectangles, so a pane is never drawn in one place and hit in
another. The panes are sized by the GUI's split views, in cells
({ref "arch-ui-views-splitview"}[The Split View]): the row of side bar, editor and infoview
({name}`Ideil.UI.Layout.cellRow`: the editor High, the infoview Low with at least 20 columns, so
the infoview gives way before the editor goes under 30), the editor groups
({name}`Ideil.UI.Layout.cellGroups`: proportional, each group at least 30 columns) and the column
of editor and panel ({name}`Ideil.UI.Layout.cellColumn`: the panel gives way before the editor
goes under three rows). What a terminal cannot do is clip a pane at its edge, as the GUI's window
clips the panes that overflow it, so the terminal first decides which panes it shows: the panel
not below twelve rows, the side bar not below a hundred columns nor where it would narrow the
editor or the infoview, the infoview not where it no longer fits beside a usable editor, the split
not below 80 editor columns; a window below the minimum shows one line saying so. The terminal
tests pin the geometry of a plain 80 × 24 terminal: the text at column 6, 74 wide and 22 high, the
message line on row 22 and the status bar on row 23.

```lean (name := uiLayoutEx)
open Ideil.UI in
#eval do
  let p : LayoutPrefs :=
    { sidebar := true, infoview := true }
  for cols in [160, 99, 80] do
    let l := Layout.compute p cols 30 1 {}
    let (a, b, c) := (l.sidebar.w, l.text.w, l.infoview.w)
    IO.println s!"{cols}: side {a}, text {b}, infoview {c}"
```

```leanOutput uiLayoutEx
160: side 28, text 86, infoview 40
99: side 0, text 53, infoview 40
80: side 0, text 34, infoview 40
```

{name}`Ideil.UI.Layout.hit` answers the other question, which region a cell belongs to — the text,
the gutter, a border, a tab, a panel row — and is where the reducer's mouse rules start. In the GUI
a border's hit takes one more cell on each side, since a one-cell border is hard to grab with a
pointer. With pixel chrome the same {name}`Ideil.UI.Layout` is produced the other way round: the
panes are laid out in points and the cells are derived from them
({ref "arch-ui-views-points"}[The Point Layout]).

# The Split View
%%%
tag := "arch-ui-views-splitview"
%%%

{name}`Ideil.UI.SplitView` is VS Code's layout of a row or a column of panes, ported from Code-OSS's
`splitview.ts` (MIT; the module's references and {file}`docs/THIRD-PARTY.md` name the files and the
commit). Each view has a minimum, an optional maximum, a priority and a snap flag. When the
container changes size ({name}`Ideil.UI.SplitView.layout`), the change goes to the High views
first and to the Low views last, each clamped to its limits, so in the workbench row (activity
bar fixed, side bar Low with 170 points and snap, editor High with 220, infoview Low with 170) a
window resize moves only the editor's right edge until the editor is at its minimum. A
proportional split view (the editor groups) keeps each view's saved share instead, so a split's
ratio survives any window size; the shares of views that are all zero in size are an even split
({name Ideil.UI.SplitView.proportionalOf}`SplitView.proportionalOf`), so the layout does not depend
on the order it was reached in. A
dragged sash ({name}`Ideil.UI.SplitView.dragTo`) moves the views
on both sides of it, and dragging a snap view more than half its minimum below that minimum hides
it with its size remembered, and dragging back shows it at the size it had. As in Code-OSS, a
container smaller than the views' minimums is overflowed, not fitted by hiding views: the GUI's
window clips the overflow at its edge, and the terminal, which cannot, chooses its panes before the
layout ({ref "arch-ui-views-layout"}[The Layout]). The unit is
the caller's: points in the GUI, cells in the terminal.

```lean (name := uiSplitEx)
open Ideil.UI SplitView in
#eval do
  let row := SplitView.ofViews
    [(Part.activityBar 48, 48), (Part.sideBar, 196),
     (Part.editorW, 1256)] 1500
  for w in [1500, 900, 460, 400] do
    IO.println s!"{w}: {(row.layout w).sizes}"
```

```leanOutput uiSplitEx
1500: [48, 196, 1256]
900: [48, 196, 656]
460: [48, 192, 220]
400: [48, 170, 220]
```

The module is written for proof: folds over lists and structural recursion, natural-number sizes,
exact proportions. Its tests check, over generated split views, the properties a proof would
state: every view within its limits, the sizes summing to the container whenever the limits
allow, a resize that changes only the High view while it stays within its limits, a layout to
another size and back that returns the first sizes when nothing was clamped, and a proportional
layout that depends only on the saved proportions.

# The Point Layout
%%%
tag := "arch-ui-views-points"
%%%

With pixel chrome {name}`Ideil.UI.layout` does not start from a cell grid. It lays the window out
in points with three split views ({api}`Ideil.UI.Layout.Points`), as VS Code's workbench does:

: The root row

  The activity bar (fixed), the side bar (Low, at least 170 points, snap), a gap, the editor part
  (High, at least its groups' minimum), the infoview (Low, at least 170 points) and the window's
  margin. A window resize therefore goes to the editor part alone while every group is wider than
  220 points, so the editor's left edge and its text do not move; then the side bar gives way,
  then the infoview. Below the sum of the minimums the views overflow the window and are cut off
  at its right edge. Nothing is hidden by a resize.

: The editor groups

  A proportional split view inside the editor part: two groups keep the ratio they were given,
  each at least 220 points wide.

: The editor column

  The editor card (High, at least 70 points high), a gap and the panel card (at least 77 points),
  between the cards' top edge, under the title row and the trust banner, and their bottom edge.

```lean (name := uiPointsEx)
open Ideil.UI Layout.Points in
#eval do
  for w in [1500, 800, 700, 600] do
    let pn := panes
      { winW := w, top := 32, bottom := 868, side := 300,
        sideShown := true, split := .even }
    let (a, b, c) := (pn.side, pn.left, pn.right)
    IO.println s!"{w}: side {a}, groups {b} + {c}"
```

```leanOutput uiPointsEx
1500: side 300, groups 571 + 571
800: side 300, groups 221 + 221
700: side 202, groups 220 + 220
600: side 170, groups 220 + 220
```

The cells follow ({name}`Ideil.UI.Layout.Points.cells`): each pane gets the columns that fit in
its points, the editor the rows that fit in its card under the tab strip and the breadcrumbs, the
panel the rows under its header; what is left over, less than one cell, is the part of the next
row a pane that scrolls by points shows there ({ref "arch-ui-pane-scroll"}[Pixel Scrolling in the
Panes and Lists]), and a padding in the others. A sash drag is measured from the point where the
pointer was pressed ({name}`Ideil.UI.State.sashDragTo`, VS Code's sash), and the panel's automatic
height is a third of the window ({name}`Ideil.UI.State.pointInput`). The reducer's grid is the sum
of the panes' cells, so it is a result of the layout, and the state's `cols` and `rows` only cache
it. {name}`Ideil.UI.Layout.compose` then places the cards at the panes' points
({ref "arch-ui-chrome-layout"}[Units and the Composed Layout]).

The split views are not kept in the state. Each layout rebuilds them from the panes' sizes in
points (the layout preferences) and the window's size, which gives what VS Code's long-lived split
views give, because a change of size goes to the editor part first and that part has no maximum,
so it always holds what the others leave. For that, the sizes a layout gives become the panes'
sizes once a frame ({name}`Ideil.UI.State.syncPanePts`): a side bar that gave way to a narrow
window keeps that width when the window grows again, as in VS Code. A rebuilt split view that
already fills the window, with every view inside its limits, is used as it stands
({name}`Ideil.UI.SplitView.laidOut`): the layout runs many times a frame, and this is every
frame in which no pane gives way. The layout is thus a function of the state and a size in points
and nothing else, and {name}`Ideil.UI.PxFrame.sized` lays a state out for any rectangle. A dragged
border goes through the same split views ({name}`Ideil.UI.State.sashDragTo`): the drag starts at
the pane's edge, every motion resizes from the sizes the drag began with, and the side bar snaps
shut more than half its minimum below 170 points.

# Drawing a Frame
%%%
tag := "arch-ui-views-render"
%%%

{name}`Ideil.UI.render` draws the state into a fresh screen. It paints the panes in a fixed order —
the tab bar, the breadcrumbs, the side bar, the editor, the split editor's other group, the
infoview, the panel, the find bar, the message line, the status bar, the command bar — and then the
overlays on top: the key reference, a dialog, a popup, the quick pick, the context menu, the hover
and completion pop-ups. It places the cursor (or hides it when an overlay or a special tab has no
caret) and collects the GUI's layers: the decorations (the panes' edge lines, the tabs' outlines,
rounded boxes for the overlays, scrollbar thumbs), the images, and the rectangles of the web views.

The cell painters are split by area: the status bar and the message line, the editor area, the
bars above it, the side panes and the split editor, and the overlays ({api}`Ideil.UI.View` composes
them). A painter receives the screen, the state and the layout, and returns the screen; it reads
the theme for every colour ({ref "arch-ui-themes"}[Themes]) and nothing else of the outside world.

```lean (name := uiRenderEx)
open Ideil.Core Ideil.Term Ideil.UI in
#eval do
  let msg := "unknown identifier 'foo'"
  let d : Diag :=
    { start := ⟨1, 4⟩, stop := ⟨1, 7⟩, severity := .error,
      message := msg }
  let b := Buffer.ofString "def x := 1\ndef foo := bar"
  let doc : EditorDoc :=
    { buf := b.setCursor ⟨1, 5⟩, diagnostics := #[d] }
  let s := (State.ofDoc doc 44 7).prepareFrame
  let scr := render s 44 7
  for r in [0:7] do IO.println s!"|{scr.rowText r}|"
```

```leanOutput uiRenderEx
|   1  def x := 1                            |
|   2 Edef foo := bar  unknown identifier 'f…|
|                                            |
|                                            |
|                                            |
|error: unknown identifier 'foo'             |
|IDEiL  untitled.lean  Ln 2, Col 6           |
```

The gutter holds the line numbers and a marker column (the `E`); after the line, the *error lens*
repeats the diagnostic, cut to the width; the message line shows the diagnostic under the caret
in full (wrapped onto a few rows when needed); the status bar shows the file and the position, and
with the chrome on the branch, the problem counts, the blueprint, the engine and the kernel. In the
GUI the marker cell stays blank and the pixel chrome draws an icon there instead, since a letter
right before the code would read as part of it. A message that does not fit its rows
({name}`Ideil.UI.messageRows`) is shown in the short form supplied with it
({name}`Ideil.UI.State.withMessageShort`, which says its qualification first), else cut with `…`;
{name}`Ideil.UI.State.recentMessages` keeps the recent ones for Notifications: Show Recent
Messages. With the pixel chrome there is no message line:
`View.render` writes no message rows, a message is a toast ({name}`Ideil.UI.PxDialog.toastOps`,
the same choice in {name}`Ideil.UI.PxDialog.toastFit`, the whole message in its hover exactly when
the toast does not show it whole, {name}`Ideil.UI.PxDialog.toastFull?`), and the diagnostic at
the caret is in the error lens and the Problems panel. The composed frame
keeps the cell cursor only beside its point ({name Ideil.Term.Screen.cursorPt}`Screen.cursorPt`): a
renderer that found no point
would draw the cell cursor at its raw canvas cell.

# The Editor Rows
%%%
tag := "arch-ui-views-rows"
%%%

A text row is drawn in one pass over its *display map* ({ref "arch-ui-math-map"}[The Display
Map]): the line's buffer columns from the horizontal scroll on, as text segments drawn cell by cell
and, with the math preview, concealed formulas drawn as their rendered cells. Each cell's style is
the result of *decoration layers* applied in order, a later layer winning: the syntax colours, the
semantic tokens, the current line, indent guides, the git marks, the selection, the find matches,
the bracket pair, the pending Unicode abbreviation, the diagnostics' underlines, the error lens;
last, a bidirectional or invisible character ({name}`Ideil.Core.Invisible.kind?`) is replaced by
its marker in the warning colour, boxed with pixel chrome.
Every layer is keyed by the buffer column, never by the screen column, so wide characters and
concealed formulas do not shift a decoration onto the wrong text.

A very long line is drawn only up to {name}`Ideil.Core.Text.renderLimit` (10,000 codepoints), as VS
Code's `editor.stopRenderingLineAfter`: the line's `LineMap` holds the drawn part
({name Ideil.Core.Text.shownPart}`Text.shownPart`), the whole line's length `len` and the cells of
the `Show more (…)` marker after
it (`DisplayMap.overflowMark`, `overflowCells`,
{name Ideil.UI.LineMap.markCells}`LineMap.markCells`, {name Ideil.UI.LineMap.isCut}`LineMap.isCut`).
`toDisplay`
of a column past the drawn part is the end of the drawn line (the caret is drawn after the marker),
and `toBuffer` of a cell past the text is the line's end, so a click after the marker puts the caret
there. A press on the marker ({name Ideil.UI.State.onLongLineMark}`State.onLongLineMark`,
{name Ideil.UI.State.showWholeLines}`State.showWholeLines`) sets
{name}`Ideil.UI.EditorDoc.renderAll` for the tab, VS Code's `stopRenderingLineAfter` of -1 for that
editor: its long lines are then mapped by {name}`Ideil.UI.LineMap.identityAll`, a window of
`2 * renderLimit` codepoints from {name Ideil.UI.LineMap.base}`LineMap.base`, the multiple of
`renderLimit` at or before the
scroll, with no marker, and `fitFrom` measures the whole line from its end; a frame costs what the
window costs at any line length (measured at 2,000,000 characters: a horizontal wheel step mid-line
as fast as on a 2,000-character line, `LongLine.timing`). A line of
{name}`Ideil.Core.Text.tokenLimit` (20,000) codepoints or more is not tokenised at
all ({name Ideil.Core.Text.tooLongToLex}`Text.tooLongToLex`: every `scanLine` returns no spans and
the state unchanged on it,
{name Ideil.Lang.MathScan.scanLine}`MathScan.scanLine` and `inMathAt` likewise, and
{name Ideil.UI.SemLines.forLine}`SemLines.forLine` gives it no tokens), as VS
Code's `editor.maxTokenizationLineLength`. The horizontal clamp reads each line from its drawn end
back over the room's cells (`maxScrollCol`, `scrollColAllowed`;
{name Ideil.UI.State.fitFrom}`State.fitFrom` and `fitCount` for
the rows that fit), and the math preview's reveal in `ensureVisible` finds its scroll by halving.
Everything that quotes a line reads only what it shows ({name Ideil.Core.Text.window}`Text.window`,
by bytes on an ASCII line,
`cutForView`, `lineEndFrom`, `cutLongLines`, {name Ideil.Core.Buffer.wordWindow}`Buffer.wordWindow`;
a Search row's `previewAfter`
of 250 characters after its match).

The other tab kinds have painters of their own: the two halves of a diff, the image tab's toolbar
and box, the Markdown preview's laid-out rows, the theme editor, the Welcome page, a web tab's
toolbar. Display formulas take rows of their own below their line, so a screen row is a pair of a
buffer line and a sub-row ({name Ideil.UI.State.viewRows}`State.viewRows`).

An image PILean generated carries the declaration that made it. {api}`Ideil.UI.ImageSource` reads
that
record from the file's first bytes (bounded: PNG `iTXt` chunks before the image data with their
CRCs, a GIF comment, an SVG element) and decides what a `manifest.json` beside the file says
({name Ideil.UI.ImageSource.manifestVerdict}`ImageSource.manifestVerdict`, over
{api}`Ideil.UI.ImageManifest`'s bounded JSON reader, given the SHA-256 of the bytes the shell's
`readImage` read once, whose `imageVerdict` looks only in folders of the image's real path up to
the workspace's real top; the same bytes go to the GUI's texture cache through
{api}`Ideil.UI.App.ImageStore`, keyed by that hash, so the picture is of the bytes the verdict is
about; `pollImages` compares the open image files with their stamps and reads a changed one
again); the image
tab draws {name Ideil.UI.ImageSource.row}`ImageSource.row` on its bottom row, and
{api}`Ideil.UI.RunImageSource` turns a press on that
row, or `g`, into the declaration lookup a `lean:decl/` link takes.

# Frame Caches
%%%
tag := "arch-ui-views-caches"
%%%

The views do no lexing and no searching. Everything expensive a frame needs is computed once, by
{name}`Ideil.UI.State.prepareFrame`, which the shell loop calls before every frame, and cached in
the tab; the views only read it.

: The highlight cache ({name}`Ideil.UI.HighlightCache`)

  The scanner state at the start of every line ({ref "arch-lang-model"}[The Line-Scanner Model]),
  valid up to a line. An edit splices the cached states at the changed lines, so the unchanged
  suffix keeps its states, and lowers the valid mark. The next frame re-lexes from there towards the
  bottom of the screen and stops early once a re-lexed line's end state equals the stored one and
  the stored chain after it is consistent, so an edit that does not open or close a comment or a
  string re-lexes little more than the lines it touched. A buffer changed outside an edit (undo, a
  reload) is caught by comparing the lines, which for an unchanged line is one pointer comparison.
  The edit finds its changed lines once ({name}`Ideil.Core.LineDiff`); the cache keeps that change
  for its last few versions ({name}`Ideil.Core.LineLog`), and the caches that follow it (the math
  spans, the scan for invisible characters) take the change since their own version from there,
  so a keystroke at the end of a file of 500,000 lines compares its lines once, not once per
  cache. A cache writes an entry only when it changes: the GUI's state is shared with other
  threads, and a write to a shared array copies all of it.

: Far from the exact states: the guessed window and the catch-up

  A frame lexes at most a budget of lines past the exact states ({name}`Ideil.UI.FarLex`, 1,000
  lines). A jump far down a large file (the end, Go to Line, a drag of the scroll bar's thumb) shows
  the visible lines from a guessed window instead: they are lexed over the current text from the
  language's first state 1,000 lines above the view (the math spans from 200 lines above), which
  gave the exact start state at every one of 25,276 lines sampled across Mathlib (with 200 lines,
  31 were wrong). The window is cut at every
  change above its lines, so it never holds a state of an earlier text. After such a frame the
  shell asks for the catch-up ({api}`Ideil.UI.LexAhead`, {api}`Ideil.UI.RunLexAhead`): a task
  lexes and scans the rest of the text, and the reducer adopts its answer when it is for the tab's
  current text, or, when edits came in meanwhile, starts the next task from it through the change
  since its version, so typing during the catch-up costs the task only the lines that changed.
  Each task carries a job number ({name}`Ideil.UI.State.jobSeq`, never given twice in a run), and
  its answer is taken by the tab that asked for it by that number, whatever that tab's path is now;
  the same holds for a large file's outline tasks. A tab closed and opened again, or a reused
  `untitled-1.lean`, never takes the closed text's answer, and Save As during a catch-up does not
  wait for the next one.
  Until the answer arrives (about 1.2 s for 500,000 lines on a quiet machine) a wrong guess shows
  wrong colours on the visible lines; nothing on the main thread is linear in the line count.

: The visible rows' spans

  The token spans of the rows on screen, with the semantic overlay applied, and the bracket pair at
  the caret. They carry the generation of the text they were made for; a view that sees another
  generation ignores them rather than draw stale colours.

: Semantic tokens ({name}`Ideil.UI.SemLines`)

  The engine's tokens per line, together with the text of each line they were computed for. A
  line's tokens are used only while its text is unchanged, with a fallback for lines that an
  insertion or deletion merely moved, so a token never colours text it was not computed for.

: The math spans and the enclosing symbols

  The formulas of the lines down to the bottom of the screen, and the outline symbols around the
  caret (the breadcrumbs), each recomputed only when the text or the caret moved; the symbols'
  cache ({name Ideil.UI.EditorDoc.encCache}`EditorDoc.encCache`) also holds the innermost symbol's
  index ({name Ideil.UI.EditorDoc.currentSymIdx?}`EditorDoc.currentSymIdx?`,
  `enclosingIdx`, `encEntry`), which the outline's highlight reads
  ({name Ideil.UI.Chrome.currentSymbol?}`Chrome.currentSymbol?`)
  instead of searching the outline every frame. The math cache
  also lists the lines that end display math, so the editor's scrollbar adds up the block rows of
  those lines only, not of every line above the view.

: The bidirectional and invisible characters ({name}`Ideil.Core.Invisible.Scan`)

  Per line of every open text tab, how many such characters it holds and where the first is, and
  the document's summary, which the Problems tab's row for the file is made of. The lines the text
  shares with the last frame keep their counts (the common prefix and suffix, one pointer
  comparison per line); only the lines between are read again, and of a line changed in place only
  the stretch the edit changed. A tab's scan is skipped when it
  already holds the tab's very lines ({name Ideil.Core.Invisible.Scan.update}`Invisible.Scan.update`
  always ends with the lines it was
  brought to), so a background tab reloaded from disk is compared once.

The rule that `prepareFrame` is the only place that lexes keeps the reducer cheap — a key press
does not lex — and makes a frame's cost proportional to what changed and what is visible.

# Scrollbars
%%%
tag := "arch-ui-views-scrollbars"
%%%

The GUI has scrollbars on the editor, the file tree, the infoview and the panel; the terminal has
none (the wheel and the keys scroll there). Their geometry is pure and in cells
({name}`Ideil.UI.Scrollbar.thumb`): a track of one cell at the pane's right edge and a thumb sized
by the visible fraction. A press on the thumb starts a drag; a press above or below it scrolls so
that the thumb is centred on it and starts a drag there ({name}`Ideil.UI.Scrollbar.jump`, VS Code's
default). The pixel chrome draws VS Code's overlay sliders over these cells and moves them by points
({ref "arch-ui-pane-scroll"}[Pixel Scrolling in the Panes and Lists]); the terminal's cell events
keep these cell rules. The quick pick, the Library page and the theme designer's list draw their
slider in points with one shared model ({name}`Ideil.UI.ListSlider`), which VS Code's lists have
too, and which the pointer drags like the panes' sliders.

# Testing
%%%
tag := "arch-ui-views-tests"
%%%

The layout is tested at many sizes, including the collapse thresholds and the pinned 80 × 24
geometry; the point layout through the stub shell's own frames (a window dragged from 1500 to 600
points, sash drags by pointer events, the derived cells at three cell sizes); the views by
rendering states and comparing rows of text, styles and decorations; the
highlight cache by comparing incremental results with a full re-lex after random edits. The pty
suite compares the terminal editor's whole screen with expected text, and the GUI's golden images
compare the composed frames ({ref "arch-testing-gui"}[Scripted GUI Runs]).

# Modules
%%%
tag := "arch-ui-views-modules"
%%%

: {api}`Ideil.UI.Layout`, {api}`Ideil.UI.Layout.Rect`, {api}`Ideil.UI.Layout.Cells`

  The umbrella; `Rect` in cells and `PxRect` in points; the preferences,
  {name Ideil.UI.Layout.compute}`Layout.compute` (the
  terminal's layout on the split views, in cells), the hit regions and the composition into the
  pixel layout.

: {api}`Ideil.UI.Layout.SplitView`

  VS Code's split-view layout of a row or a column of panes, in any unit: layout by priority or
  proportion, sash drags with snap, hidden views with their cached size, the workbench part table.

: {api}`Ideil.UI.Layout.Points`

  The GUI's layout in points on three split views, and the cell layout derived from it.

: {api}`Ideil.UI.State.Layout`, {api}`Ideil.UI.State.Frame`, {api}`Ideil.UI.State.TabStrip`

  The state's layout, hit testing, scrolling and resize; `prepareFrame` and the decoration hooks;
  the tab strip's labels and widths, in cells and in points.

: {api}`Ideil.UI.View`, {api}`Ideil.UI.View.StatusBar`, {api}`Ideil.UI.View.Editor`,
  {api}`Ideil.UI.View.Bars`, {api}`Ideil.UI.View.Panes`, {api}`Ideil.UI.View.Overlays`

  `render` and the decorations; the status bar and message line; the editor area per tab kind; the
  tab bar, breadcrumbs and command bar; the infoview, side bar, panel and split; the overlays.

: {api}`Ideil.UI.EngineWorkers`

  The engine workers kept for the open documents, as the status bar's engine item lists them in
  its hover and *Lean: Show Engine Workers* on the message line
  ({ref "arch-engine-pool"}[A Worker per Open Document]).

: {api}`Ideil.UI.Highlight`, {api}`Ideil.UI.Scrollbar`

  The incremental highlight cache and the semantic tokens; the scrollbars' geometry and state.

: {api}`Ideil.UI.LexAhead`, {api}`Ideil.UI.RunLexAhead`

  The lexer's catch-up in a task: its seed, the catch-up itself and the rebase onto a newer text;
  asking for it after a frame that showed guessed lines, and adopting its answer.
