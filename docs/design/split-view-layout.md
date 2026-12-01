# Split-view layout

How IDEiL decides where every pane goes. In the GUI with pixel chrome the panes are laid out in points
by a port of VS Code's split view, and the reducer's cell grid is derived from the result; the terminal
UI runs the same split views in cells after choosing which panes it shows. This note also covers the
split editor (two editor groups), the pane sizes kept in points across zooms and sessions, the
draggable boundaries (sashes), and composed frames embedded in the composed frame.

Where it lives: `Ideil/UI/Layout/SplitView.lean` (the split view), `Ideil/UI/Layout/Points.lean` (the
GUI's three split views and the cells derived from them), `Ideil/UI/Layout/Cells.lean` (the cell
layout, `Layout.place`, the terminal's split views, `Layout.compose`), `Ideil/UI/Layout/Px.lean`
(`PxLayout`, `PxTile`), `Ideil/UI/State/Layout.lean` (`layout`, `State.pointInput`,
`State.syncPanePts`, `State.sashDragTo`, `State.savedPanes`), `Ideil/UI/RunSplit.lean` (the split
editor), `Ideil/UI/RunBounds.lean` (boundary presses, the command bar, the UI config),
`Ideil/UI/PxFrame.lean` (`gridFor`, `sized`, `Embed`, `screen`), `Ideil/UI/Draw/Embed.lean` (the theme
designer's embed), `Ideil/UI/SessionText.lean` and `Ideil/UI/Session.lean` (sessions).

## The problem

1. While a window edge is dragged, a pane's left edge, and the text in it, must not move unless a pane
   to its left changes size. The side bar keeps its width until the editor has reached its minimum, as
   in VS Code.
2. A split of the editor keeps its ratio at any window size, and a ratio the user dragged survives
   resizes and sessions.
3. Pane sizes are those the user set, in points, whatever the editor font's zoom: a zoom changes the
   cells, not the panes.
4. The terminal UI cannot draw a pane past its last column, so it must decide which panes to show,
   and every pane it shows must be whole.
5. The reducer works in cells (every key, hit and drawing rule of both front ends reads cell
   rectangles), so the GUI's point layout must yield a cell grid consistent with its points.
6. The theme designer must show the app's own composed frame inside the window's frame.

## The design

### The split view

`SplitView` (`Ideil/UI/Layout/SplitView.lean`) is a row or a column of views, each with a minimum, an
optional maximum, a layout `Priority` (`low`, `normal`, `high`), a snap flag and a size. It is a port of
Code-OSS `src/vs/base/browser/ui/splitview/splitview.ts` (`SplitView.layout`, `resize`,
`distributeEmptySpace`, `relayout`, `resizeView`, `setViewVisible`, `distributeViewSizes`,
`saveProportions`, `onSashStart`, `onSashChange`, `findFirstSnapIndex`, `ViewItem.setVisible`,
`LayoutPriority`) and of `pushToStart` / `pushToEnd` from `src/vs/base/common/arrays.ts`, with the part
limits and priorities from `src/vs/workbench/browser/layout.ts` and the parts under
`src/vs/workbench/browser/parts/`, commit `ba311972`, MIT licence (`docs/THIRD-PARTY.md`, "VS Code
layout and scrolling logic (ported)"). The unit is the caller's: points in the GUI, cells in the
terminal.

- **Not proportional** (the workbench grid's root row and editor column): a new container size goes
  to the views in priority order, `high` first and `low` last, each clamped to its limits. So on a
  window resize the editor (High) takes the whole change, and the side bar and the infoview (Low) keep
  their widths until the editor is at its minimum.
- **Proportional** (the editor-group grid): each view keeps the share it had when the proportions were
  last saved (after a sash drag, a `resizeView`, a show or hide), rounded and clamped; what rounding
  and clamping leave over goes out by priority.
- **Snap** applies to sash drags only: dragging a snap view more than half its minimum below that
  minimum hides it (its size cached), and dragging back shows it. `layout` never hides a view; below
  the sum of the minimums the views overflow the container.
- **Sash drags**: `dragStart`, `dragTo`, `dragEnd` (Code-OSS's `ISashDragState`: the drag carries the
  sizes from its start, and each motion resizes both sides of the sash by the pointer's travel, in
  priority order, the delta clamped to what both sides allow).

Two choices differ from the original in form, not in result. **Sizes are natural numbers and
proportions exact**: Code-OSS saves `size / contentSize` in floating point and lays out
`Math.round(proportion × size / total)`; here the saved proportion of a view is its size at the time
of saving, so a new size is the exact rational `w × size / Σ w`, rounded half up. The two agree except
where floating point would round differently at an exact half, and the exact form makes "a
proportional layout depends only on the proportions and the size" an equation that is proved (below).
**Every function is total and structurally recursive**: lists and folds, one structurally recursive
scan (`firstSnapIndex`), no `partial` and no loop with an exit condition, so properties can be stated
and proved about these definitions; a split view has at most six views, so lists cost nothing that
matters. Not ported: the Alt-drag that resizes both sides of a sash, sash enablement and the DOM.

The part table (`SplitView.Part`): activity bar fixed; side bar Low, at least 170, snap; editor High,
at least 220 × 70; infoview Low, at least 170 (as VS Code's secondary side bar); panel Normal, at least
77 high; an editor group at least 220 across.

### The GUI's layout in points

With pixel chrome, `layout` (`Ideil/UI/State/Layout.lean`) lays the window out with three split views
(`Layout.Points`) and derives the cells from them:

| Split view | Views, in order | Rule |
|---|---|---|
| the root row (`Points.row`) | activity bar (fixed: the 4-point margin and the 44-point card), side bar (Low, 170, snap), gap (fixed, 4), editor part (High, at least its groups' minimum), infoview (Low, 170), right margin (fixed, 4) | not proportional |
| the editor groups (`Points.groups`) | left group, right group (each at least 220) | proportional |
| the editor column (`Points.column`) | editor card (High, at least 70), gap (fixed, 4), panel card (Normal, at least 77) | not proportional |

The editor part runs from the editor card's left edge to the infoview (which sits inside the same
card). Its minimum (`Points.editorMin`) is its groups' 220 points each plus the card's border points
(222 with one group, 442 with two, one less beside the infoview), so "the editor is at its minimum"
means every group is 220 points wide. Since the groups' split view is nested in the row with that
minimum, the side bar gives way before any group goes under 220, and the right group's left edge
moves at half the drag of an even split, as in VS Code, without jumping. The editor column runs from
the cards' top edge (under the title row, and under the trust banner when shown, `Layout.cardsTop`) to
their bottom edge (over the status area).

**Nothing is hidden for lack of room.** Below the sum of the minimums the panes run past the window's
right edge and are clipped there, as VS Code's workbench is; a split is never refused in the GUI
(`State.splitRefused?` returns none with pixel geometry). The side bar is hidden only by the user
(a toggle, or a sash drag far enough below its minimum to snap).

**A pure function of the state's sizes and a window size.** The split views are rebuilt for every
layout from the sizes the state holds (`LayoutPrefs.sidebarPt`, `infoPt`, `panelPt`, `splitProp`, and
the panel's automatic height) and a window size in points (`State.pointInput` → `Points.Input`,
`Points.panes`); nothing else is read. Code-OSS keeps its split views alive between layouts, but the
rebuilt view is the same: a change of size goes to the High view first and that view has no maximum,
so after any layout it holds whatever the others leave, or sits at its minimum. "The previous layout"
is therefore known from the Low views' sizes alone (`Points.rowOf`, `Points.columnOf`), provided the
sizes a layout gives become the panes' sizes, which `State.syncPanePts` does once a frame.
`SplitView.laidOut` returns a rebuilt split view unchanged when its sizes already fill the container
with every view inside its limits, which is the case in every frame in which no pane gives way;
`layout` is called many times a frame. `PxFrame.sized s w h` gives the state laid out for any
`w × h` rectangle, which the theme designer's preview uses.

**The cells follow** (`Points.cells`). Each pane gets the columns that fit in its points
(`⌊points × 100 / cell⌋`, the cell size in hundredths of a point; the side bar's rounded, since it is
drawn in points and has no tile), each group likewise, the editor the text rows that fit in its card
under the tab strip and the breadcrumbs, the panel the rows that fit under its header. What is left
(less than one cell) is padding inside the pane. The grid is the sum: `cols = side bar + editor +
infoview` and the rows of the command bar, the banner, the tab strip, the breadcrumbs, the text, the
panel, the find bar, the message line and the status bar. So the grid is a result of the layout;
`State.cols` and `State.rows` cache it (`PxFrame.gridFor`). `Layout.place` and `Layout.belowTop`, the
code that places the rectangles once the sizes are known, are shared with the terminal, and
`Layout.compose` then places the cards and tiles at their points (`PxLayout`).

**The scripted grid.** A script's `resize <cols> <rows>` asks for a cell grid while the GUI derives
its grid from the window. When the layout derives another grid (a panel opened), the shell sizes the
window again for the script's grid, a few times at most (`Backend.setGrid`, `scriptGrid` in
`IdeilGui/Raylib.lean`), until a `resize … pt` step. Every cell script keeps its meaning, and the
layout drawn is the real one; only scripted runs are affected.

### Pane sizes in points

With pixel chrome the points are the truth and the cells follow (`State.syncPanePts`, each frame).
After a zoom (the cell size changed since the last sync, `State.paneCell`) the cells are recomputed
from the points. Otherwise a change of the cells (a key, a double click, the config, the session) sets
the points, and points not known yet come from the cells. Then the sizes the point layout gave are
kept as the panes' own, as VS Code's split views keep their views' sizes from one layout to the next:
a side bar that gave way to a narrow window stays at that width when the window grows again, and the
editor takes the room.

The side bar is never narrower than 170 points (`Layout.minSidebarPt`), whatever set its width. The
panel's automatic height (no height chosen yet) is a third of the window's height at the first layout
with a window geometry, and the layout's height after that (`State.panelAutoPt`), as VS Code takes a
third of the workbench when its layout is made and its grid keeps the size while the window changes. A
height set by dragging (`panelPt`, `panelRows`) is kept; the automatic height is not saved.

**Saved sizes.** The UI config and the session store points (`sidebarWidthPt`, `infoWidthPt`,
`panelHeightPt`). The UI config also writes the cells at the default editor font, Menlo 12
(`State.savedPanes`), so a terminal reads the same sizes whatever the zoom. A session writes no cell
keys: it writes the split as the two groups' widths when it was saved (`splitRatio = <left> <right>`, of
which only the ratio counts), and the terminal derives its cells from the points at Menlo 12's cell
(`Session.cellW`, `Session.cellH`). The split as two widths rather than a fraction keeps the exact
proportions `SplitView.saveProportions` keeps, reads back to the same numbers, and needs no decimal
format. The reader also takes the form with cell keys (`Session.ofOld`): a point key wins, a cell key
alone becomes points at the default cell, `panelRows = auto` is the automatic height, and a split
written as a right group's width keeps that width in points (`Session.splitPt`) until a layout gives it
proportions. The file's `version` stays 1, because a file of another version is set aside by every
reader of version 1, and the form with points only drops optional keys. The UI config is written by
`State.configKick` 2 s after the last change, or at once on quit.

### Sashes

The four sashes of the GUI (side bar, infoview, the groups' border, the panel's top edge) run
`SplitView.dragStart`, `dragTo` and `dragEnd` through `State.sashDragTo`, with the drag kept in
`State.sash?` from the first motion to the release, so limits, the order in which neighbours give way
and the side bar's snap are Code-OSS's. The drag is measured from the point where the pointer was
pressed (`State.pressPt?`), as VS Code's sash is: a press beside the border's exact point does not make
the border jump to the pointer. `pointSashOf` names each sash's split view, index and the offset from
the view's end to the point the pointer holds. A drag that moves the side bar more than half its
minimum (85 points) below 170 snaps it shut; dragging back in the same drag shows it, and it reopens
later at the width it had when the drag began. The infoview does not snap. The OUTLINE section has a
sash of its own inside the side bar (`LayoutPrefs.outlinePt`, `State.outlineClamp`: at least its header
and one row, leaving the tree its header and one row).

**Hits and resets.** In the GUI the hit on the side bar's and the infoview's border takes a cell more on
each side (`Layout.hit … wide`, `Layout.wideBorder?`), used only by the border press
(`State.boundaryMouse`) and the pointer shape (resize-ew over the borders, resize-ns over the panel
header); text, tree and infoview presses keep the narrow hit. A double click on a border resets it:
side bar 28 columns, infoview 40, the panel to its own rule; on the groups' border it evens the groups
(VS Code's `workbench.action.evenEditorWidths`). While dragged, the border is drawn thick in the
accent colour.

### The split editor

Two editor groups side by side in both front ends (`Ideil/UI/RunSplit.lean`). `State.docs` and
`State.active` are always the focused group's tabs; the other group waits in `State.other?`
(`EditorGroup`), and `State.focusGroup` swaps the two (`State.swapped`) and emits `.docSwitched`, so
every handler that works on "the tabs" works on the focused group and the engine and the infoview
follow the focused group without knowing about groups. `activeGroup` says which side the focused group
is on. The layout gives the focused group's rectangles in `gutter`, `text`, `tabBar`, `breadcrumbs`
whichever side it is on, and the other group's in `gutter2`, `text2`, `tabBar2`, `breadcrumbs2`; the
other group is drawn from `State.inactiveLook`.

**The same file is never open in both groups.** Opening a file that the other group shows focuses that
group (`State.toGroupWith`). One `EditorDoc` per path keeps one buffer, one undo history, one dirty flag
and modification-time policy, one diagnostics set and one text sent to the engine. Two copies would
disagree after the first edit, and one buffer shared by two tabs would need a document indirection at
every place that modifies a document. A Markdown preview beside its source is the intended way to see
one file twice. So **Open to the Side moves** the tab (`openInOtherGroup` → `moveTabToOther`) where VS
Code duplicates it; with no split and a single tab, the source group keeps a blank tab.

A new group starts with one blank untitled tab (not dirty, no engine), which a file opened there
replaces. `joinEditors` puts the other group's tabs after the focused group's. A group left without
tabs closes. A press in the other group focuses it and the same event is handled there, so a press on a
tab of the unfocused group focuses it and starts the tab drag in one press; the wheel there scrolls it
without moving the focus (`scrolling.md`); a tab released over the other group moves there. Sessions
record each tab's group, and the split is rebuilt at startup. In the terminal a split needs 80 editor
columns (`Layout.splitMinCols`) and each group at least 30; the infoview yields to a split that would
not fit beside it, while the preference is kept.

### The terminal on the same split views

The terminal's layout (`Layout.computeBase`) first chooses the panes it shows, by thresholds of the
preferences: the infoview where `cols ≥ infoWidth + 17` (`infoFits`), the side bar where it fits beside
the infoview at its width (`sidebarFits`, at least 100 columns), the split where the editor keeps 80
columns, the panel where it keeps its rows. A cell past the last column does not exist, and a pane cut
there would lose its right border, its scroll bar and its text's ends with nothing saying so; hence
the choice before the layout. Then it lays out only the panes shown, by the same `SplitView` in cells:

| Split view | Views | Rule |
|---|---|---|
| the row (`cellRow`) | side bar (fixed), editor (High, at least 30, or `gutterCols + 20` beside the side bar), infoview (Low, at least 20) | the infoview gives way before the editor goes under its minimum; where even the minimums do not fit, the editor has what is left |
| the editor groups (`cellGroups`) | left, right (each at least 30), proportional | the preference `(ew − want, want)`, or half |
| the column (`cellColumn`) | editor (High, at least the tab bar and 3 rows), panel (Normal, at least 2) | the panel is cut to the room over the editor's minimum, hidden under 2 rows |

`Layout.place` then places every rectangle. Every pane shown is whole.

### Composed frames embedded in the composed frame

`PxFrame.screen s scr l embeds` composes the host frame and places each `Embed` in it. An embed names a
preview rectangle in window points (`x y w h`), the top-left of the host cell rectangle (`col row`),
and a frame: a composed frame (chrome from (0, 0), tiles indexing its own cells) or a plain cell frame.
For each embed:

1. its cells are written into the host grid from `(col, row)`, inside the host cell rectangle only
   (`blitCells`);
2. the host's tiles are cut around the host cell rectangle, at most four pieces a tile (rows above,
   columns left and right, rows below), each drawn where the tile drew those cells (`cutTile`);
3. its ops before its own `.tiles` marker go just before the host's marker, and the rest just after it,
   each run moved to the preview's origin (`ChromeOp.translate`) and wrapped in its own `clip` /
   `unclip` to the rectangle (`opRuns`, `clipRun`); the host's pixel elements, decorations, borders,
   overlays and caret stay over it;
4. its tiles are appended after the host's, moved by `(x, y)` and re-based to `(col, row)`
   (`embedTiles`).

The host cell rectangle's extent is computed from the preview's points and the host's cell size,
rounded **up** and cut at the grid's edge (`hostRect`): rounding down would leave the host's last partly
covered column or row in a cut piece, drawn over the preview's edge. Cells and tile sources beyond the
rectangle are cut off rather than refused, so a caller's rounding never writes into host cells outside
the hole. A run with no ops gets no clip pair. A frame without tiles is its whole canvas at the origin,
and one without a `.tiles` marker has every op over the cells, the same rules the C replay applies to a
window frame (`c/ideil_gui_px.c`), so a plain cell frame embeds as one tile. Only cells, tiles and
chrome are taken from an embed: its decorations are already ops, and images, formula bitmaps, web views
and a text cursor belong to the host. With no embeds, every step adds nothing and the frame is the same
value. The theme designer's preview is the one user (`Draw.designerEmbed`, `designerEmbeds`; see
`theme-designer.md`).

## Alternatives considered

- **Cells first, with the GUI's chrome composed from a uniform grid** and the pane widths in points
  followed only while the cells equal the preference, plus a search for the grid that fits the window.
  Rejected: a pane's edge then depends on the cell rounding of every pane, so panes and text move in
  steps during a drag, and hide rules of the cell layout fire at thresholds VS Code does not have.
- **Keeping three `SplitView` values in the state**, as Code-OSS keeps its split views. Rejected: the
  layout would depend on the history of events, and the session, the config and every fixture would
  have to build them; rebuilding from the sizes gives the same result (above).
- **Hiding snap views while the row overflows** (a fitted layout that hides the lowest-priority snap
  view first and shows it again when there is room). Rejected for the GUI in favour of VS Code's
  overflow and clip, and not needed by the terminal, whose thresholds hide its panes before anything
  overflows; using it there would change the widths at which the terminal hides its side bar.
- **Starting a sash drag at the pane's edge** (the reducer learns a press as a cell): rejected for VS
  Code's rule, measured from the pressed point.
- **A remembered "chosen" width that a pane returns to** after it gave way to a narrow window. Rejected
  for VS Code's behaviour (a split view keeps its views' sizes).
- **Two `EditorDoc`s for one file in two groups**, or one buffer shared through a document indirection
  (see the split editor above).
- **Writing cells beside points in the session**: two copies of one size can disagree, and the points
  are the truth. **A new session version**: readers of version 1 set a file of another version aside.
- **Rounding the embed's host cell rectangle down**, or refusing a grid larger than it (see above).

## Measurements

Where a figure below names no machine or no date, it was not recorded.

The full tables are in `docs/measurements/vscode-parity.md` and `docs/measurements/live-resize-flicker.md`.

**VS Code** (the pinned VS Code 1.145.3 driven by the parity harness on an Apple M2 Ultra, display
2560 × 1440 at 1× and 120 Hz, window 1440 × 900 points, November 2026; `window.resizeTo` from the page
in 91 steps of 10 points from 1500 to 600 points, the side bar at 300 points, the lean4 infoview open as
a second editor group, five runs): the editor text's x moved 0 points with the caret at column 5 and at
column 200 while the side bar kept its width; the side bar kept 300 points until the left editor group
reached 220 points (window 770 to 780), then shrank to 170. A sash dragged 40 pixels resizes by 40
pixels whether pressed at its edge or 3 pixels into it.

**IDEiL** (hidden background instances at 1 pixel a point, cell 7.00 × 18 points, the frame trace,
the window's right edge moved from 1500 to 600 points in 90 steps 8 ms apart inside the event dispatch
as AppKit's live resize does, load average 7 to 13, November 2026): with the caret at column 5 the
text's x was 291 points in all 90 live frames; with the caret at column 200 the text's x and the
horizontal scroll were the same in every frame. With two groups the side bar kept 196 points until the
editor part reached its 442 points (window 694), then went 192, 182, 172 to 170 (window 660), the right
group's text moving 5 points for every 10 of the drag; below 668 points the panes ran past the window's
edge. With IDEiL's infoview at 280 points both Low views kept their widths down to a 753-point window,
then the side bar went to 170 (window 750 to 720), then the infoview to 170 (to 617); at 600 points
the editor card ended 17 points past the window's edge. VS Code's two-group thresholds are about 20
points lower at the same side bar width because its workbench has no margins or gaps between the parts.
One layout takes about 2 µs when no pane gives way and 5 µs when panes do (`LeanTests/PointLayout.lean`
prints it).

## What is tested and what is proved

Proved (in `proofs/`):

- `proofs/IdeilProofs/UI/Layout/SplitView.lean`: `layout_inLimits` and `laidOut_inLimits` (after a
  layout every view is within its limits, from the starts the app builds: `Starts`), `layout_contentSize`
  and `laidOut_contentSize` (the views fill the container whenever it is between the sums of the
  minimums and maximums; below the minimums the overflow is not covered), `layout_layout_proportional`
  (a proportional split view laid out to one size and then another has the sizes of a layout to the
  second size at once), `proportionalOf_proportioned`, `groups_inLimits` (the GUI's two groups are each
  at least 220 after every layout), `clampSize_mem`, and `setViewVisible_inLimits`,
  `resizeView_inLimits` (ported API that only the tests call). Sash drags, and the rule that a window
  resize changes only the High view while it is within its limits, are not proved; they are tested.
- `proofs/IdeilProofs/UI/Layout/Cells.lean`: `place_split_columns`, `place_split_gutter`,
  `place_split_text_disjoint` (in the terminal's split, the groups and the border tile the editor's
  columns, gutter and text tile each group, and no cell is in both text areas or in a text area and the
  border), under hypotheses on the right group's width.
- `proofs/IdeilProofs/UI/Layout/Rect.lean`: `contains_iff`, `contains_of_isEmpty`, `pxContains_iff`,
  `pxContains_of_isEmpty` (what a rectangle contains; an empty one, a hidden pane's, contains nothing).

Tested:

- `LeanTests/SplitView.lean`: the workbench row on a resize, two groups nested in the row, sash drags
  (limits, snap, cached size, showing by dragging), hide and show, `resizeView`, `distributeViewSizes`.
- `LeanTests/PointLayout.lean`: through the stub shell's own frames, a resize keeps the text where it is,
  who gives way and in which order, the groups' ratio, growing back, sash drags in window points, the
  overflow, the panel's automatic height.
- `LeanTests/CellLayout.lean`: the terminal's rules over every width and height in a range, no rectangle
  past the grid at any width from 0 to 260 columns, pinned geometries; `tests/pty/test_editor.py`
  (`test_narrow_terminal_panes`) drives the narrow cases on the real binary.
- `LeanTests/SessionPoints.lean`: the form with cell keys loads
  (`tests/fixtures/session/old-terminal.session`, `old-gui.session`), the points-only form round-trips, a split's ratio survives a session into a window
  of another width.
- `LeanTests/SplitEditor.lean`, `tests/scenarios/85_split_editor.txt`, `tests/gui/split_mouse.txt`,
  `tests/gui/split_border.txt`: the split editor in both front ends.
- `LeanTests/BoundsCommandBar.lean`, `tests/scenarios/64_boundaries.txt`, `LeanTests/OutlineSash.lean`:
  boundary presses, wide hits, resets, pointer shapes, the OUTLINE sash.
- `LeanTests/PxEmbed.lean`: an embed's cells, ops, tiles and edge cases; without embeds the frames are
  pinned by `LeanTests/PixelHitPath.lean`'s digests.
- `tests/gui/point_layout_mouse.txt`: the point layout driven in the GUI.
- `scripts/parity.sh` (metric M1's layout row, `vscode-parity.md`): document column 0 does not move
  while the side bar keeps its width, gated on every run of the feel set.

## Known limits

- VS Code's own behaviour below the side bar's 170 points, the snap on a sash drag and the infoview's
  sash case are taken from Code-OSS's source through the port, not measured on the pinned copy.
- Floating-point rounding at exact halves (Code-OSS) and exact rounding (IDEiL) were not compared on
  real numbers.
- In a window narrower than the sum of the minimums the panes are clipped at the window's edge; the
  editor card's right part, the infoview or the right group can be out of view.
- IDEiL has two editor groups at most, side by side; no vertical split and no third group.
- IDEiL does not show one file in both groups (Open to the Side moves the tab).
- The panel's automatic height is taken at the first layout and then kept; a much larger window later
  does not enlarge it.
- Every layout measurement is from hidden instances and the stub shell; a visible window under real
  pointer input is exercised only by the live-resize checks (`live-resize.md`).
