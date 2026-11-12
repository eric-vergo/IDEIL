# The editor's scroll on a resize: before and after FE4

The feel baseline's resize scenarios (`docs/qa/round8/feel-baseline/run.sh`, hidden background instances, the frame
trace, 1 pixel a point, cell 7.00 × 18 points) on two builds of `wt-fe4`: **before** = the package's tests and
helpers with the old `resize`, `navTick` and `applyEngineUpdate` bodies (behaviourally `c60c641b`), **after** =
`00d55d56`. Run with `FEEL_PKG=FE4 FEEL_SETTLE=9` (the first resize step 9 s after launch, so the script has placed
the caret first; the run with the default 4 s at load average 37 started resizing before the caret moved and was
discarded), load average 2–4. `wheel.*` are from an earlier run at load average 35–40 (wheel distances only).
Figures read from the `ft` lines of the traces here (`content x` = `tx − sc × 7`: where document column 0 is drawn).

## Horizontal: the right edge (`resize-c200`, caret at column 202 of 262-column lines, 1500 → 600 points)

| Window | before: tx / content x / sc | after: tx / content x / sc |
|---|---|---|
| 1500 (settled) | 291 / −346 / 91 | 291 / −346 / 91 |
| 1490 (first step) | 291 / **60** / 33 | 291 / −346 / 91 |
| 1300 | 291 / −129 / 60 | 291 / −346 / 91 |
| 1000 | 291 / −430 / 103 | 291 / −346 / 91 |
| 760 | 291 / −668 / 137 | 291 / −346 / 91 |
| 750 (side bar hidden) | 95 / −682 / 111 | 95 / −542 / 91 |
| 600 | 95 / −829 / 132 | 95 / −542 / 91 |

Before, the first step alone moved the text 406 points (the reset to column 0, then the smallest scroll that shows
the caret), then about a point per point of drag. After: `scrollCol` is 91 in every frame, live and main; the text
does not move by a point until the side bar is hidden at 750 points, where the whole editor card moves 196 points
left (layout, below). `resize-c5` and `resize-info` (caret at column 5; with the infoview, 280 points throughout):
identical before and after, text x 291 until 750 points, then 95; `sc` 0 throughout.

## Vertical: the bottom edge (`resize-bottom`, caret on the 38th row of 38, 900 → 500 → 900 points)

| Height | before: sl | after: sl |
|---|---|---|
| 900 | 0 | 0 |
| 800 | 1 | 0 |
| 640 | 10 | 0 |
| 510 | 17 | 0 |
| back to 900 | 17 (kept: the text stays 17 rows = 306 points higher than before the drag) | 0 |

After, the first line shown stays line 1 and the caret's line leaves the view below (decision 25).

## Growing (`resize-grow-c200`, the caret at column 202 after `End`, so scrolled to the right end, 900 → 1500)

| Window | before: content x / sc | after: content x / sc |
|---|---|---|
| 900 (settled) | −948 / 177 | −948 / 177 |
| first drawn step (910 / 940) | −521 / 116 | −941 / 176 |
| 1200 | −227 / 74 | −682 / 139 |
| 1500 | 74 / 31 | −381 / 96 |

This view is at its maximum scroll (the right end of the widest line, plus VS Code's 4 columns and the 14-point
scrollbar, at the right edge), so the clamp pulls the text right as the window grows: the lines' right ends stay at
the right edge, as in VS Code. Before, the first step jumped 427 points and the text ended 455 points further right.

## Two groups (`resize-split`)

The trace's `tx` and `sc` are the focused (right) group's. Its left edge moves with the even split (half the drag:
915 → 575 points from 1500 to 820), identical before and after (layout); at about 810 points the split yields
(`tx` 291), and once the side bar is hidden it comes back (427). The script's caret placement in the right group did
not take effect before the resize (`sc` 0 in both runs), so this scenario does not show a scrolled group; the other
group's kept and clamped scroll is checked by `LeanTests/ResizeScroll.lean` (section 4).

## QA10-FE101: the wheel's view snapping back to the caret

Three runs per build of 60 scripted wheel steps 30 ms apart then 1.5 s of rest (big5k, the caret at line 1;
`wheel60-*.trace`): before, the view reached at most line 144 of the 180 it was scrolled (each run snapped back to the
caret at least once); after, 180 in all three runs, never a snap back. The cause, found with a labelled
`ensureVisible`: `RunNav.navTick` revealed the caret after every navigation answer, including the hover the
resting pointer asks for.

## What still moves (layout, not scroll: FE9's)

- The side bar card is hidden in one step at 750 points of window (196 → 0 points): the editor card and its text
  move 196 points left at once, with 508 points of editor left; VS Code keeps the side bar until the editor reaches
  its 220-point minimum, then shrinks it to 170 and snaps it.
- With two groups, the right group's text moves at half the drag speed (the split is even); at about 810 points the
  split yields and the right group's text jumps to the left group's place (575 → 291), then returns when the side
  bar goes (427).
- Scrolled to the right end of the widest line, a wider window pulls the text right (above): VS Code's clamp.
- After each live resize the loop's first main frame is drawn once at the window's size before the resize
  (`main 1500x900` between the last live frame and `main 600x900`, in every scenario, before and after): a frame
  trace observation for FE6 (the frame loop), not changed here.
