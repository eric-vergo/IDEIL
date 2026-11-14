# WP7-FE18: the OUTLINE section, the key reference and the scratchpad scroll by points

Spec: the task brief (no block in `docs/PLAN-7.md`); the owner's decisions 48 (the wheel), 78 ("All as VS Code"
for scrolling details) and 83 (smooth scrolling, off by default). Status: `docs/status/WP7-FE18.md`. Tests:
`LeanTests/OutlineHelpScratch.lean` (`IDEIL_FE18_ONLY=1`). Models: `docs/decisions/WP7-FE13-pane-scroll.md`,
`WP7-FE13b-vscode-scrolling.md`, `WP7-FE17-smooth-scrolling.md`.

## 1. What IDEiL now does

FE17's table of the GUI's scrolling surfaces left three on rows besides the terminal and the menus. With pixel
chrome they now scroll by points, through the shared wheel path (`State.wheelRows` with one point a unit: a notch
50 points, Option five times that, a precise delta 1.25 points a point, so the same swipe travels the same
distance at 120 and 60 Hz):

| Surface | Position | Drawn by | A press on the row shown in part | Slider |
|---|---|---|---|---|
| the OUTLINE section | `outlineScroll?` rows of 22 points + `State.outlineSub` points (`Chrome.outlineSub` shows it; the wheel's position only, following the cursor is whole rows) | `PxSide.sidebarOps`: the symbol rows moved up, the row after them (`PxSide.outlineAfter?`) in part, cut at the section's rows (`PxSide.outlineBody`) | the hit map's `Mouse.nextRow` (`PxSide.nextRow?` / `outlineRowAt?`), the reducer jumps to that symbol | new: `PxSide.outlineThumb?`, drawn while the pointer is over the section, at the exact share of the position |
| the key reference | `helpScroll` rows of 22 points + `State.helpSub` points; its end `VM.Help.pxMax` (the last row ends at the list's bottom) | `PxHelp.ops`: the rows moved up by the position (`PxHelp.offsets`) | rows are not targets (a press inside stays inside); the row under the pointer is the hovered one (`PxHelp.rowAt?`) | the page's own, now at the exact share of the position |
| the scratchpad | `ScratchState.scroll` rows up from the newest + `scrollSub` hundredths of a point (`subShown`), rows of the cell height | the cells drawn one row taller (`View.renderCells`, `View.scratchSub`): the window one row longer over the body and the input line's row, the input line in the row under the panel; `PxPanel.scratchOps` draws the window moved and the input line at its place | `PxPanel.scratchNextRow` in the hit map, `ScratchState.rowAt` with `next` | none (as before) |

Keys and jumps keep whole rows: the key reference's arrows and pages (clamped to the pixel end), the scratchpad's
Page Up / Down, a run, a clear; the OUTLINE section following the cursor. Smooth scrolling (`smoothScrolling` on)
eases a notch over each through the surface's own wheel arm (`RunSmooth.easedSurface`, `scrollMark`). The frame
trace's `lp` gives each surface's position (the scratchpad counted down from its oldest row, as the others). The
terminal UI is unchanged: every new path is behind the pixel geometry; its sub fields stay 0.

## 2. Choices between real alternatives

1. **The scratchpad's window drawn by tile operations over its tile at rest**, not by moving the panel tile
   (`PxTile.dy`, the build output's path). The scratchpad's input line sits under its rows and must stay in place;
   moving the tile moves every row under its fixed top rows, and a fixed bottom row would need a new tile field
   honoured by the frame, the hit path, the caret and the images. Drawing the window as two `ChromeOp.tile` runs
   over the tile (the window's rows moved, the input line from the row under the panel at its place) needs no tile
   change; the cells are drawn one row taller only while the scratchpad is scrolled by part of a row, so its rest
   frame is unchanged. The cost: one more pass over the panel's cells in those frames.
2. **The scratchpad's sub-row position counts up from the newest rows**, as its `scroll` does, so that new output
   (which resets `scroll` to 0) and the existing keys keep their meaning; the window is moved down by it.
3. **The key reference's pixel geometry lives in its view model** (`VM.Help.pxBox`, `pxView`, `pxMax`), so the
   reducer's wheel and keys can clamp the position in points (the painter used to map the terminal's row scroll
   onto its height by proportion). The painter's constants are now names for those.
4. **The OUTLINE section's slider is drawn by the side bar's painter** (shown while the pointer is over the section,
   not draggable) rather than added to the shared scroll bars (`Layout.ScrollPane`), which would add a pane to
   every scroll bar rule and to the cell GUI.

## 3. Defaults taken, pending the owner's review

1. **The OUTLINE section stays a whole number of rows high**, so no row is cut at rest (its height rule is
   unchanged: the header and one row per symbol, at most half the side bar). VS Code's Outline view is a pane of
   the side bar's split view, so its height is any number of pixels and its last row can be cut at rest. Scrolled
   by part of a row it shows the row after its last in part, as VS Code does.
2. **A press on the OUTLINE section's row shown in part does not scroll** it (VS Code's lists, FE13b's observation
   2c); the press jumps to that symbol.
3. **The OUTLINE section's slider is drawn but cannot be dragged** (VS Code's can); the wheel and the trackpad
   scroll the section.
4. **The scratchpad keeps no scroll bar** (it had none; VS Code has no scratchpad to follow). Its position is
   still drawn exactly by points.
5. **The key reference ends with its last row at the bottom of its list** (before, the last row stopped 4 points
   below it, cut by the page's border).
6. **The key reference's keys move whole rows from the row shown first**: Down from a position scrolled by part of
   a row shows the next row whole at the top, Up the row before (its keys scroll, as before; VS Code's list moves
   a focused row instead).

The Outline view was not observed separately in the pinned VS Code: it is the same list widget as the Explorer
(pixel scrolling, 22 pixel rows, a press on a row shown in part does not scroll it), whose cases FE13b observed;
the one difference left (default 1) comes from IDEiL's side bar being one list rather than a split view of panes.

## 4. How it is checked

- `LeanTests/OutlineHelpScratch.lean` (stub; `IDEIL_FE18_ONLY=1` runs it with the wheel, the panes' scrolling,
  smooth scrolling, the frame trace, the hit digests, the key reference's view model and the mouse suites): per
  surface the distance (a notch, Option, a hundred precise deltas, a recorded swipe at 120 and 60 Hz against the
  editor's distance), the end, the rows drawn moved, a press (the key reference: the hovered row) at three heights
  of every drawn row at every whole-point offset of a row through the shell's hit map and the reducer, the slider,
  keys by rows, the trace's `lp`, smooth scrolling, the terminal by rows. Planted faults: the status file.
- The feel runner (`docs/qa/round8/feel-baseline/run.sh`): `pane-outline`, `pane-keyref`, `pane-scratch` and
  `pane-hover`, each with the trackpad swipe at 120 and 60 Hz; figures in `docs/qa/round8/fe18-points/README.md`.
