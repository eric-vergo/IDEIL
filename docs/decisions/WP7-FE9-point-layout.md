# WP7-FE9: the GUI's layout in points, on the split view

Spec: `docs/PLAN-7.md` §3.1 FE9; the owner's decisions 3 (points first in the GUI, ported from VS Code's split
view), 25 (a resize follows VS Code's rule in both directions) and 76 ("Let's duplicate vscode behavior": a window
too narrow for every pane clips them, nothing is hidden). It builds on `docs/decisions/WP7-FE8-point-first.md`
(the split-view core and the reversal of round 5's "cells first"). Status: `docs/status/WP7-FE9.md`. Module:
`Ideil/UI/Layout/Points.lean`; tests: `LeanTests/PointLayout.lean`; measurements:
`docs/qa/round8/point-layout/README.md`.

## 1. What is laid out, and how

With pixel chrome, `layout` no longer reads a cell grid. It lays the window out in points with three split views
(`SplitView`, FE8's port of Code-OSS `splitview.ts`) and derives the cells from the result.

| Split view | Views, in order | Rule |
|---|---|---|
| the root row | activity bar (fixed, 48: the 4-point margin and the 44-point card), side bar (Low, at least 170, snap), gap (fixed, 4), editor part (High, at least its groups' minimum), infoview (Low, at least 170), right margin (fixed, 4) | not proportional: a change of the window goes to the High view first, then to the Low views in order |
| the editor groups | left group, right group (each at least 220) | proportional: the groups keep the ratio they were given |
| the editor column | editor card (High, at least 70), gap (fixed, 4), panel card (Normal, at least 77) | not proportional |

The editor part is the editor card from its left edge to the infoview (the infoview is inside the same card).
Its minimum is its groups' 220 points each plus the card's border points (222 with one group, 442 with two, one
less beside the infoview), so "the editor is at its minimum" means every group is 220 points wide. The editor
column runs from the cards' top edge (under the title row, and under the trust banner when it is shown) to their
bottom edge (over the status area).

**The cells follow.** Each pane gets the columns that fit in its points (`⌊points × 100 / cell⌋`; the side bar's
are rounded, because it is drawn in points and has no tile), each group likewise, the editor the text rows that
fit in its card under the tab strip and the breadcrumbs, the panel the rows that fit under its header. What is
left over (less than one cell) is a padding inside the pane. The reducer's grid is the sum:
`cols = side bar + editor + infoview`, and the rows of the command bar, the banner, the tab strip, the
breadcrumbs, the text, the panel, the find bar, the message line and the status bar. So the grid is a result of
the layout, and `State.cols` and `State.rows` only cache it (`PxFrame.gridFor`).

**A function of the state and a size.** The split views are rebuilt for every layout from the sizes the state
holds (`LayoutPrefs.sidebarPt`, `infoPt`, `panelPt`, `splitProp`) and a window size in points
(`State.pointInput`, `Layout.Points.panes`); nothing else is read. `PxFrame.sized s w h` gives the state laid out
for any `w × h` rectangle, which the theme designer's preview will use.

**Gone from the GUI path**: `PxFrame.fitGrid` and its search for a grid that fits; the rule that a pane's points
count only while its cells equal the cell preference; `Layout.splitEven`; `PxLayout.fits`; a grid forced on the
layout by a script (`Backend.scriptGrid`); the hiding rules of the cell layout (side bar under 100 columns,
infoview under 57, panel under 12 rows, no split under 80 editor columns, the infoview yielding to a split). The
terminal keeps all of them: `Layout.compute` is unchanged in what it computes, and its placement code is now
shared with the point layout (`Layout.place`, `Layout.belowTop`).

## 2. Choices between real alternatives

1. **Rebuild the split views each layout, or keep `SplitView` values in the state.** Code-OSS keeps its split
   views alive and mutates them. Keeping three of them in `State` would make the layout depend on their history
   and on the order of events, and the session, the config and every test fixture would have to build them.
   Rebuilding from the pane sizes gives the same result, because a change of size goes to the High view first
   and that view has no maximum: after any layout it holds whatever the others leave, or sits at its minimum, so
   "the previous layout" is known from the Low views' sizes alone (`Layout.Points.rowOf`). For that to hold, the sizes a layout gives must become the panes' sizes,
   which `State.syncPanePts` does once a frame (§4, 1). A rebuilt split view whose sizes already fill the
   window with every view inside its limits is the answer as it stands, and `SplitView.layout` is not run on it
   (`Layout.Points.laidOut`): `layout` is called many times a frame, and this is the case of every frame in
   which no pane gives way.
2. **Sash drags through the split view.** The four sashes (side bar, infoview, split, panel) used to have four
   hand-written rules. They now run `SplitView.dragStart`, `dragTo` and `dragEnd` (`State.sashDragTo`), with the
   drag kept in `State.sash?` from the first motion to the release, so limits, the order in which neighbours give
   way and the side bar's snap are Code-OSS's. The split views are rebuilt for each motion as in 1; the drag
   carries the sizes from its start, as Code-OSS's `ISashDragState` does.
3. **Where a drag starts.** Code-OSS measures a drag from the pointer's position at the press. IDEiL's reducer
   learns of a press as a cell, not a point, so the drag starts at the pane's edge and the edge comes under the
   pointer on the first motion (at most a few points: the sash's width). It was the behaviour before, and it makes
   a scripted drag to a point give an exact width.
4. **The trust banner** is a fixed band above the cards, part of their top edge (`Layout.cardsTop`), as VS Code's
   banner part is a fixed view above the workbench's row. The side bar's rows are counted from the same edge.
5. **The scripted grid.** A script's `resize <cols> <rows>` used to force that grid on the layout while the
   window kept its size, so the cell scripts of the smoke suite (written against a 140 × 40 grid, their cells
   pinned by stub tests) stayed valid when a panel opened. A grid derived from the window cannot be forced. The
   alternatives were to rewrite those scripts' cell steps as named targets, or to turn the rule round: the shell
   sizes the window again for the script's grid whenever the layout derives another one
   (`Backend.setGrid`, until a `resize … pt`). The second was taken: every cell script keeps its meaning, the
   layout drawn is the real one, and only scripted runs are affected. Found by the smoke suite: without it two
   flows failed and three others clicked one row off without failing.

## 3. Behaviour against VS Code

FE3's measurement (`docs/qa/round8/parity/VSCODE.md`, M1): the width 1500 → 600 points, the editor text's x moves
0 points with the caret at column 5 and at column 200; the side bar keeps its 300 points until the left editor
group reaches 220 points, then shrinks to 170.

IDEiL, by the stub shell's own frames (`LeanTests/PointLayout.lean`) and by the frame traces of hidden instances
(`docs/qa/round8/point-layout/README.md`):

- 1500 → 600 points in 10-point steps, the caret at column 5 and at column 200: document column 0 is drawn at the
  same x in all 90 frames, the horizontal scroll and the side bar's width do not change, and growing back gives
  the first frame's layout.
- Two groups and a 300-point side bar (FE3's setup, where the infoview is a second editor group): the side bar
  keeps 300 points until the editor part is at its minimum of 442 points (window 798), gives way down to 170
  (window 668), and below that the panes run past the window's right edge. The split stays even, so the right
  group's left edge moves at half the drag, as in VS Code. VS Code's own thresholds are about 20 points lower
  because its workbench has no margins and gaps between the parts.
- With IDEiL's infoview (a part of its own, which VS Code does not have): both Low views keep their widths until
  the editor part is at its minimum, then the side bar gives way to 170, then the infoview to 170, then the
  panes overflow. The order is Code-OSS's (FE8's tests pin it).
- FE4's two measured cases (`docs/qa/round8/resize-scroll/README.md`, "What still moves") are gone: the side bar
  is not hidden at 750 points, and the right group's text no longer jumps at about 810 points.

## 4. Defaults taken, pending the owner's review

Each follows VS Code where VS Code has the behaviour; the alternative is named.

1. **A pane that gave way keeps its smaller width when the window grows again**; the editor takes the room. VS
   Code's split views keep their views' sizes from one layout to the next, and decision 76 asks for its
   behaviour. Alternative: remember the width the user chose and return to it.
2. **A sash drag can hide the side bar.** Dragged more than half its minimum (85 points) below 170, the side bar
   snaps shut, and opens again when the pointer comes back in the same drag; it reopens later at the width it
   had when the drag began. Before, the drag stopped at 170. The same rule applies when the infoview's sash is
   dragged far to the left: the editor part goes to its minimum, then the side bar to 170, then it snaps shut.
   Alternative: no snap (the infoview has none, by the plan's table).
3. **The side bar is never narrower than 170 points**, whatever set its width (the keyboard, the config, a small
   editor font). Before, only a drag had this minimum; 28 cells of a 6-point cell were 168 points.
4. **Nothing is hidden for lack of room, and a split is never refused** (decision 76). In a 640-point window with
   two groups, the infoview and the side bar, every pane is shown at its minimum and the editor card runs past
   the right edge. The messages "Sidebar needs at least 100 columns", "Split needs at least 80 editor columns" and
   "The panel needs at least 12 rows" no longer come up in the GUI for lack of room; the terminal is unchanged.
5. **The panel's automatic height** (no height chosen yet) is a third of the window counted in 18-point rows, at
   most 10 rows, at every editor font size. Before, it was a third of the grid's rows, so it changed with the
   font. Alternative: VS Code's plain third of the window, without the 10-row cap.
6. **The banner is shown at any window size** in the GUI; the terminal keeps its rule (the window keeps 8 rows).

## 5. What changed on screen: digests and goldens

Compared probe by probe with main's test binary (`IDEIL_B5_HIT_DUMP`), 27 of the 33 pinned scenes of
`tests/b5/hit-digests.txt` are identical. The six that differ:

| Scene | Difference | Why |
|---|---|---|
| `split`, `web-side`, `split-panel-infoview` | the right group has one more column (81 for 80; 61 for 60); the border's x and every card are unchanged | each group gets the columns that fit in its points; the old layout gave an even split equal cell counts |
| `zoom-out` | the side bar card is 170 points wide, not 168, and the editor card starts 2 points further right | §4, 3 |
| `min-window`, `min-window-find` | the side bar is shown in the 640-point window | §4, 4 |

The goldens: four of the nine compare at 0 px. The five shots with two editor groups differ by that one column
(the current line's highlight reaches 7 points further right; in `v3_6_find` the find widget, placed against the
text area's right edge, is 7 points further right too) and are re-baselined in one commit that says so.

## 6. Not verified

- VS Code's own behaviour below the side bar's 170 points, the snap on a sash drag and the infoview-sash case of
  §4, 2 are read from Code-OSS at `ba311972` through FE8's port, not measured on the pinned copy.
- A visible window and real pointer input: every measurement is from hidden instances and the stub shell.
