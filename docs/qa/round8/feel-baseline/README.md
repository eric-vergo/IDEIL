# Feel baseline: today's code through the frame trace

The reference for round 7's Feel packages (`docs/PLAN-7.md` §3.1, M1–M3): the frame trace of FE1
(`IDEIL_GUI_TRACE=1`, format in `docs/status/WP7-FE1.md`) on the code of `ae46c73d` plus the instrumentation
(which keeps the frame's behaviour: `docs/decisions/WP7-FE1-trace.md` §1, with the A/B numbers). Every figure
comes from `python3 -I scripts/trace-stats.py` (definitions in its docstring) on the traces in this folder.

**How it was run.** `bash docs/qa/round8/feel-baseline/run.sh` (this folder's `*.trace` and `*.json`, branch
`wt-fe1`; a second full run gave the second column). Hidden background instances (`IDEIL_GUI_BACKGROUND=1`
through `scripts/gui-drive.sh`): never active, off-screen, so the window server's compositor is not in these
numbers; no real input; at 1 pixel per point (`IDEIL_GUI_SCALE=1`, as the owner's 2560 × 1440 display at 1×),
pixel chrome on, the display's refresh taken as 120 Hz. The machine was shared with other agents' builds and
tests: load average **22–24** for the committed run, **7–10** for the second; the work and latency figures move
with it, the distances and the layout figures do not.

Scenarios: `type` 40 scripted characters 60 ms apart at the end of `tests/fixtures/big5k.lean`; `wheel` 40
scripted wheel steps 30 ms apart, then five in one frame down and up; `taps` 12 taps posted into the app's own
event queue (`IDEIL_GUI_INJECT`, so they take the GLFW path of real input) 600 ms apart while the loop idles;
`resize-*` the window at 1500 × 900 points shrunk by its right edge towards 600 in 90 steps 8 ms apart (`anim`,
run inside the event dispatch as AppKit's own resize is), the caret at column 5 (`c5`), at column 202 of
262-column lines (`c200`), at column 5 with the infoview open (`info`).

## The figures (committed run / second run; ms as median / p95 / max)

| Metric | Figure | Committed (load 23) | Second (load 8) |
|---|---|---|---|
| Pacing, main frames | frames per second while frames are drawn back to back (scripted runs) | 57.5–58.3 | 56.0–56.7 |
| | intervals one 120 Hz refresh apart | 7–10 % | 1–3 % |
| | interval | 16.9 / 27.5 / 50.1 | 17.9 / 21.2 / 51.8 |
| | frames drawn with no input (`taps`, an idling loop) | 83 of 105 | 82 of 107 |
| Frame work | step start to the work's end (`type`) | 3.98 / 8.73 / 29.4 | 2.79 / 5.63 / 18.6 |
| | swap (`type`) | 0.63 / 6.14 / 22.4 | 0.48 / 1.14 / 5.4 |
| M3 input to swap, GLFW path (`taps`) | upper bound (arrival after the delivering frame's step began) | 19.6 / 36.5 / 48.4 (n 21) | 18.4 / 21.4 / 21.5 (n 24) |
| | exact, when the input woke the idle loop | 16.3 / 36.5 / 36.5 (n 12) | 8.7 / 16.4 / 16.4 (n 5) |
| | lower bound (arrival at the delivering poll's start) | 8.9 / 16.9 / 32.1 | 3.7 / 7.8 / 11.5 |
| | GLFW callback to swap | 8.6 / 16.8 / 31.9 | 3.7 / 7.8 / 11.5 |
| | scripted key: step start to swap (`type`; work and swap only) | 7.6 / 17.3 / 20.6 (n 42) | 5.3 / 9.5 / 15.6 (n 42) |
| M2 wheel (`wheel`) | lines per wheel event, whatever its size | 3 (54 pt) | 3 (54 pt) |
| | five steps in one frame (scripted, five events) | 15 lines | 15 lines |
| | frames per second while scrolling (the events' own rate: nothing moves between events) | 29.2 | 27.9 |
| | GLFW scroll events (`fwh`) | none: no scripted or injected path posts wheel events | none |
| | offsets monotone per gesture | **no**: the view snapped back to the caret twice without input (below) | yes |
| M1 live resize, `c5` | live frames per second / one refresh apart | 101.8 / 71.9 % | 120.2 / 78.7 % |
| | live frame (start to swap) | 6.4 / 13.9 / 30.3 | 6.3 / 12.8 / 14.1 |
| M1, `c200` | live frames per second / one refresh apart | 108.7 / 74.2 % | 117.3 / 75.3 % |
| M1, `info` | live frames per second / one refresh apart | 103.8 / 76.4 % | 119.3 / 77.5 % |

`anim` posts a step every 8 ms, so the live-frame rate is bounded near 125 per second by the input, not by the
display; F-7's AppKit drags (4 ms apart, under the GUI lock) gave 115–119.

## The layout during the shrink (identical in both runs)

Window width → editor text x (`tx`), where document column 0 is drawn (`content_x = tx − scrollCol × cell
width`), the editor card, the side bar card, the infoview, `scrollCol`. Cell 7.00 × 18 points.

| Window | `c5`: tx / content x / side / sc | `c200`: tx / content x / side / sc | `info`: side / info / editor card |
|---|---|---|---|
| 1490 | 291 / 291 / 196 / 0 | 291 / 60 / 196 / 33 | 196 / 280 / 1238 |
| 1300 | 291 / 291 / 196 / 0 | 291 / −129 / 196 / 60 | 196 / 280 / 1048 |
| 1100 | 291 / 291 / 196 / 0 | 291 / −332 / 196 / 89 | 196 / 280 / 848 |
| 900 | 291 / 291 / 196 / 0 | 291 / −528 / 196 / 117 | 196 / 280 / 648 |
| 800 | 291 / 291 / 196 / 0 | 291 / −626 / 196 / 131 | 196 / 280 / 548 |
| 700 | 95 / 95 / 0 / 0 | 95 / −731 / 0 / 118 | 0 / 280 / 644 |
| 600 | 95 / 95 / 0 / 0 | 95 / −829 / 0 / 132 | 0 / 280 / 544 |

**The Explorer-width question** (does the side bar move at ordinary widths during a drag?): **no**. The side bar
card stays 196 points wide from 1490 down to 760 points of window, while the editor card shrinks from 1238 to
508 points; at 750 points the side bar is hidden at once (196 → 0) and the editor card jumps to 694 points, in
all three runs (the infoview, 280 points throughout, does not change where). It never narrows gradually, and it
goes while the editor card is still 508 points wide; VS Code's rule (M1) keeps it until the editor reaches its
220-point minimum, then shrinks it to 170 and snaps it away. The editor text's x stays at 291 points until the
side bar goes, then moves 196 points left.

**Text sliding (M1, FE4).** With the caret at column 5 nothing in the text moves before the side bar goes. With
the caret at column 202, every narrower frame scrolls the text so the caret stays in view: document column 0
moves from x = 60 to −829 points (`scrollCol` 33 → 137), about 1 point of text per point of drag; at 1500
points it was already scrolled by 33 columns. VS Code keeps the scroll and lets the caret leave the view
(decision 25).

## Found while measuring

- **The view snaps back to the caret while wheel-scrolling** (`docs/qa/BUGS.md` QA10-FE101): in the committed
  `wheel` run, at frame 117 (`sl` 45 → 0, 16 ms after a wheel event, no input in that frame) and frame 183 (75 →
  0, 280 ms after the last one, no input); a repeat run of 60 steps showed it twice too, the second run above not
  at all. The caret was at line 0 each time.
- **A woken frame is drawn without the input that woke it**: in `taps`, every input that woke the idle loop
  first got a frame with `ev=0` (the event is only peeked by the wait and polled at that frame's end) and was
  drawn in the next one — the extra frame PERF-PARITY §3.2 read from the code, now measured (the "exact" row).

## Not measured here

- The GLFW scroll path (`fwh`, precise and notch deltas, several notches summed into one event): no background
  path posts wheel events (the inject file has taps, drags and resizes only, and new Objective-C is out). The
  trace records them for any real scroll: `IDEIL_GUI_TRACE=1` on a foreground run, then `trace-stats.py`.
- Keys through GLFW: the same; scripted keys enter at the step's start.
- The compositor and the display: a background window is never on screen.
