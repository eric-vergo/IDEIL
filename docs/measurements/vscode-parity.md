# VS Code parity: the metrics and their figures

IDEiL takes VS Code with the lean4 extension as the reference for how typing, scrolling, resizing,
a launch, a file open and an idle window behave. This record defines the twelve parity metrics, M1
to M12, gives the figures recorded on the pinned VS Code that `tests/parity/ideil/parity.py`
compares IDEiL with (its `VSCODE` table), and the figures of IDEiL's own runner,
`scripts/parity.sh`, on a quiet machine. The design of the runner and the harness is
[`docs/design/vscode-parity.md`](../design/vscode-parity.md).

## The metrics

| Metric | What is measured | IDEiL's target | Gate |
|---|---|---|---|
| M1 | live resize: the window's width taken from 1500 to 600 points; live frames a second and the share one refresh apart; where document column 0 is drawn while the side bar keeps its width (caret at column 5 and at column 200); the editor groups' width when the side bar first changes | rate at least three quarters of the display's rate; at least 70 % one refresh apart; column 0 moves 0 points; the side bar changes only once the groups are at 220 points | the column-0 row fails the gate; the others are reported |
| M2 | scrolling: points per notch (40 notches 30 ms apart); per notch in a burst (4 × 5 notches in one frame); per GLFW step of precise deltas; every posted event delivered; offsets monotone per gesture; a recorded trackpad trace replayed at 60 Hz against 120 Hz; frames a second while a 120 Hz notch stream scrolls; wheel event to swap | 50 ± 1 points; 50 ± 1; 12.5 ± 0.1 (1.25 points a trackpad point); all; monotone; within 5 %; at least 11/12 of the display's rate; latency reported | the six distance rows fail the gate; rate and latency are reported |
| M3 | keystroke to swap (40 scripted keys 60 ms apart, from the step's start to the swap); input to swap through GLFW's path for input that woke the idle loop (40 taps) | p95 at most 12 ms; medians at most VS Code's | reported |
| M4 | launch: the process's exec to the first frame's swap, three launches of a hidden instance | at most VS Code's | reported |
| M5 | file open (`PartialSums.lean`, 295 lines importing Mathlib): Go to File's Enter to the text drawn; to the end of elaboration, on a first open and on a later open with the tab closed between | text at most VS Code's; elaboration within 10 % of VS Code's | reported |
| M6 | a 500,001-line file: Go to File's Enter to its text; the work of 30 keys at its end; far jumps (Cmd-Down, Go to Line, the scroll bar's thumb to the end); a file of 500,001 declarations: key work at its start, middle and end, a far jump | open within 1 s; key work at most 8 ms at p95; a far jump's slowest frame at most 8.3 ms | reported |
| M7 | the infoview after a cursor move: the move to the goals drawn | at most VS Code's median | fails the gate in a run that opens the project |
| M8 | memory: the resident set summed over the GUI and its workers, the file checked and the infoview open | at most VS Code's sum with the same file | reported |
| M9 | idle CPU: inside an `idle` step on `ok.lean` (the GUI process), and with the Lean file checked (GUI and workers) | at most 1 % of a core; the scripted idle within 0.2 points of a script-less one | reported |
| M10 | typing and goals under load: the goal latency beside 24 default-class busy loops ("burners") against idle; scripted keys' p95 with and without the burners | both ratios at most 1.2 | reported |
| M11 | elaboration against `lean` run with the language server's options (`scripts/elab-parity.sh`) | at most 1.1 × on the large reference files, 1.2 × on the others | reported (the large files: [`elaboration-parity.md`](elaboration-parity.md)) |
| M12 | return to an elaborated file: switches between two checked files; whether a progress line (a re-elaboration) shows within 3 s; Enter to the tab drawn | no re-elaboration; at most 1 s | reported |

The target of each row is in `parity.py`'s `row` calls and its gate mode in `MODES`: a `fail` row
fails `bash scripts/parity.sh --gate`, a `report` row is shown and never fails it, and a row of a part
that did not run is `not run`.

## VS Code's column

**What.** VS Code 1.145.3 with the lean4 extension 0.0.241 and Lean 4.35.0 (through elan), pinned and
driven by the harness of `tests/parity/vscode/` (`run.sh`, `drive.mjs`, `metrics.mjs`). Each figure
below is the median over five runs with the range `[min–max]` over runs, unless the row says
otherwise; within a run, the median and p95 over its samples.

**Machine and display.** Apple M2 Ultra (24 cores, 64 GB); a 2560 × 1440 display at 1× (one CSS pixel
is one point is one pixel), 120 Hz. The window is 1440 × 900 points, visible on the display but not
frontmost (the page is told it has focus through the DevTools protocol's focus emulation); theme
Default Dark Modern; secondary side bar hidden; the lean4 infoview open beside the editor (its
default). Recorded in November 2026, the machine shared with other builds and suites (one-minute load
averages 8 to 86, in each session's JSON): the distance and layout figures do not depend on the load,
the latency and CPU figures do.

**Method.** Every session runs on a fresh clone of a prepared profile inside the harness's sandbox
profile, with Chromium's own sandbox off. Input is injected at the application level through the
DevTools protocol, as IDEiL's runner injects into IDEiL's own event queue, so the operating system's
input path is in neither app's figures. The latency figure to set beside IDEiL's input to swap is
**key → swap**: Chromium's `EventLatency` trace event from the event's creation to the end of the
swap (`LatchToSwapEnd`). Memory is the resident set summed over the copy's process tree.

### M1: window width 1500 → 600 points

`window.resizeTo` from the page: 91 steps of 10 points, one each 8.3 ms; the side bar set to 300
points before each run.

| Figure | Caret at column 5 | Caret at column 200 |
|---|---|---|
| frames a second while the width changes | 117.5 [114.5–118.7] | 117.4 [116.6–120] |
| frames one 120 Hz refresh apart | 97.8 % [96.5–98.9] | 97.8 % [97.1–100] |
| frame interval, median / p95 | 8.3 / 9.3 ms | 8.3 / 9.2 ms |
| stale frames (the window's width differs from the laid-out width) | 0 % | 0 % |
| editor text x while the side bar keeps its width | 0 points in every run | 0 points (the scroll is kept; the caret leaves the view) |
| side bar | 300 points until the left editor group is 220 points wide (window 770–780), then 170 | the same |

### M2: scrolling

| Figure | VS Code |
|---|---|
| distance per DevTools wheel event, `deltaY` 4, 10, 40, 100 or 120 px | 50 px each (such an event arrives as a notch, whatever its size) |
| N events in one frame (N = 1, 3, 5, 10) | N × 50 px in every run |
| a precise gesture (`Input.synthesizeScrollGesture`) of 100 / 400 px | 128 [127–129] / 511 [506–512] px |
| frames a second while wheel events arrive at 120 Hz | 120 [120–120]; every frame one refresh apart; interval p95 8.4–9.3 ms |
| frames a second during a long precise gesture (2,400 px at 2,000 px/s) | 119.2 [119.2–120] |
| wheel event → swap, median of run medians | 15.8 ms [12.2–18.2] (to the presentation 26.1 ms) |
| precise gesture event → swap | 11.8 ms [3.6–12.5] |

### M3: keystroke

40 keys 60 ms apart on a new line at the end of `tests/fixtures/big5k.lean`.

| Figure | Median | p95 |
|---|---|---|
| key → swap | 5.3 ms [4.7–6.8] | 10.9 ms [10.6–15.1] |
| key → presentation feedback | 21.6 ms [20.8–21.8] | 27.5 ms [26.3–28.3] |
| keydown → the animation frame whose DOM holds the character | 8.1 ms [6.9–8.6] | — |

### M4: launch

Process start of the copy (`big5k.lean` in its folder) to the renderer's marks; five warm launches on
profile clones.

| Figure | Warm, median [range] | First launch of the session |
|---|---|---|
| process start → first contentful paint | 800 ms [794–803] | 827 ms |
| process start → editors restored | 810 ms [806–826] | 843 ms |
| process start → the file's text seen in the editor (an upper bound) | 907 ms [822–916] | 929 ms |

### M5: file open

`PartialSums.lean` (295 lines, Mathlib imports) by Quick Open and Enter, five times, the tab closed
between (which ends the file's worker).

| Figure | Median [range] |
|---|---|
| Enter → the file's text in the editor | 38 ms [30–78] |
| Enter → the Lean server's `$/lean/fileProgress` with nothing left to process | 7.8 s [7.4–16.0]; the first open 16.0 s, the four later 7.4–8.0 s |

### M6: a 500,001-line file

| Figure | VS Code |
|---|---|
| Quick Open Enter → its text drawn | 113 ms [101–199] (the first open 199) |
| key → swap at its end, median / p95 (three runs) | 5.0 ms [4.9–5.6] / 11.6 ms [10.4–15.8] |
| memory with it open | 3,519 MB |
| far jump, Cmd-Down, input → the first frame showing the lines (three runs) | 12 ms [12–13] |
| far jump, Go to Line 375000 (three runs) | 9 ms [9–9] |

The far-jump figures are in-page animation-frame times. Above 300,000 lines VS Code switches to its
large-file mode (no tokenisation), so it shows the file without colours.

### M7: infoview after a cursor move

Cursor Down / Up between lines 60 and 61 of `PartialSums.lean`, whose goals differ by one
hypothesis; ten moves. Keydown in the workbench → the infoview's DOM shows or drops the hypothesis:
**91 ms** [69–361].

### M8: memory (resident set, summed over the process tree)

| Session, files open | Total | of it Lean (`lake serve`, watchdog, workers) |
|---|---|---|
| `big5k.lean` and a wide file, infoview | 3,478 MB | 1,094 MB |
| the 500,001-line file, infoview | 3,519 MB | 1,386 MB |
| `PartialSums.lean` checked, infoview | 5,158 MB | 3,435 MB |
| two large files of PrimeNumberTheoremAnd checked, infoview | 9,104 MB | 7,737 MB |

### M9: idle CPU (the whole tree, % of one core, five 10 s windows after 20 s of quiet)

| Session | Median [range] |
|---|---|
| `big5k.lean`, a wide file, infoview; editor focused | 7.1 % [7.0–7.4] |
| the 500,001-line file (one window) | 1.5 % |
| `PartialSums.lean` checked, infoview | 1.7 % [1.5–1.8] |

### M10: under 24 burners

`PartialSums.lean` open; Restart File to the end of re-elaboration, five times; then 20 keys on a new
comment line; first without, then beside 24 `/usr/bin/yes`. The machine's load average was 82–87 from
other work throughout, so the two phases differ by that load, not by the burners: the goal-latency
ratio is not recorded. Key → swap, median / p95: 7.4 / 13.0 ms without, 7.2 / 15.8 ms with the
burners.

### M11 and M12

M11: Quick Open Enter to `$/lean/fileProgress` with nothing left, five fresh opens each (the tab
closed between), on PrimeNumberTheoremAnd at `938912b`: `ZetaAppendix.lean` (5,805 lines) 203 s
[124–348], `Wiener.lean` (4,391 lines) 159 s [141–181]. The machine's load average was 72 to 86
throughout, so these are not quiet-machine figures; IDEiL's M11 target is set against `lean`
([`elaboration-parity.md`](elaboration-parity.md)).

M12: with both files open and elaborated, ten Quick Open switches between the two tabs started **0**
re-elaborations (each file keeps its worker while its tab is open).

### What each VS Code method sees

- Every latency starts at the event's creation inside Chromium and ends at the end of the swap or at
  the presentation feedback; the operating system's input path and the display are in neither app's
  figures.
- A DevTools wheel event is a notch; precise deltas reach the editor only through a synthesized scroll
  gesture, which has no momentum phase, so a recorded trackpad trace is not replayed on this side.
- Resizes are programmatic (`window.resizeTo`), one layout per call; a dragged edge is not exercised.
- The infoview's frame time is not taken: M7 stops at the DOM change, before its paint.
- The end of elaboration is the server's `$/lean/fileProgress` with an empty list, read from the
  extension's log, not the last painted squiggle.
- Not measured: the light theme; physical input; M10's goal-latency ratio and M11 on a quiet machine.

## IDEiL's column

**What.** `bash scripts/parity.sh --gate --rok DIR --pfm DIR --pnt DIR`: every part of the runner on a
test build (`.lake/build/bin/ideil-gui`), on hidden background instances (`scripts/gui-drive.sh`: never
active, no real input), each measured stretch under the machine-wide timing lock. The frame-loop
scenarios (live resize, the wheel through GLFW's own input path, taps through the app's own event
queue, the idle loop) are those of the feel runner, `tests/parity/ideil/feel.sh`; the figures are read
from the frame trace (`IDEIL_GUI_TRACE=1`, read by `scripts/trace-stats.py`) and from the runner's
probes; `tests/parity/ideil/parity.py` sets each beside VS Code's number and its target.

**Machine and display.** The same Apple M2 Ultra; a 1920 × 1080 display at 1×, 60 Hz. Recorded in
November 2026 on a quiet machine: one-minute load average 1.5 to 2.6 during the frame-loop and launch
parts, up to 9.1 during M10's burners and M11.

**Result.** `parity: PASS`, every failing row checked.

| Metric | Figure | IDEiL | VS Code | Target |
|---|---|---|---|---|
| M1 | live frames a second, caret at column 5 / 200 | 122 / 122.7 | 117.5 / 117.4 (at 120 Hz) | at least 45 at 60 Hz |
| M1 | live frames one refresh apart | 100 % / 100 % | 97.8 % | at least 70 % |
| M1 | document column 0 moves while the side bar keeps its width | 0 points / 0 points | 0 | 0 |
| M1 | editor groups' width when the side bar first changes | it never changed | 220 points | at most 220 |
| M2 | points per notch, single / in a burst | 50 / 50 | 50 | 50 ± 1 |
| M2 | points per GLFW step of precise deltas | 12.5 | 12.8 | 12.5 ± 0.1 |
| M2 | every GLFW scroll event reaches the reducer; offsets monotone | yes; yes | yes; — | yes |
| M2 | a trackpad trace at 60 Hz against 120 Hz, distance off by | 0 % | — | at most 5 % |
| M2 | frames a second while a 120 Hz notch stream scrolls | 59.8 | 120 (at 120 Hz) | at least 55 at 60 Hz |
| M3 | keystroke to swap, p95 / median (n 42) | 9.19 / 7.99 ms | 10.9 / 5.3 ms | p95 at most 12; median at most 5.3 |
| M3 | input to swap, woken from idle, p95 / median (n 39) | 12.72 / 10.88 ms | 10.9 / 5.3 ms | p95 at most 12; median at most 5.3 |
| M5 | Go to File Enter to the text drawn | 15.9 ms | 38 ms | at most 38 |
| M5 | Enter to the end of elaboration, first open / later open | 16.07 s / 3.82 s | 16.0 s / 7.8 s | within 10 % |
| M6 | Go to File Enter to the 500,001-line file drawn | 91 ms | 113 ms | within 1 s |
| M6 | key work at its end, p95 (n 31) | 5.89 ms | — | at most 8 |
| M6 | far jump, the slowest frame's work: Cmd-Down / Go to Line / the thumb to the end | 2.72 / 2.96 / 4.48 ms | 12 / 9 / — ms (to the first frame) | at most 8.3 |
| M6 | 500,001 declarations, key work p95 at the start / middle / end (n 15 each) | 8.84 / 7.16 / 6.55 ms | — | at most 8 |
| M6 | 500,001 declarations, Go to Line far jump, the slowest frame's work | 2.34 ms | 9 ms | at most 8.3 |
| M7 | cursor move to the goals drawn, median (n 10; p95 73.4 ms) | 48.5 ms | 91 ms | at most 91 |
| M8 | GUI and workers, `PartialSums.lean` checked, infoview open | 3,525 MB (the GUI 247) | 5,158 MB | at most 5,158 |
| M9 | idle CPU with the file checked (GUI and workers) | 3 % | 1.7 % | at most 1 % |
| M9 | idle CPU inside an `idle` step / with no script | 1.9 % / 2.0 % | 7.1 % (the tree) | at most 1 %; within 0.2 points |
| M10 | goal latency beside 24 burners / idle (n 5 each: 2.06 s / 1.88 s) | 1.1 × | — | at most 1.2 |
| M10 | scripted keys' p95 beside 24 burners / without (7.15 / 10.32 ms) | 0.69 × | — | at most 1.2 |
| M12 | switches that re-elaborated, of 4; Enter to the tab drawn, max (median 13.6 ms) | 0; 19.6 ms | 0 of 10; — | 0; at most 1 s |

M4 printed no figure in this run; M11's figures are in [`elaboration-parity.md`](elaboration-parity.md).
The rows above that miss their target (M3's medians and woken p95,
the declarations file's key work at its start, M9) are `report` rows.

### The layout during a shrink (M1), frame by frame

The feel runner's resize scenarios (`bash tests/parity/ideil/feel.sh <out> resize-c5 resize-c200
resize-info resize-split resize-grow-c200`): the window shrunk by its right edge from 1500 to 600
points in 90 steps 8 ms apart, inside the event dispatch, so every step is a live frame; 1 pixel a
point, cell 7.00 × 18 points; read from the frame trace (`scripts/trace-stats.py --json`). Recorded
in November 2026, load average 7 to 13.

| Scenario | IDEiL | VS Code |
|---|---|---|
| caret at column 5 (`resize-c5`) | editor text x 291 points in all 90 live frames: 0 points of movement | 0 points |
| caret at column 200 (`resize-c200`) | text x 291 and the scroll (91 columns) in every frame; document column 0 at −346 points throughout | 0 points, the scroll kept |
| side bar, one editor group | 196 points in every frame (the editor part still 348 points at 600) | keeps its width while the editor is above its minimum |
| two groups (`resize-split`) | the side bar keeps 196 points until the editor part is at its 442 points (two groups of 220; window 694), then 192, 182, 172 and 170 (window 660); the right group's text moves 5 points for every 10 of the drag and never jumps | the side bar keeps its width until the left group is 220 points (window 770–780), then 170 |
| with the infoview at 280 points (`resize-info`) | both keep their widths down to a window of 753 points; then the side bar 196 → 170 (window 750 to 720), then the infoview 280 → 170 (to 617); nothing is hidden | no such part |
| growing, 900 → 1500 (`resize-grow-c200`) | the editor takes the room; text x 291, side bar 196 | the editor takes the room |

The two-group threshold is the part table's: `48 + side bar + 4 + (2 × 220 + 2) + 4`; VS Code's is
about 20 points lower at the same side bar width because its workbench has no margins or gaps between
the parts. One layout takes 2 µs when no pane gives way and 5 µs when panes do
(`LeanTests/PointLayout.lean` prints it).

### Frame pacing on hidden instances at 120 Hz

The feel runner's `type` (40 scripted keys 60 ms apart) and `taps` (taps posted into the app's own
event queue while the loop idles) scenarios, the display's rate taken as 120 Hz; recorded in
November 2026 at a load average of 14 to 18; `scripts/trace-stats.py` on the traces.

| Figure | `type` | `taps` |
|---|---|---|
| frames a second while frames follow each other / share one 120 Hz refresh apart | 110.8 / 94.1 % | 112.1 / 89.5 % |
| frame work, step start to the work's end, median / p95 | 2.80 / 5.04 ms | — |
| scripted key, step start to swap, median / p95 | 5.63 / 14.59 ms | — |
| input to swap, woken from idle, median / p95 (n 16) | — | 7.2 / 25.9 ms |
| idle wake to the event's dispatch, median / p95 | — | 0.03 / 8.75 ms |

With `IDEIL_GUI_REFRESH=60` the trace records a pace of 60 frames a second.

### What IDEiL's figures do not show

- The two columns were taken on different displays: IDEiL's at 60 Hz, VS Code's at 120 Hz. The rate
  rows' floors scale with the display's rate the run paced to; the rates themselves are not
  comparable across the two columns.
- Hidden instances are never on screen: the window server's composition and the display are not in
  these figures. Live resize on screen is measured apart ([`live-resize-flicker.md`](live-resize-flicker.md)).
- The scripted resize posts a step every 8 ms inside the event dispatch, as AppKit's live resize
  does, but it is not a dragged edge.
- No physical input: wheel, trackpad and keys are injected through the app's own GLFW path.
