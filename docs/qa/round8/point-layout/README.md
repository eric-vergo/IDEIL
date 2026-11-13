# The point-first layout on a resize: IDEiL's frame traces beside VS Code's figures

The feel baseline's resize scenarios (`docs/qa/round8/feel-baseline/run.sh`: hidden background instances, the
frame trace, 1 pixel a point, cell 7.00 × 18 points) on `wt-fe9` at `1859c2f2`, run as
`FEEL_PKG=FE9 FEEL_SETTLE=9 bash docs/qa/round8/feel-baseline/run.sh docs/qa/round8/point-layout resize-c5
resize-c200 resize-info resize-split resize-grow-c200 drag` under the timing lock, load average 7 to 13. Each
scenario shrinks the window by its right edge from 1500 to 600 points in 90 steps 8 ms apart, inside the event
dispatch as AppKit's own resize does, so every step is a live frame. The traces and their figures
(`scripts/trace-stats.py --json`) are in this folder.

**Before** is main before this package: FE4's traces of the same scenarios
(`docs/qa/round8/resize-scroll/after/`, load average 2 to 4). **VS Code** is FE3's measurement
(`docs/qa/round8/parity/VSCODE.md`, M1: the pinned copy, `window.resizeTo` in 91 steps of 10 points, the side bar
at 300 points, the lean4 infoview open as a second editor group).

## M1, layout: what moves while the width goes from 1500 to 600 points

| Figure | VS Code | Before | After |
|---|---|---|---|
| editor text x, caret at column 5 (`resize-c5`) | moves 0 points | 291 until the window is 750 points wide, then 95: 196 points at once, when the side bar is hidden | **291 in all 90 live frames: 0 points** |
| editor text x and scroll, caret at column 200 (`resize-c200`) | 0 points, the scroll kept | the scroll kept (`sc` 91); the text 196 points left at 750 | **291 and `sc` 91 in every frame; document column 0 at −346 throughout** |
| side bar, one group | keeps its width while the editor is above its minimum | 196 → 0 at 750 points | **196 in every frame** (the editor part is still 348 points at 600) |
| two groups (`resize-split`) | the side bar keeps its width until the left group is 220 points wide (window 770 to 780), then shrinks to 170 | the split yields at about 810 points and the right group's text jumps onto the left group's place | the side bar keeps 196 until the editor part is at its 442 points (window 694), then 192, 182, 172, 170 (window 660); the right group's text moves 5 points for every 10 of the drag and never jumps; below 668 points of window the panes run past its edge |
| with IDEiL's infoview at 280 points (`resize-info`) | no such part | the side bar hidden at 750 points | both keep their widths until the window is 753 points wide; then the side bar 196 → 170 (window 750 to 720), then the infoview 280 → 170 (to 617); at 600 points the editor card ends 17 points past the window's edge; nothing is hidden |
| growing, 900 → 1500 (`resize-grow-c200`) | the editor takes the room | text x 291, side bar 196 | the same |

The two-group thresholds are those of the part table: `48 + side bar + 4 + (2 × 220 + 2) + 4`. VS Code's are about
20 points lower at the same side bar width because its workbench has no margins and gaps between the parts.

## M1, pacing

| Figure | VS Code (caret at column 5 / 200) | Before (`resize-c5` / `resize-c200`) | After (`resize-c5` / `resize-c200`) |
|---|---|---|---|
| frames a second while the width changes | 117.5 [114.5–118.7] / 117.4 [116.6–120] | 117.9 / 119.7 | **119.9 / 118.6** |
| frames one 120 Hz refresh apart | 97.8 % / 97.8 % | 71.9 % / 75.3 % | 68.5 % / 73.0 % |
| frame interval, median / p95 | 8.3 / 9.3 ms | 7.52 / 14.93 ms, 7.44 / 13.50 ms | 6.74 / 14.19 ms, 6.93 / 14.49 ms |
| work of a live frame, median / p95 | not measured | 5.06 / 14.08 ms, 5.90 / 12.80 ms | 4.70 / 13.49 ms, 5.64 / 13.74 ms |
| stale frames (drawn for another window size than the window has) | 0 % | none among the live frames; one main frame at the old size after the drag (FE6 has since removed it) | none: every live frame carries its own window size and grid, and the first main frame after the drag has the last live frame's |

The other scenarios after: `resize-info` 114.6 frames a second, 70.8 % one refresh apart, work 5.12 / 13.60 ms;
`resize-split` 117.3, 74.2 %, 4.95 / 13.83 ms; `resize-grow-c200` 120.7, 76.3 %, 4.91 / 14.68 ms. An earlier run
of the same scenarios on `3da1e2ab` at load average 10 to 21 gave 120.2 / 120.0 frames a second and 70.8 % /
74.2 % one refresh apart for `resize-c5` / `resize-c200`, with the same layout figures in every frame.

The rate is at VS Code's and above IDEiL's floor of 90 frames a second. The share of frames one refresh apart is
what these hidden instances give before and after, between 68 and 78 % from run to run: the injected steps come
every 8 ms and are not tied to the display, so about a quarter of the intervals are short or long. It is at the
70 % floor, not above it, and it is not VS Code's 97.8 %; FE2's gate and the end-of-round run on a quiet machine
with a visible window have to judge it. A live frame costs no more than before: one layout takes 2 µs when no
pane gives way and 5 µs when panes do (`LeanTests/PointLayout.lean` prints it), and the search for a grid that
fits (several layouts a frame) is gone.

## The pointer stream (`drag`)

A press on the text, 100 drags 8 ms apart, a release (FE6's scenario): 113 main frames, 89.2 a second while
the stream lasts, 81.2 % one refresh apart, work 2.96 ms median and 3.69 ms p95 (`drag.json`). The layout does
not change during it; it is here because the package brief names it.

## FE2's parity runner on this branch

`bash scripts/parity.sh --only feel` (FE2, merged while this package ran) three times on the merged head
`cacd972b`, load averages 21 to 35; the tables are in [`parity/`](parity/). Its M1 rows, for the caret at
column 5 / 200:

| Row | Run 1 | Run 2 | Run 3 | FE2's five runs on main |
|---|---|---|---|---|
| live frames a second (floor 90) | 116.5 / 106.8 | 115.7 / 116.4 | 72.3 / 70.8 | 109 to 120 |
| live frames one refresh apart (floor 70 %) | 76.4 % / 85.4 % | 85.4 % / 78.7 % | 59.6 % / 53.9 % | 74 to 91 % |
| document column 0 moves while the side bar keeps its width | 0 pt | 0 pt | 0 pt | 0 pt |
| editor width when the side bar first changes (at most 220) | no figure | no figure | no figure | 508 pt |

The layout row holds in every run. The two pacing rows follow the load: the third run was at 30 to 35. The last
row has no figure because the side bar no longer changes in these two scenarios; the scenario in which it does
is `resize-split` above, where it first changes with the editor part at its 442 points (two groups of 220).

## Not measured here

- A visible window and AppKit's own live resize (`tests/gui/a4_live_check.sh`, under the GUI lock): the
  end-of-round batch.
- VS Code below the side bar's 170 points and its sash snap: read from Code-OSS through FE8's port, not measured
  on the pinned copy.
