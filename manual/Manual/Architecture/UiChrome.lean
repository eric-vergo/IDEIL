/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Manual.Figures.Arch
import Manual.Figures.Legend
import VersoManual
import Manual.Meta
import IdeilGui.Loop
import IdeilGui.Backend
import Ideil.UI.App
import Ideil.UI.VM.Hit

open Verso.Genre Manual
open Verso.Genre.Manual.InlineLean
open IdeilManual

#doc (Manual) "Pixel Chrome and Hit Testing" =>
%%%
tag := "arch-ui-chrome"
htmlSplit := .never
%%%

The macOS app looks like VS Code: rounded cards on a background, tabs with icons and close
buttons, a title bar with a command centre, a status bar of icons and labels in a proportional
font, pop-ups with shadows. None of that is a character grid. Yet the reducer, its mouse rules and
thousands of tests work in cells, and the terminal editor must stay exactly as it is. The *pixel
chrome* resolves this with one rule: the reducer keeps its uniform cell grid, and the GUI draws a
second layer in window points over it, computed by pure functions of the same state, where *every
point stands for a cell*. A click anywhere in the window is translated to the cell it stands for
and handled by the cell rules, so the GUI's behaviour is the terminal's.

# Units and the Composed Layout
%%%
tag := "arch-ui-chrome-layout"
%%%

The GUI shell measures the window and the editor font and puts the result in the state before each
frame ({name}`Ideil.UI.PxGeom`: the window in points, the cell size in hundredths of a point —
Menlo 12 is 7.22 points wide — the backing scale as a percentage, the status bar's height, the
title bar's inset). With no geometry the state draws no pixel chrome, which is how the terminal
and most tests run. Everything else in this chapter is in whole points, and VS Code's metrics are
named constants (`Ideil.UI.VsM`: the 32-point title bar and tab strips, 22-point breadcrumbs and
list rows, the 44-point activity bar, 8-point corner radii, 4-point gaps between cards).

The panes' sizes in points come first ({ref "arch-ui-views-points"}[The Point Layout]), and the
cell layout is derived from them. {name}`Ideil.UI.Layout.compose` turns the two into a
{name}`Ideil.UI.PxLayout`: the *cards* (title, activity bar, side bar, editor, panel, status),
each a rectangle of the window, and the *tiles*, blocks of cells of the grid each drawn at a
window point ({name}`Ideil.UI.PxTile`). The grid itself is still drawn as one canvas; the window
shows it piece by piece, so the side bar's cells appear inside the side-bar card, the editor's
inside the editor card, with gaps and headers between them that no cell occupies.

```
   the reducer's grid                  the window (points)
  ┌───┬──────────────┐        ┌──┐ ┌────┐ ┌───────────────┐
  │sid│ tabs         │        │ac│ │side│ │ tabs (32 pt)  │
  │e  │ text …       │  ──▶   │ti│ │bar │ │ text tile     │
  │   │              │ tiles  │vi│ │tile│ │               │
  ├───┴──────────────┤        └──┘ └────┘ └───────────────┘
  │ status row       │        status bar (22 pt band; none while hidden)
  └──────────────────┘
```

{api}`Ideil.UI.PxFrame` is the only module that knows how cells and points meet:
{name}`Ideil.UI.PxFrame.tiles` lists the tiles, {name}`Ideil.UI.PxLayout.cellPt` places a cell,
{name}`Ideil.UI.PxFrame.gridFor` gives the grid the point layout derives for a window,
{name}`Ideil.UI.PxFrame.sized` the state laid out for a rectangle of any size, and
{name}`Ideil.UI.PxFrame.screen` composes a frame: the canvas tile by tile, the cards under the
tiles, the pixel elements over them, and the decorations, images, web views and the cursor moved
from their cells to the points of the tiles that show those cells.

A composed frame can carry other composed frames, an {name}`Ideil.UI.Embed` each (the theme
designer's preview of the app is one): a rectangle in window points and the host cells it covers
({name}`Ideil.UI.PxFrame.hostRect`). The embed's cells are written into the host's grid there, the
host's tiles are cut around those cells ({name}`Ideil.UI.PxFrame.cutTile`, at most four pieces a
tile), and the embed's tiles follow the host's, moved to the rectangle. Its operations under its
own tiles go just before the host's tile marker and the rest just after it, each run clipped to
the rectangle ({name}`Ideil.UI.PxFrame.clipRun`): the GUI replays the two sides of the marker as
two passes, each with its own clip stack, so a clip never spans the marker. The host's pixel
elements, borders, overlays and caret stay over the embed. Without embeds the frame is what it
was.

A text tab in the GUI scrolls by points, as VS Code's editor does
({ref "arch-ui-pixel-scroll"}[Pixel Scrolling]): the first row is drawn part of a row above the
text area's top. Its tile then carries that offset ({name}`Ideil.UI.PxTile`'s `dy`, set by
{name}`Ideil.UI.Layout.scrolledBy`), so every cell placed by it moves with the text, and
{name}`Ideil.UI.PxFrame.screen` draws it by operations before the tile marker instead of as a
tile ({name}`Ideil.UI.PxFrame.scrolledOps`): a clip to the text area, the tile's rows at their
exact origin in hundredths of a point, the row after the text, the clip's end. That row is drawn
into the canvas row under the text area, which the window never shows from the grid (the frame's
`extra` cells). What is drawn on the scrolled rows is cut at the text area
({name}`Ideil.UI.PxFrame.clipToScrolled`); the caret on a row shown only in part is a clipped bar
({name}`Ideil.UI.PxFrame.partCaret?`). At offset 0 the frame is the one it always was.

# The Status Bar and the Tabs' Check State
%%%
tag := "arch-ui-status-hidden"
%%%

The status bar is a layout preference ({name Ideil.UI.LayoutPrefs.statusBar}`LayoutPrefs.statusBar`,
the `statusBarVisible` setting).
Hidden, {name}`Ideil.UI.Layout.place` gives the grid no status row (the message line is the last
row), and {name}`Ideil.UI.Layout.compose` gives the window no status area: the cards reach the
window's bottom margin ({name Ideil.UI.Layout.cardsBottom}`Layout.cardsBottom`), the status card is
an empty band at the bottom that
the toasts stand on, and no status target is named. The record's default is on, as every test
builds its state from it; a launch hides it unless the settings file says otherwise or the test
build's {env}`IDEIL_STATUS_BAR` hook does
({name Ideil.UI.State.withStatusBar}`State.withStatusBar`).

While it is hidden each Lean tab carries its file's check state ({api}`Ideil.UI.State.TabCheck`):
every tab's is derived, each time it is drawn, from what the engine of its file says then
({name Ideil.UI.State.verdictOf}`State.verdictOf`: the row of
{name Ideil.UI.State.board}`State.board` for the tab's path, when the row is of that very tab,
{name Ideil.UI.EditorDoc.uid}`EditorDoc.uid`; a {name}`Ideil.UI.DocVerdict`: the items of
{api}`Ideil.UI.EngineReport`, {name}`Ideil.UI.EngineRun`, {name}`Ideil.UI.KernelRun`,
{name}`Ideil.UI.CheckRun`, never parsed from a label's text, each with the
{name Ideil.UI.EditorDoc.editGen}`editGen` of the text it was said of: the generation the bridge
last handed to the engine), its diagnostics and its declarations' kernel verdicts. No tab keeps a
verdict: the engine bridge keeps one record beside each engine and publishes them as the board
({name Ideil.UI.EngineUpdate.board}`EngineUpdate.board`, replaced as a whole;
{ref "arch-engine"}[The Lean Engine]). A positive state is a statement of a running engine about
that text
and its inputs: the bridge reports {name Ideil.UI.EngineRun.ready}`EngineRun.ready` only when the
engine stated the version finished and confirmed that the build products it imported are the ones
on disk (asked once before, then every two seconds for the shown document, the kept engines of
the other tabs in turn, every engine when a build ends; a changed import restarts the shown
document's engine and makes a hidden one {name Ideil.UI.EngineRun.unconfirmed}`unconfirmed`), and
that the project's {file}`lean-toolchain` and lakefiles are the ones the engine was created for
(compared every two seconds for every project). The
setup counts like the inputs: while the file's own answer from Lake is still to come for an engine
started from the project record ({name}`Ideil.Project.ProjectInfo.check?`), and when Lake gave
no answer for it
({name}`Ideil.Project.ProjectInfo.warning?`: an import not built, a lookup that failed, took too
long or was stopped), the engine ran without the options the
project sets, and its finished check is reported as
{name Ideil.UI.EngineRun.noProject}`EngineRun.noProject`, never as ready: the tab shows the errors
found or `L?`, the gutter no dash and no tick ({name}`Ideil.UI.Chrome.declMark`, which shows the
tick only while the engine item is ready for the text's generation), and the kernel and check
items no tick ({name}`Ideil.UI.kernelShown`, {name}`Ideil.UI.checkShown`). There
are two positive states. `passed` needs, besides, a saved buffer and an independent acceptance of
that same text (the verified re-check; a lean4lean replay, which covers the file's own
declarations and takes the constants of imported modules as given, is the state `replayed`, a
ring and never a tick); `elaborated` is the same statement
with Lean's inline kernel only, drawn dimmed and never in the success colour. A rejection, a
verdict still to come, no kernel verdict, a check no longer confirmed and a text changed since the
report (`outdated`, or `checking` on the active tab) are their own states, so a tab never shows a
positive mark for another document, an earlier version, other imports, or something the bar would
have qualified. The generation moves inside the one function that changes a tab's lines
({name}`Ideil.UI.EditorDoc.withText`), and a tab given another path
({name}`Ideil.UI.EditorDoc.withPath`) keeps nothing an engine said of the old one.
{file}`LeanTests/VerdictOracle.lean` checks the rule
against stand-in engines that keep the ground truth, through the real loop and bridge. The bridge
drops a
re-check answer of an older op epoch, of another text generation than the one its question started
at, or one that arrives while an operation is in flight
({file}`LeanTests/VerdictOracle.lean` `forced`), and brings back a replay's or re-check's verdict
label on a return only with the result it names. The bar's error,
warning and prominent item colours ({name}`Ideil.UI.statusItemSlot?`) read the same data. The
pixel tab draws it after the label in a room every Lean tab reserves
({name Ideil.UI.State.pxTabW}`State.pxTabW`, so a tab
keeps its width as its check goes on); the terminal's tab bar appends its mark to the label, and
with one file the message line shows it beside the {kbd}[F1] hint. The tab's hover target
(`tab.check:<index>`) carries the engine, kernel and check items the bar showed.

:::drawn IdeilManual.Figures.Arch.verdictPicture
The states of {name}`Ideil.UI.TabCheck`, one per constructor in the type's order, with the mark
{name}`Ideil.UI.TabCheck.mark` gives and the start of the constructor's doc string.
:::

# Pixel Scrolling
%%%
tag := "arch-ui-pixel-scroll"
%%%

The editor's scroll position is a number of points per document: {name}`Ideil.UI.EditorDoc`'s
`scrollLine` rows of the cell height and `scrollSub` hundredths of a point below them
({name}`Ideil.UI.State.scrollPos`). The wheel moves it by whole points
({name}`Ideil.UI.State.scrollByPt`, VS Code's integer scroll position), keys and jumps by lines,
which put a row at the top; a key reveals a caret on the row moved up under the top. The terminal
UI keeps lines (`scrollSub` stays 0). The window shows one row more than the cell grid holds, so a
point on the partly shown bottom row is given its last row by the hit map (the region stays the
text) and the reducer reads the drawn row from the point ({name}`Ideil.UI.State.textRowOf`): a
press, a drag, Ctrl-click, the hover at rest and the context menu land on the line drawn there. The
highlight data covers that row too
({name Ideil.UI.State.prepareFrameGroup}`State.prepareFrameGroup`). The choices between the ways to
show that row and to name it in the hit map are in {file}`docs/design/view-models.md`.

# Pixel Scrolling in the Panes and Lists
%%%
tag := "arch-ui-pane-scroll"
%%%

The other surfaces that scroll by points keep the same pair: the first row shown, the index every
key and press rule already reads, and the points of it scrolled out above the surface
({api}`Ideil.UI.RowScroll`: {name}`Ideil.UI.RowScroll.move` walks rows of any height, so the
Explorer's 28 point folder header and its 22 point rows scroll as one list). The quick pick, the
Explorer tree, the panel's lists, the completion list and the Welcome page are drawn in points:
their painters move the rows up by the part of a row, clip them to the surface's view and draw the
rows after them in part ({name}`Ideil.UI.PxPick.geo?`, {name}`Ideil.UI.PxSide.drawnRect`,
{name}`Ideil.UI.PxPanel.listRows`, {name}`Ideil.UI.PxHover.suggestOps`,
{name}`Ideil.UI.PxWelcome.placed`); the panel lists keep the
wheel's view on their display rows, file heads included ({api}`Ideil.UI.PanelRows`,
{name}`Ideil.UI.PxPanelList.view?`), and the cell list's first item follows it. The infoview, a diff
and a Markdown preview are tiles of the canvas, as the editor is: their tiles carry the offset, and
a preview's toolbar row is the tile's `fixed` row, which stays in place over the rows moved up under
it. Their rows after the area are drawn in the frame's one pass ({name}`Ideil.UI.withRowsAfter`). A
hover scrolls its laid-out contents by points; the GUI shell gives it its scroll range before the
reducer moves it ({name}`Ideil.UI.PxHover.wheelEvents`). The sliders of the surfaces that scroll by
points sit at their exact share of the position ({name}`Ideil.UI.PxScroll.thumbY`), and they move
by points too: {name Ideil.UI.PxScroll.position?}`PxScroll.position?` gives a pane's position and
deepest position in hundredths of a
point, `posAt` is `thumbY`'s inverse, and `setPos`, `press` and `dragTo` make a thumb drag follow
the pointer exactly and a track press centre the thumb on the press and hold it for a drag (VS
Code's default, `editor.scrollbar.scrollByPage` off; {name Ideil.UI.Scrollbar.jump}`Scrollbar.jump`
is the cell rule). The
sliders drawn over the overlays (a hover, the completion list, the key reference) are the same
({name Ideil.UI.PxScroll.Overlay}`PxScroll.Overlay`, `overlaySliders`, `setOverlay`,
`overlayEvents`), held by
{name Ideil.UI.State.scrollbarMousePt}`State.scrollbarMousePt`,
{name Ideil.UI.State.sbGrabPt?}`State.sbGrabPt?` and
{name Ideil.UI.State.overlayDrag?}`State.overlayDrag?`; cell events keep the cell
rules. The lists that draw their own slider over their right edge (the quick pick, the Library page
and the theme designer's list) share one model in points, {name}`Ideil.UI.ListSlider`: the thumb's
height and offset, the drag's and the press's arithmetic and the painter (the thumb in
`scrollbarSlider.background`, `.hoverBackground` under the pointer, `.activeBackground` while
dragged, translucent, drawn while the pointer is over the list or the thumb is dragged); each
surface gives it its content height, view and position in points and takes its position back
(`setOverlay`), and the point pass above drags it like the others. A press on a row of a list the
wheel scrolled selects it without moving the list
({name Ideil.UI.State.panelSelect}`State.panelSelect` and
{name Ideil.UI.PanelState.setSel}`PanelState.setSel` keep the wheel's view while the selected row is
drawn;
{name Ideil.UI.PanelState.select}`PanelState.select` drops it; the theme designer's list keeps it
with {name Ideil.UI.State.holdListView}`State.holdListView`). A press
on the
row a list shows in part under its last whole row is that row's: the hit map gives the last whole
row's cell and marks the event with how many rows after it the point is ({name}`Ideil.Term.Mouse`'s
`nextRow`), and each surface's reducer counts that many rows more.

A view is rarely a whole number of rows high, and VS Code draws the row it cuts at rest too. The
canvas tiles keep the points of their pane under their whole rows ({name}`Ideil.UI.PxTile`'s
`tail`); a tile that shows a row in part ({name}`Ideil.UI.PxTile.inPart`: a tail, or an offset) is
drawn by operations as the scrolled editor is, with one or two rows after its last
({name}`Ideil.UI.PxTile.rowsAfter`: the second where the offset and the tail reach it), whose
cells the frame keeps in the canvas rows the pixel window never shows from the grid: the row under
the area and the status row ({name}`Ideil.UI.afterRows`). The painted lists do the same with their
own view: the tree's view runs down to the OUTLINE section, which sits at the side bar's bottom
({name}`Ideil.UI.PxSide.treeTail`) or, once its sash was dragged, at the height in points the drag
gave it ({name Ideil.UI.LayoutPrefs.outlinePt}`LayoutPrefs.outlinePt`,
{name}`Ideil.UI.State.outlineFit?`: the tree's whole rows above
it, its whole rows under its header, the cell layout's side bar cut to them), and the panel's lists
fill the panel's body ({name}`Ideil.UI.PxPanel.listAfter`). Each surface ends where VS Code's does,
with its last row at the bottom of its view ({name}`Ideil.UI.RowScroll.maxOf`); the editor keeps its
last line's top.
A press on a line the editor shows in part scrolls the line whole into view
({name}`Ideil.UI.State.revealTextRow`, VS Code's reveal); a press on a list's row acts on it and
does not scroll, as VS Code's lists. The Welcome page scrolls as one page, its top margin with its
first row ({name}`Ideil.UI.PxWelcome.scrollH`); a goals update keeps the infoview's position in
points, only clamped to its end ({name}`Ideil.UI.Infoview.clampRows`). The build output is the
panel's tile moved up by the part of a line ({name}`Ideil.UI.BuildPanel.subShown`,
{name}`Ideil.UI.State.buildScrollByPt`), the line after its body drawn in part
({name}`Ideil.UI.panelRowsAfter`); the Library page scrolls as one page, as the Welcome page
({name}`Ideil.UI.PxLibrary.scrollH`, {name}`Ideil.UI.Library.subShown`).

Two normal forms keep what is drawn and what a press reads the same. Every position kept as a row
and a part of it (each tab's editor and infoview position, the build output's, the completion
list's, the scratchpad output's) is brought below the row height before every frame
({name Ideil.UI.State.normRowSubs}`State.normRowSubs`, with
{name Ideil.UI.State.resplit}`State.resplit`, in {api}`Ideil.UI.State.Layout`; also run by the
reducer's
`resize` and by the shell's `pxSync` when the cell height changes), so a zoom in or out moves the
line on by the whole rows of the offset. And a panel list's wheel view is brought to its normal form
against the list before every frame ({name Ideil.UI.State.panelViewNorm}`State.panelViewNorm` in
`prepareFrame`: within the body's
deepest position, the tab's cell scroll at its first row); a list that is replaced (a new search,
references answered again, an audit or a Sorries refresh) is shown from its top
({name Ideil.UI.PanelState.dropView}`PanelState.dropView`). A batch of events is applied with the
pointer's buttons first
(`App.pointerFirst`: the button events before the wheel events held since the last other event), so
a press in a batch with wheel turns acts on the row that was drawn.

Three more lists scroll by points with the same pair. The OUTLINE section keeps its first symbol row
(it does not follow the cursor, as VS Code's Outline view with Follow Cursor off:
{name Ideil.UI.Chrome.outlineScroll}`Chrome.outlineScroll`) and the points of it scrolled out
({name Ideil.UI.State.outlineSub}`State.outlineSub`, read through
{name}`Ideil.UI.Chrome.outlineSub` and {name}`Ideil.UI.PxSide.outlineSub`, rows of 22 points moved
by {name Ideil.UI.RowScroll.move}`RowScroll.move`); {name}`Ideil.UI.PxSide.sidebarOps` draws the
symbol rows moved up and the row
after them in part ({name}`Ideil.UI.PxSide.outlineAfter?`), clipped to
{name}`Ideil.UI.PxSide.outlineBody`, and a press on that row is marked with `nextRow`
({name}`Ideil.UI.PxSide.outlineRowAt?`); its slider ({name}`Ideil.UI.PxSide.outlineThumb?`) is drawn
while the pointer is over the section. The Key Reference keeps
{name Ideil.UI.State.helpSub}`State.helpSub` beside its first row,
its end at {name}`Ideil.UI.VM.Help.pxMax` (rows of 22 points under a heading of its own height), and
{name}`Ideil.UI.PxHelp.offsets` and {name}`Ideil.UI.PxHelp.rowAt?` give the drawn and the hovered
row. The scratchpad keeps {name Ideil.UI.ScratchState.scrollSub}`ScratchState.scrollSub` (hundredths
of a point up from its position,
{name}`Ideil.UI.ScratchState.subShown`, {name}`Ideil.UI.ScratchState.scrollByHund`); while it is
scrolled by part of a row its cells are drawn one row taller ({name}`Ideil.UI.scratchSub`: the
window over the body one row longer and the input line in the row under the panel), and
{name}`Ideil.UI.PxPanel.scratchOps` draws the window moved and the input line in place over the
panel's tile at rest; {name}`Ideil.UI.PxPanel.scratchNextRow` feeds the hit map's `nextRow`. The GUI
shell runs the point pass ({name}`IdeilGui.pxEvents`) through {name}`IdeilGui.pxPass`, which returns
the whole
state, the events left for the reducer and whether anything changed, and keeps the whole returned
state, so a wheel over a hover scrolls it and no list of fields has to be kept up to date. The
terminal UI scrolls by rows and its frames are unchanged; the terminal panel, the menus, an image
tab (where the wheel zooms) and the theme designer's lists in the terminal keep their own rules.

# Smooth Scrolling
%%%
tag := "arch-ui-smooth-scroll"
%%%

With the `smoothScrolling` setting on (VS Code's `editor.smoothScrolling`, off by default) a wheel
notch, and in the editor a key or a jump that scrolls, eases to its target over 125 ms on VS Code's
cubic ease-out ({api}`Ideil.UI.SmoothScroll`: {name}`Ideil.UI.SmoothScroll.Ease.pos`, a jump over
two and a half views composed of two eases). The reducer's entry {name}`Ideil.UI.State.smoothStep`
({api}`Ideil.UI.RunSmooth`) wraps the reducer: with the setting off it is the reducer itself, so
every frame is the one it was. The focused editor eases its position (an
{name}`Ideil.UI.SmoothScroll.EditorRun`): a notch or a key is handled at the target of the ease in
progress, VS Code's future position, and the view eases from where it is drawn. The other surfaces
that scroll by points get their notch's points posted frame by frame through their own wheel arm
({name}`Ideil.UI.SmoothScroll.WheelRun`, {name}`Ideil.Term.Mouse`'s `easedPt`;
{name}`Ideil.UI.State.easedSurface` names them, the OUTLINE section, the Key Reference and the
scratchpad included), so each keeps its clamp and its rows, and the posted points add up to the
notch's distance exactly. The shell's tick marks the eases due and they advance after the batch's
events ({name}`Ideil.UI.State.easeFrame`, through {name}`Ideil.UI.State.afterEvents`, which the
shell calls once per batch), so a press in the batch meets the state that was drawn; while an ease
runs the loop draws every refresh through the frame pacing and idles again once it is over. An ease
belongs to one surface and one document: the editor's ease is keyed by group and path and ends at
its target on its own document when another is shown, and a wheel run is posted only while the
reducer routes its point to its surface and the surface shows what it showed at the notch
({name}`Ideil.UI.State.postRun`, {name}`Ideil.UI.State.surfaceOwner`). A trackpad's precise deltas,
a press on the scroll bar, a resize and the terminal are not eased; the observations behind each
rule are in {file}`docs/design/scrolling.md`.

# The Chrome as Operations
%%%
tag := "arch-ui-chrome-ops"
%%%

The pixel layer is a list of {name}`Ideil.Term.ChromeOp`s — rectangles, rounded rectangles,
strokes, lines, text in the UI font, icons, images, shadows, clip rectangles, and a marker for what
goes under the tiles ({ref "arch-term-layers"}[Layers for the GUI]) — carried in the frame's
`Screen`. {name}`Ideil.UI.PxChrome.ops` gathers every surface's operations for a frame and
{name}`Ideil.UI.PxChrome.overlayOps` those of the overlays drawn over everything. Each surface has
a module of its own that draws one VS Code element from the state with VS Code's measurements and
theme colours (the theme's slots name VS Code's keys, {ref "arch-ui-themes"}[Themes]):

: The window frame

  {api}`Ideil.UI.PxTitle` (the title bar: the `≡` menu, back and forward, the command centre, the
  layout toggles), {api}`Ideil.UI.PxSide` (the activity bar and the side bar's tree and outline),
  {api}`Ideil.UI.PxTabs` (the connected tab strips), {api}`Ideil.UI.PxCrumbs` (the breadcrumbs),
  {api}`Ideil.UI.PxGutter` (diagnostic icons in the gutter), {api}`Ideil.UI.PxScroll` (the overlay
  sliders and the sashes), the status bar in {api}`Ideil.UI.PxChrome`.

: The panes and pages

  {api}`Ideil.UI.PxPanel` and {api}`Ideil.UI.PxPanelList` (the panel's title and its list tabs;
  the tabs that would reach the toolbar's buttons are left out, the active one kept:
  {name}`Ideil.UI.PxPanel.allPills`, {name}`Ideil.UI.PxPanel.pills`,
  {name}`Ideil.UI.PxPanel.toolbarLeft`),
  {api}`Ideil.UI.PxInfo` and {api}`Ideil.UI.PxInfoBody` (the infoview's strip and the prose rows of
  its body), {api}`Ideil.UI.PxWelcome`, {api}`Ideil.UI.PxWeb` (a web tab's toolbar),
  {api}`Ideil.UI.PxImage` and {api}`Ideil.UI.PxDiff` (the image and diff tabs' chrome).

: The overlays

  {api}`Ideil.UI.PxPick` (the quick pick), {api}`Ideil.UI.PxMenu` (context menus),
  {api}`Ideil.UI.PxDialog` (dialogs and the notification toasts the message line becomes),
  {api}`Ideil.UI.PxHover` (the hover and the suggest widget), {api}`Ideil.UI.PxFind` (the find
  widget), {api}`Ideil.UI.PxHelp` (the key reference).

A dialog wraps its text by measured width ({name Ideil.UI.PxDialog.wrapPt}`PxDialog.wrapPt`,
`bodyLines`, a word longer than a
line broken between its characters), grows with it up to the window less 20 points above and below
(`margin`, `chromeH`, `lineH`) and then scrolls with the wheel
({name Ideil.UI.Dialog.scroll}`Dialog.scroll`, `scrollMax`,
{name Ideil.UI.Wheel.Surface.dialog}`Wheel.Surface.dialog`) and shows a slider (`VLine`); table rows
keep their columns ({name Ideil.UI.Dialog.stops}`Dialog.stops`,
in characters, `rowCells?`, `colGap`, `minCol`; Verify This Build's
{name Ideil.UI.VerifyBuild.Report.groupStops}`Report.groupStops`), and the
cell dialog keeps its own geometry ({name Ideil.UI.PxDialog.Geo.lines}`Geo.lines`, `top`, `shown`).
The find widget narrows as VS
Code's ({name}`Ideil.UI.PxFind.fit`, a {name}`Ideil.UI.PxFind.Fit`: no match count at an editor 447
points wide or less, 257 points wide at 378 or less, 170 wide without the arrows, the toggles and
the
replace buttons at 328 or less), its buttons placed from the box's right, inside its editor group.
In an editor narrower than the widget and its 14 points it runs past the editor's left and is cut
by it ({name Ideil.UI.PxFind.editorTile}`PxFind.editorTile`; its ops inside a `clip`, its hit
layer's targets cut, {name Ideil.UI.PxFind.cutTo}`PxFind.cutTo`).
The cursor line's outline (`editor.currentLineBorder`) is four `hline` / `vline` decorations whose
left edge is the text's left edge, as VS Code's; it is drawn in the unfocused group of a split too
when the theme gives the line no background (VS Code's rule). A folder holding changes in the
Explorer takes its most important child's git colour
({name Ideil.UI.Git.dirMarksOf}`Git.dirMarksOf`, {name Ideil.UI.GitMark.weight}`GitMark.weight`: a
conflict, then deleted, modified, added, untracked;
{name Ideil.UI.GitState.dirFg?}`GitState.dirFg?`). A decoration at `default` is
painted in `chrome.borderLine`, so {name Ideil.UI.ThemePalette.solidBg}`ThemePalette.solidBg`
resolves a `default` background to the
palette's colour and an unset border draws no visible edge.

Most surfaces draw *over* cells that the cell views still fill: the tab strip's tabs are the cell
tab bar's tabs, each given as many cells as its pixel width needs, so a point over a pixel tab is
over that tab's cells; a list row of 22 points stands for its cell row; the dialog's buttons stand
for the cell dialog's buttons. The text and the code stay cells (the editor font is the cell
font), and the chrome is the frame around them.

Text in the UI font is measured purely. The GUI shell asks the backend once for the advances of a
fixed character set per size and weight ({name}`Ideil.UI.UiMetrics`), and the backend draws text
with exactly these advances and no kerning, so a width computed by the layout is the width drawn. A
character outside the table, or a face that was never measured (the terminal, the stub, the tests),
gets a fixed rule, 0.55 em and 1 em for a wide character. Icons are Codicons, VS Code's icon font,
vendored: {api}`Ideil.UI.Codicon` is the table from names to code points, generated from the font's
CSS; {api}`Ideil.UI.PxIcons` maps file types and symbol kinds to icons and colours;
{api}`Ideil.UI.IconGap` holds the gaps between an icon and its label, measured from VS Code's
stylesheets, so that no drawing site has its own constant.

# The Hit Map
%%%
tag := "arch-ui-chrome-hit"
%%%

The opposite direction — from a window point to what it stands for — has one function per frame.
{name}`Ideil.UI.VM.Hit.Map.of` builds a *hit map* from the state: the layout once, then one *layer*
per surface in a fixed priority ({name}`Ideil.UI.VM.Surface`, topmost first: the status area, the
modal dialog and key reference, the title bar, an open menu or quick pick, the find widget, the
pop-ups, the sliders, the tab strips, the side bar, the breadcrumbs, the pages, the infoview, the
panel, and last the canvas), the *press actions*, and the named targets. A layer answers a point
with *pass* (not mine), *gap* (mine, and nothing is under it) or a {name}`Ideil.UI.VM.PointHit`:
the grid cell the point stands for, or `offGrid` for a point on a surface that no cell stands for.
The first layer that does not pass decides.

: {name}`Ideil.UI.VM.Hit.Map.pointAt?`, {name}`Ideil.UI.VM.Hit.Map.cellAt?`

  What a pointer at a point stands for; the same as the grid cell of a mouse event, which is what
  the shell puts into the event before the reducer sees it.

: {name}`Ideil.UI.VM.Hit.Map.actionAt?`

  The few presses that are pixel actions rather than cells: the find widget's replace chevron, the
  tab strips' split and overflow buttons, the activity bar, the side bar's title actions. Each is a
  command or a press at a cell ({name}`Ideil.UI.VM.Action`).

: {name}`Ideil.UI.VM.Hit.Map.frac`

  Where inside its text cell a point lies, so that a click on the right half of a character puts
  the caret after it.

```lean (name := uiHitEx)
open Ideil.Core Ideil.Term Ideil.UI in
#eval do
  let g : PxGeom := { winW := 900, winH := 600,
                      cellW := 722, cellH := 1800 }
  let s0 := State.ofDoc { buf := .ofString "x := 1" }
  let s := { s0 with pxGeom := some g, isGui := true }
  let (c, r) := PxFrame.gridFor s g
  let s := (s.resize c r).withChrome (some "on")
  IO.println s!"grid {c} × {r}"
  let h := VM.Hit.Map.of s
  for (x, y) in [(300, 100), (26, 70), (450, 590)] do
    let cell := match h.pointAt? x y with
      | some (.cell c r) => s!"cell ({c}, {r})"
      | some .offGrid => "off the grid"
      | none => "a gap"
    let act := match h.actionAt? x y with
      | some (.cmd c) => s!", a press runs {c.title}"
      | _ => ""
    IO.println s!"({x}, {y}): {cell}{act}"
```

```leanOutput uiHitEx
grid 116 × 32
(300, 100): cell (34, 4)
(26, 70): cell (0, 2), a press runs Search: Find in Files…
(450, 590): cell (62, 31)
```

A point in the editor card stands for a text cell; the activity bar's search icon is a pixel
action, *Search: Find in Files…*; a point in the status bar stands for a cell of the status row,
the grid's last. The shell builds one map when it presents a frame (for the pointer's shape, the
targets file, the title bar's draggable regions, the web views' rectangles) and one for the mouse
events it reads, so every pointer question of a frame is a lookup, and the twenty surfaces'
geometry is computed once.

# Named Targets
%%%
tag := "arch-ui-chrome-targets"
%%%

Every clickable item of the chrome has a *name* and the rectangle it occupies this frame,
computed by the same placement functions the drawing uses ({name}`Ideil.UI.PxTargets.targets`).
Names are `kind:key` — `card:editor`, `tab:Main.lean`, `tab.close:Main.lean`, `status:gotoLine`,
`find.case`, `web:reload`, `math:0` — and never change when the code behind an item does. A GUI
script says `mouse press @status:gotoLine` and the shell turns the name into a real point event at
the rectangle's centre, so the point-to-cell path is the one exercised
({ref "arch-gui-testing"}[Testing the GUI]); a test with real input clicks a target by name; and
while a script runs (the test build's scripted runs,
{name IdeilGui.Backend.wantsTargets}`Backend.wantsTargets`) the shell writes
the list to a *targets file* beside the window, one line per target; without one, as in the
product, no frame builds or writes it. Later
targets are on top of earlier ones: the list is in paint order, which is also the hit order. The
tooltips are found the same way: once the pointer has rested for a second and a half, the topmost
target under it is looked up by name in a table of tooltip texts.

# View Models
%%%
tag := "arch-ui-chrome-vm"
%%%

Most surfaces are *twins*: a cell painter in a `View` or `Run` module, a pixel painter in a `Px`
module, and a pixel module function (`cellAt?`) that maps a point of the pixel surface back to the
cell of the cell surface. The twins share nothing but the state, so each recomputes what the
surface shows. Two surfaces — the find bar and the key reference — are built the other way, on a
*view model*, which is the documented pattern for converting a surface when it is reworked.

A view model carries a surface's *content* and its *semantic targets*, never geometry: for the
find bar ({name}`Ideil.UI.VM.Find.FindVM`) the two fields with their text and cursor, which is
active, the match count and whether it is an error, and the buttons with their state, each with a
terminal label (`[Aa]`) and a codicon. Each painter keeps its own geometry — the terminal's bar
right-aligns bracketed labels and shortens its hint before its count; VS Code's widget is 419
points wide with the option toggles inside the input — and returns the rectangles of its targets
along with its drawing. A shared box model with two projections was considered and rejected: the
two geometries do not derive from each other, and a common one would be wrong for one painter or
carry both.

```lean (name := uiVmEx)
open Ideil.Core Ideil.Term Ideil.UI in
#eval do
  let f : FindState :=
    { query := "foo", regex := true, current := some 1,
      hits := #[(⟨0, 0⟩, ⟨0, 3⟩), (⟨2, 1⟩, ⟨2, 4⟩)] }
  let vm := VM.Find.ofFind f
  IO.println s!"count {vm.count}"
  for b in vm.buttons do
    IO.print s!"{b.label}{if b.on then "*" else ""} "
  IO.println ""
  let bar : Rect := { x := 0, y := 22, w := 80, h := 1 }
  for (t, r) in CellFind.cellHits vm bar do
    IO.print s!"{VM.Named.name t}@{r.x} "
```

```leanOutput uiVmEx
count 2/2
[↑] [↓] [Aa] [ab] [.*]* [×]
find@0 find.input@0 find.prev@53 find.next@57 find.case@61 find.word@66 find.regex@71 find.close@76
```

The contract for a converted surface:

* `compute s` builds the view model once per frame (`none`: the surface is not shown); content
  that depends only on static tables, such as the key reference's rows, is computed once for the
  whole run.
* The cell painter (`CellFind`, `CellHelp`) returns its hit rectangles in cells; the pixel painter
  (`PxFind`, `PxHelp`) first places its targets (`hits`, pure geometry), then draws over them
  (`ops`), deciding hover by *target* — the topmost target under the pointer — never by a second
  rectangle test. Hit order is paint order: containers first, what sits on them after.
* The pixel painter's `hitOf` says which cell each target stands for, taken from the cell
  painter's rectangles, and its layer joins the hit map; the reducer asks the cell hit map
  ({name}`Ideil.UI.VM.CellHit.CellMap`) what a cell *is* instead of re-deriving the painter's
  geometry.

Converting a surface does not make the code shorter — the two surfaces converted so far added
code, mostly the view model's types and docstrings — and the other surfaces keep their twins by
decision. What a conversion buys is one hit path with typed targets and an import order in which
the reducer sees the painters' rectangles. A surface is converted when it is reworked anyway; the
steps, in order, are: write down what the old point-to-cell function returns for each target,
including its fall-throughs; add the view model with its `Target` type, whose names reproduce
today's; add the cell painter and its entry in the cell hit map and point the reducer's mouse rules
at it; write the pixel painter's `hits`, `ops` and `hitOf`; replace the surface's layer, action and
targets in the hit map; delete the twins; and prove nothing moved — the hit digests below and the
three test suites' check names unchanged, the goldens identical to the pixel.

# Testing
%%%
tag := "arch-ui-chrome-tests"
%%%

The chrome is checked at three levels. The stub suite draws frames on a recording backend and
checks the operations and the named targets. A digest golden pins the hit map: for a matrix of
chrome states it probes a grid of window points and records what a press, a drag and a hover would
do there, so a refactor of the hit path must leave every digest unchanged. And golden images of the
real window compare the composed frames with recorded references to within a small tolerance
({ref "arch-testing-gui"}[Scripted GUI Runs]).

# Modules
%%%
tag := "arch-ui-chrome-modules"
%%%

: {api}`Ideil.UI.Layout.Px`, {api}`Ideil.UI.PxFrame`, {api}`Ideil.UI.PxChrome`

  The measured geometry, VS Code's metrics, tiles and the composed layout; how cells and points
  meet; the frame's operations and the status bar.

: {api}`Ideil.UI.PxTitle`, {api}`Ideil.UI.PxSide`, {api}`Ideil.UI.PxTabs`, {api}`Ideil.UI.PxCrumbs`,
  {api}`Ideil.UI.PxGutter`, {api}`Ideil.UI.PxScroll`, {api}`Ideil.UI.ListSlider`

  The window frame's surfaces.

: {api}`Ideil.UI.PxPanel`, {api}`Ideil.UI.PxPanelList`, {api}`Ideil.UI.PxInfo`,
  {api}`Ideil.UI.PxInfoBody`, {api}`Ideil.UI.PxWelcome`, {api}`Ideil.UI.PxWeb`,
  {api}`Ideil.UI.PxImage`, {api}`Ideil.UI.PxDiff`

  The panes' and pages' surfaces.

: {api}`Ideil.UI.PxPick`, {api}`Ideil.UI.PxMenu`, {api}`Ideil.UI.PxDialog`, {api}`Ideil.UI.PxHover`,
  {api}`Ideil.UI.PxFind`, {api}`Ideil.UI.PxHelp`

  The overlays' surfaces.

: {api}`Ideil.UI.UiText`, {api}`Ideil.UI.Codicon`, {api}`Ideil.UI.PxIcons`, {api}`Ideil.UI.IconGap`

  UI font metrics; the generated icon table; file and symbol icons; icon gaps.

: {api}`Ideil.UI.PxTargets`

  Named targets, the targets file and the tooltips.

: {api}`Ideil.UI.VM.Types`, {api}`Ideil.UI.VM.Hit`, {api}`Ideil.UI.VM.CellHit`

  The view models' vocabulary (surfaces, point hits, layers, actions); the GUI's hit map; the cell
  hit map.

: {api}`Ideil.UI.VM.Find`, {api}`Ideil.UI.VM.Help`, {api}`Ideil.UI.CellFind`,
  {api}`Ideil.UI.CellHelp`

  The two view models and their cell painters.
