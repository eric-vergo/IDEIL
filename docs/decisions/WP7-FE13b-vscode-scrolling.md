# WP7-FE13b: scrolling and layout details as VS Code

Spec: the task brief (no block in `docs/PLAN-7.md`), the owner's decisions 78 ("All as VS Code" for the
scrolling details FE12 and FE13 left different) and 85 ("Match VS Code in both" for the two layout details FE9
left different). Status: `docs/status/WP7-FE13b.md`. Models: `docs/decisions/WP7-FE12-pixel-scroll.md`,
`docs/decisions/WP7-FE13-pane-scroll.md`, `docs/decisions/WP7-FE9-point-layout.md`.

## 1. What VS Code does (observed)

The pinned copy (VS Code 1.145.3, lean4 0.0.241, `tests/parity/vscode/`), session `scrollobs`
(`tests/parity/vscode/metrics.mjs`), run three times on 2026-11-13 under the harness's fence and guard (each
`vscode-guard: clean`), window 1440 × 900 points, Default Dark Modern, at zoom 0 (CSS pixels are points). The
raw records are `docs/qa/round8/fe13b-vscode/scrollobs-run{1,2,3}.json`, the screenshots beside them. The CDP
wheel event the harness sends (a mouse wheel, `deltaY` 6 or 7) moves every list and editor by 50 pixels, VS
Code's notch: the distances below are 50 or a multiple of it, never a row.

| # | Case | Observed | Evidence |
|---|---|---|---|
| 1a | the editor at rest, at the top | the view is 777 px for 18 px lines: 43 whole lines and **3 px of line 44 drawn, cut by the view** | `editorRest`, `editor-rest.png` |
| 1b | the Explorer tree at rest | 710 px for 22 px rows: 32 whole rows and **6 px of the 33rd drawn** | `treeRest`, `tree-rest.png` |
| 1c | the Output panel at rest (a log longer than the view) | 103 px view, 18 px lines: **the 6th line drawn in part** | `outputRest` (run 3), `output-rest.png` |
| 1d | the suggestion list at rest | the widget is sized to whole rows (12 × 18 = 216 px): no part row at rest; scrolled, rows are cut at both ends | `suggestRest`, `suggestWheel7` |
| 2a | a press on the partly shown bottom line of the editor | the caret goes there (`Ln 46`) and the editor **scrolls it whole into view** (scroll top 50 → 51, the line's bottom from 778 to 777 = the view's bottom) | `editorPressBottom` (runs 1 to 3) |
| 2b | a press on the partly shown top line | the caret goes there (`Ln 6`) and the line **is scrolled whole into view** (its top −10 → 0) | `editorPressTop2` (runs 2, 3) |
| 2c | a press on the Explorer's partly shown bottom row | the row is selected and its file opens; **the tree does not scroll** (the row stays at 704 of 710 px) | `treePressBottom` |
| 2d | a press on the suggestion list's partly shown row | the item is accepted and the widget closes (no scroll to observe) | `suggestPressBottom` |
| 3a | the suggestion list, 50 px of wheel | **pixels**: the first row at −14 px (row 2 of 18 px rows), the list's rows container at `top: -50px` | `suggestWheel7`, `suggest-wheel.png` |
| 3b | the Output panel, 50 px of wheel | **pixels**: the first line at −14 px | `outputWheel7` (run 3) |
| 3c | the integrated terminal, wheel events | **whole lines**: each event moves the first row by whole rows (579 → 575 → 572 → 568 → 565, 14 px rows), no transform on the rows | `terminal`, `terminal.png` (DOM renderer for the reading: `terminal.integrated.gpuAcceleration` off) |
| 3d | a context menu (custom menu style; the macOS default is the native menu) | the editor's menu of 23 items is 510 px high and fits: no scroll bar, nothing to scroll | `contextMenu`, `context-menu.png` |
| 4a | the Welcome page in a 520 px window, 50 px of wheel | **the whole page scrolls, its top margin and the "Start" heading with it** (the scrolled element is the whole slide, `.gettingStartedSlideCategories`, scroll top 0 → 50) | `welcomeRest`, `welcomeWheel40`, `welcome-rest.png`, `welcome-wheel.png` |
| 4b | the infoview after a goals update | not measured: the lean4 infoview is a web page in a webview, whose scroll position is the page's `scrollTop` in pixels; an update that changes the content above keeps that pixel position (the browser's rule, no row snapping) | — |
| 5a | dragging the side bar's sash, pressed at its edge and 3 px into it, pointer moved 40 px | the side bar grows **by 40 px both times**: the drag is measured from the point pressed | `sideSash` |
| 5b | the same for the sash between two editor groups | **40 px both times** | `groupSash`, `sashes.png` |
| 5c | the same for the panel's sash, pointer moved 40 px up | the panel grows **by 40 px both times** | `panelSash` |
| 6 | the bottom panel's first height in a fresh profile | 292 px in the 900 px window. The workbench's code sets the default to **a third of the workbench's height** (`PANEL_SIZE.defaultValue = … ? r.height / 3 : r.width / 4`, `workbench.desktop.main.js` of the pinned copy); the layout was made at the window's first size, before the harness resized it | `panelFirst`, `panel-first.png` |

## 2. What this differs from in the brief, and why VS Code wins

1. **A press on a partly shown row of a list does not scroll** (2c). The brief expected VS Code to scroll the row
   into view in the lists too; it does so only in the editor (2a, 2b). IDEiL's lists keep their present rule (the
   press acts on the row, nothing scrolls); the editor gets VS Code's reveal.
2. **The suggestion list has no part row at rest** (1d): its widget is a whole number of rows high. IDEiL's
   completion list is sized the same way, so it shows part rows only while scrolled.

## 3. What IDEiL now does

| Case | IDEiL with pixel chrome | Where |
|---|---|---|
| the row a view cuts, at rest | the editor, a diff, a Markdown preview and the infoview: the tile keeps the points of its pane under its whole rows (`PxTile.tail`) and is drawn by operations with one or two rows after its last (`PxTile.rowsAfter`); the tree's view runs down to the OUTLINE section, now at the side bar's bottom (`PxSide.treeTail`); the panel's lists fill the panel's body (`PxPanel.listAfter`); the Welcome page draws its last row cut | `Layout/Px.lean`, `Layout/Cells.lean` (`tailOf`), `PxFrame.lean`, `View.lean`, `PxSide.lean`, `PxPanel.lean`, `PxWelcome.lean` |
| the end of a list | the last row ends at the bottom of the view (`RowScroll.maxOf`): tree, panel lists, infoview, Welcome; the editor keeps its last line's top (`scrollBeyondLastLine`, VS Code's default) | `RowScroll.lean`, `RunTree.lean`, `PanelRows.lean`, `Infoview.lean`, `RunWorkspace.lean` |
| a press on the editor's line shown in part | the caret goes there and the line is scrolled whole into view, by the least distance (`State.revealTextRow`); a whole line does not move | `State/Layout.lean`, `Reduce.lean` (`pressText`) |
| a press on a list's row shown in part | acts on the row, does not scroll (as before; VS Code's lists, 2c) | — |
| the completion list | scrolls by points (`CompletionState.scrollSub`), the row after its whole rows drawn in part while scrolled; a key or a new filter shows whole rows | `Completion.lean`, `RunNav.lean`, `PxHover.lean` |
| the Welcome page | scrolls as one page: the 40 point top margin (and the logo's shift) is part of the first row's travel (`PxWelcome.scrollH`); the wheel scrolls it anywhere on the page (QA10-FE13b01) | `PxWelcome.lean`, `Welcome.lean`, `RunWorkspace.lean` |
| a goals update | the infoview's position in points is kept, the part of a row too, only clamped to the end (`Infoview.clampRows` with the row height) | `Infoview.lean`, `State/Engine.lean` |
| a sash drag | measured from the point where the pointer was pressed (`State.pressPt?`), for the side bar's, the infoview's, the panel's and the groups' sash | `State/Layout.lean` (`sashDragTo`), `Update.lean` |
| the panel's first height | a third of the window's height while no height was set (`State.pointInput`); a dragged height and a session's height in rows are kept | `State/Layout.lean` |

The terminal UI is unchanged: every new path is behind the pixel geometry.

## 4. Choices between real alternatives

1. **The cells of the second row after a tile in the status row.** A tile scrolled by part of a row with a
   pane taller than its whole rows can show parts of two rows under its last. The first lives, as FE12 chose,
   in the canvas row under the area; the second needs a canvas row that the pixel window never shows from the
   grid at those columns. The row under that can be the panel's first body row (shown from the grid), so the
   second row's cells go to the status row, which the pixel window draws in points. The alternatives were a
   taller cell text area (every rule that reads the text's rows, the paging and the reveal, would count the
   row cut by the view) or a taller canvas (C and the live-resize probe). Only the cells move: the formula
   images, the decorations, the gutter marks and the caret of that row are placed by its screen row through
   the tile, which holds the rows after its last (`PxFrame.placeTiles`).
2. **The editor drawn by operations at rest when its pane has a tail.** The canvas's tiles have no clip, so
   a row cut by the view can only be drawn inside a clip: the tile goes through `PxFrame.scrolledOps` at rest
   too. Every frame with pixel chrome changes, hence the one re-baseline of the goldens and the digests.
3. **The OUTLINE section moved to the side bar's bottom.** VS Code's side bar is a split view of panes, so
   the Explorer's view ends at the OUTLINE header and its last row is cut there. IDEiL's side bar is one list
   of rows; the points under all of them are given to the tree, and the OUTLINE rows move down by as much
   (drawn, hit and named there).
4. **`Mouse.nextRow` counts rows.** The hit map's mark for the row under the last whole one became a count
   (0, 1, 2), as a point can now be on the second row after.

## 5. Defaults taken, pending the owner's review

1. **A press on a list's row shown in part does not scroll** (VS Code's lists, observed: 2c), although the
   brief expected it to.
2. **The panel's automatic height follows the window** (a third of its height at every layout while no
   height was set by hand). VS Code takes a third of the workbench once, when the layout is made, and keeps
   that size while the window changes.
3. **The editor keeps its end at the last line's top** (VS Code's `editor.scrollBeyondLastLine`, on by
   default), while the lists end with their last row at the bottom.
4. **The quick pick stays as it was**: its list is a whole number of rows high, as VS Code's quick input
   list, so it shows no row in part at rest.

## 6. Not done here

- **The build output and the Library page's list** still scroll by rows (the brief's item 3 named them with
  the completion list); the feel runner's M2 rows for the completion list, the build output and the Library
  list are not added. The completion list's M2 figures are checked in the stub suite instead (a notch 50
  points, a hundred precise deltas 125, one direction to its end, the same swipe at 120 and 60 Hz travelling
  the editor's distance).
- The infoview's case was not observed in VS Code (a Lean server session; the lean4 infoview is a web page,
  whose position is its `scrollTop`).
