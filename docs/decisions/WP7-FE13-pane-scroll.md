# WP7-FE13: pixel scrolling in the panes, the lists and the other tab kinds

Spec: `docs/PLAN-7.md` §3.1 FE13 ("the same for the tree, panel lists, quick pick, hover and the infoview"),
the task brief (also the diff and Markdown preview tabs and the other kinds FE12 left on rows, and the editor's
sliders), the owner's word "Let's duplicate vscode behavior", and decision 48 (no scroll settings). Status:
`docs/status/WP7-FE13.md`. Tests: `LeanTests/PaneScroll.lean`. Model: FE12's
(`docs/decisions/WP7-FE12-pixel-scroll.md`).

## 1. What VS Code does, and what IDEiL now does

VS Code's lists, trees, the quick input's list, hovers, the diff editor and the Markdown preview keep one
integer scroll position in pixels; the wheel and the trackpad move it by their distance, the first row drawn is
the one under the position and the rows are drawn moved up by the rest, the last row shown in part.

IDEiL, with pixel chrome:

| Surface | Position | Drawn by | A press on the row shown in part |
|---|---|---|---|
| quick pick | `QuickPickState.scroll` + `scrollSub` (points) | `PxPick.geo?`'s rows moved up, clipped to `Geo.list` | `Mouse.nextRow` → `QuickPickState.rowAt` +1 |
| Explorer tree | `FileTree.scroll` + `scrollSub` (points, rows of 28 / 22) | `PxSide.drawnRect`, `treeAfter?`, clipped to `treeRect` | `PxSide.nextRow?` → `treeMouse` +1 |
| panel lists | `PanelState.listView` (tab, display row, points) while `listWheel` | `PxPanel.listRows` (Problems and the grouped lists) | its own cell (the cell body has more rows) |
| hover | `HoverState.scrollPt` (points), range `maxPt` | `PxHover.hoverGeo?`'s `off` | — (presses inside are swallowed) |
| infoview | `InfoviewState.scroll` + `scrollSub` (hundredths) for `subAt` | the infoview tile's `dy`; `PxInfoBody` follows | `PxLayout.nextRowAt` → `RunInfoview.rowUnder` +1 |
| diff, Markdown preview | `scrollLine` + `scrollSub` (FE12's `scrollPos`) | the editor tile's `dy`; a preview's toolbar is the tile's `fixed` row | `State.textRowOf` (FE12) |
| Welcome page | `welcomeTop?` + `welcomeSub` (points, `Welcome.advancePt`) | `PxWelcome.placed` moved up, clipped under the top margin | its own cell |
| sliders | — | `PxScroll.thumbY`: the exact share of the position | — |

`Ideil/UI/RowScroll.lean` is the one move function (rows of any height, kept between the top and the first row
of the last page). Keys keep their row rules; a key move that puts the selection on the row moved up under the
top shows it whole (the editor's reveal rule, FE12). The terminal UI scrolls by rows (every `scrollSub` stays 0;
the pty suite is unchanged). The frame trace gives the scrolled pane's position (`lp`), which
`scripts/trace-stats.py` reads for M2.

## 2. Choices between real alternatives

1. **First row plus points, per surface, not one point position.** As FE12 chose for the editor: every key,
   reveal, press and cell rule reads the first row, and the terminal has no use for points. The cost is one
   field per surface and a reset rule where keys move the first row.
2. **The row shown in part under the last whole row, in the hit map.** FE12's editor reads the drawn row from
   the event's point (`textRowOf`); the lists' geometry lives in their painters, which the reducer cannot import.
   The alternatives were a taller cell layout (changes every grid and digest), mapping the point to the cell past
   the surface (that cell is another region's), or a mark on the event. `Mouse.nextRow` is the mark: the hit map
   sets it from the surface that answers the point (`VM.Hit.Map.nextRow`), as it sets `frac`; it defaults to
   false, so the terminal, scripts and decoders fill nothing.
3. **The panel lists scroll over display rows, not items.** Search and References show a file head over its
   matches; the cell list's first item cannot name "the second match of a file with its head scrolled away".
   The wheel's view is kept on the display rows (`PanelState.listView`), the cell list's first item follows it,
   and a selection change gives the window back to the selection, as before.
4. **The rows after a scrolled diff, preview or infoview in the frame's one pass.** Drawing them by a second
   render of the area (FE12's text path draws one row; these kinds lay out the whole area) would double the
   per-frame cost while scrolled. `View.withRowAfter` draws the area one row taller in the same pass, takes that
   row out as `Screen.extra` and puts the canvas row back, so the grid and the digests stay as they were.
5. **A Markdown preview's toolbar as a fixed tile row** (`PxTile.fixed`) rather than a separate tile: one tile,
   one clip; the toolbar's row is drawn in place over the rows moved up under it, and the hit map and the caret
   rules read `PxLayout.tileRowAt`.
6. **The hover's range from the GUI shell.** The pixel hover lays its contents out itself (the reducer cannot);
   the shell's point pre-pass (`IdeilGui.Loop.pxEvents`, where the search twisties are taken) stamps the range on
   the hover before the reducer scrolls it, so the position never runs past the contents (no dead travel back).
7. **The sliders at the exact share of the position** (VS Code's): continuous, so the thumb also moves between
   rows; at rest its place can differ by a point from the row-quantized place before. No golden or digest shows
   a slider (all stayed at 0 px / unchanged).

## 3. Deviation from the plan's block

The plan's "off-by-default smooth-scroll setting (VS Code's 125 ms ease-out, retargeting) as a pure function" is
**not built**: decision 48 says the scroll constants are not user settings, so a setting cannot be offered and an
ease nobody can switch on would be dead code. The overseer puts the question back to the owner.

## 4. Defaults taken, pending the owner's review

1. **The few points under a list's last whole row stay empty at rest** (as FE12's editor): the viewport is the
   surface's whole rows; the row after them shows in part only while scrolled by part of a row. VS Code shows a
   partial row there. Changing it for the lists is now one constant per surface (their clip and maximum), but it
   moves every list's rest frame, so the goldens would be re-baselined.
2. **A press on a row shown in part does not scroll** (FE12's rule), except where a surface already revealed on
   a press (the infoview keeps its rows clamped).
3. **The infoview's position is kept for the first row it was set for** (`InfoviewState.subAt`): a goals update
   that moves the first row shows whole rows again.
4. **The Welcome page's rows pass under its top margin** (the margin stays, as the cell page's did); its wheel
   now reaches the page's last rows (QA10-FE1301).
5. **Not converted**: the build output and the terminal panel (VS Code's terminal scrolls by lines), the
   completion list and the context menus (VS Code's suggest widget and menus scroll by rows of their own), the
   image tab (the wheel zooms, decision 48), web tabs (the page scrolls itself), the theme designer (TH5/TH6).

## 5. How it is checked, and what is not

- `LeanTests/PaneScroll.lean` (stub): per surface the distance (a notch 50 points, a hundred 0.1-step precise
  deltas 125, the selection unchanged), a press at three heights of every drawn row at every whole-point offset
  of one row (the partly shown ones included) through the shell's hit map and the reducer, the infoview's and
  diff / preview tiles' ops (the preview's toolbar row in place), the hover's range, the sliders, the trace's
  `lp`, the terminal by rows. FE12's slider check now asserts the thumb follows the part of a row.
- Unchanged at rest: `R6B5aHit`'s digests, `PxEmbed`'s 13 checks, the goldens (0 px), the pty suite.
- M2 per surface: `docs/qa/round8/pane-scroll/README.md`.
- Not verified here: the feel by hand (wheel, trackpad, momentum) on each surface; the frame rates on a quiet
  machine.
