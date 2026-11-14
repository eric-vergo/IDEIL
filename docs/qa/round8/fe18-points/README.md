# The OUTLINE section, the key reference, the scratchpad and the hover: the feel runner's rows

The record behind `docs/decisions/WP7-FE18-outline-help-scratch.md` §4. The feel runner
(`docs/qa/round8/feel-baseline/run.sh`), hidden background instances, GLFW-path wheel injection (`wheel` lines of
the inject file), the window at 1500 × 900 points, this branch's build, under the machine-wide timing lock, load
average 8.3 at the start of the first stretch and 2.9 at its end; the hover rows again after the fix of
QA10-FE1802, load 12.3 at the start and 7.2 at the end. The figures are `ideil/<scenario>.json`
(`scripts/trace-stats.py --json`; the traces are not kept).

Each scenario waits for its surface (the script prints `probe mode`, or `probe target hover` for the hover), then
posts 4 notches 150 ms apart, or the recorded trackpad swipe (72 precise deltas, 180.7 points of GLFW delta, so
225.88 points at the trackpad factor 1.25) 8 ms apart (120 Hz) or 16.667 ms apart (60 Hz).

| Scenario | Surface | Posted / delivered | Travel (pt) | Per step | Monotone |
|---|---|---|---|---|---|
| `pane-outline` | the OUTLINE section of a file of 300 declarations | 4 / 4 | 200.00 | 50.0 | yes |
| `pane-outline-trackpad` | the same, the swipe at 120 Hz | 72 / 72 | 225.88 | 12.5 | yes |
| `pane-outline-trackpad-60` | the swipe at 60 Hz | 72 / 72 | 225.88 (0 % off) | 12.5 | yes |
| `pane-keyref` | the key reference (Help > Key Reference) | 4 / 4 | 200.00 | 50.0 | yes |
| `pane-keyref-trackpad` | the swipe at 120 Hz | 72 / 72 | 225.88 | 12.5 | yes |
| `pane-keyref-trackpad-60` | the swipe at 60 Hz | 72 / 72 | 225.88 (0 % off) | 12.5 | yes |
| `pane-scratch` | the scratchpad after `#eval` printing 200 lines, up from its newest rows | 4 / 4 | 200 (below) | 50 | yes |
| `pane-scratch-trackpad` | the swipe up at 120 Hz | 72 / 72 | 226 (below) | — | yes |
| `pane-scratch-trackpad-60` | the swipe up at 60 Hz | 72 / 72 | 226 (below, 0 % off) | — | yes |
| `pane-hover` | the hover of a declaration with a 60-paragraph docstring (Lean > Show Hover) | 4 / 4 | 200.00 | 50.0 | yes |
| `pane-hover-trackpad` | the swipe at 120 Hz | 72 / 72 | 225.88 | 12.5 | yes |
| `pane-hover-trackpad-60` | the swipe at 60 Hz | 72 / 72 | 225.88 (0 % off) | 12.5 | yes |
| `pane-infoview` (the existing row, re-run) | the infoview on a 6000-element `#eval`, 240 notches at 120 Hz | 240 / 240 | 12,000.00 | 50.0 | yes |

The scratchpad's trace position (`lp`) counts down from its oldest row, and it has none before the first wheel
event (the trace names the surface the last event scrolled), so `trace-stats.py` counts its travel from 0 and calls
the jump from 0 to the first position a turn (`travel_pt` 3,274 and `monotone` false in `pane-scratch.json`, as
for the build output in `docs/qa/round8/fe17-vscode/README.md`). Read from the trace's `lp` values instead: the
oldest-row position at the newest rows is 3,474 points; the four notches 3,424, 3,374, 3,324, 3,274 (50 points
each, one way); both swipes end at 3,248, 226 points after the start (the surface keeps whole points, the swipe is
225.88), one way, the same at 120 and 60 Hz.

The hover rows first measured 0 points: in the app the wheel never scrolled a hover (QA10-FE1802: the shell
dropped the scroll range its point pass sets). After the fix they move as the other surfaces.

Frames per second while moving are not measured by these rows (4 notches 150 ms apart, not a stream); the stream
rows of FE13 measure them for the lists.

## The parity gates on this branch (`parity.sh --only feel --gate`)

`PARITY_OWNER=FE18 bash scripts/parity.sh --only feel --gate`, before main was merged, load average 5.3 at the start
and 5.4 at the end: **parity: PASS (8 failing rows checked, 25 reported)**. M1 text x 0 pt (caret at column 5 and
200); M2 notch 50 pt, burst 50 pt, precise 12.5 pt a GLFW step, every event delivered, monotone, the trackpad trace
at 60 Hz 0 % off the 120 Hz one; reported: M2 rate 119.9 frames/s, M1 live 118.5 and 119.5 frames/s, M3 p95 6.59 ms,
M9 idle inside an idle step 0.8 %.
