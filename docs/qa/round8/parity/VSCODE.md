# The VS Code column of the parity metrics

The reference numbers FE2 gates IDEiL on (`docs/PLAN-7.md` §3.1, metrics M1–M12), measured on the pinned VS Code
1.145.3 (commit `dcd3ad6e`) with the lean4 extension 0.0.241 and Lean 4.35.0 (elan), by the harness of
`tests/parity/vscode/` (`docs/decisions/WP7-FE3-vscode-harness.md`). Raw results, one JSON per session, are in
[`vscode/`](vscode/); each holds every sample, its median / p90 / p95 / min / max, and per metric the method and what
it can and cannot see.

**Setup.** Apple M2 Ultra (24 cores, 64 GB); display AW2726DM, 2560 × 1440 at 1× (1 CSS px = 1 point = 1 pixel),
120 Hz; window 1440 × 900 points, visible on the display (not frontmost: the page is told it has focus through
CDP's focus emulation); theme Default Dark Modern; secondary side bar hidden; the lean4 infoview open beside the
editor (its default). Each session runs on a fresh clone of a prepared profile, inside the harness's seatbelt
fence (Chromium's own sandbox off). Five runs per figure unless said; figures are the median with the range
`[min–max]` over runs, and within a run the median and p95 over its samples. The machine was shared with other
agents' builds and suites (the load average is in each JSON); the distances and layout figures do not depend on
it, the latency and CPU figures do.

**Comparing with IDEiL.** FE1's trace gives IDEiL's *input → swap* (`ftc.s` minus the input's arrival); the
VS Code figure to set beside it is **key → swap** below (Chromium's `EventLatency` from the event's creation to
the end of the swap, `LatchToSwapEnd`). VS Code's *key → presentation* (to the presentation feedback, one to two
refreshes later on macOS) has no IDEiL counterpart in the trace. Both inputs are injected at the application
level (IDEiL: its own event queue; VS Code: CDP), so the OS input path is outside both.

## Results

Sessions of 2026-11-12, 23:56–00:14 UTC (`feel`, `launch`, `large`) and LEANTIME (`lean`, `pnt`); load averages
8–32 over one minute (other agents' suites).

### M1 — window width 1500 → 600 points

`window.resizeTo` from the page: 91 steps of 10 points, one per 8.3 ms; side bar dragged back to 300 points
before each run; the infoview group open beside the editor.

| Figure | Caret at column 5 | Caret at column 200 |
|---|---|---|
| frames per second while the width changes (animation frames) | 117.5 [114.5–118.7] | 117.4 [116.6–120] |
| frames one 120 Hz refresh apart | 97.8 % [96.5–98.9] | 97.8 % [97.1–100] |
| frame interval median / p95 | 8.3 / 9.3 ms | 8.3 / 9.2 ms |
| stale frames (window width differs from the laid-out workbench width) | 0 % in every run | 0 % |
| editor text x, range while the side bar keeps its width | **0 points** in every run | **0 points** (the scroll is kept: the caret leaves the view) |
| side bar | 300 points until the left editor group reaches **220 points** (window 770–780), then shrinks to 170 | same |

### M2 — scrolling

| Figure | VS Code |
|---|---|
| distance per CDP wheel event, deltaY 4, 10, 40, 100 or 120 px | **50 px** each (CDP wheel events arrive as notches, whatever their size) |
| N events in one frame (N = 1, 3, 5, 10) | exactly **N × 50 px** in every run (no event lost) |
| 100 events of deltaY 4 | 5,000 px (each a notch, as above) |
| precise (trackpad-like) gesture, `Input.synthesizeScrollGesture` 100 / 400 px | **128** [127–129] / **511** [506–512] px (≈ 1.28 × the gesture: VS Code scales pixel deltas by 50/40) |
| frames per second while wheel events arrive at 120 Hz | **120** [120–120]; 100 % of frames one refresh apart; interval p95 8.4–9.3 ms |
| frames per second during a long precise gesture (2,400 px at 2,000 px/s) | **119.2** [119.2–120] |
| wheel event → swap (EventLatency to `LatchToSwapEnd`), median of run medians | **15.8 ms** [12.2–18.2]; to presentation 26.1 [23.8–29.0] |
| precise gesture event → swap | 11.8 ms [3.6–12.5] |
| offsets monotone per gesture (probe) | 3 of 5 runs; the 2 others had a non-monotone sample that was not analysed (the probe reads recycled gutter nodes) |
| replay of a synthetic fling trace at 120 and 60 Hz | 3,000 px both (60 notches): the CDP path cannot carry a precise trace, see "Not measured" |

### M3 — keystroke

40 keys 60 ms apart on a new line at the end of `big5k.lean`.

| Figure (median of run medians [range]; p95 likewise) | Median | p95 |
|---|---|---|
| **key → swap** (EventLatency to `LatchToSwapEnd`) | **5.3 ms** [4.7–6.8] | **10.9 ms** [10.6–15.1] |
| key → presentation feedback | 21.6 ms [20.8–21.8] | 27.5 ms [26.3–28.3] |
| keydown → the animation frame whose DOM holds the character | 8.1 ms [6.9–8.6] | — |

### M4 — launch

Spawn of the copy (`big5k.lean` in its folder) to the renderer's marks; five warm launches on profile clones, plus
the first launch of the session.

| Figure | Warm, median [range] | First launch |
|---|---|---|
| process start → first contentful paint | **800 ms** [794–803] | 827 ms |
| process start → `code/didRestoreEditors` | 810 ms [806–826] | 843 ms |
| process start → the file's text seen in the editor (upper bound: CDP attaches late) | 907 ms [822–916] | 929 ms |

### M6 — 500,001-line file

| Figure | VS Code |
|---|---|
| Quick Open Enter → its text drawn | **113 ms** [101–199] (first open 199) |
| key → swap at its end, median / p95 (3 runs) | **5.0 ms** [4.9–5.6] / 11.6 ms [10.4–15.8] |
| key → presentation, median | 20.7 ms [19.4–21.5] |
| memory with it open (sum of the tree) | 3,519 MB |

VS Code switches on its large-file mode (no tokenisation and some features off) above 300k lines.

LEANRESULTS

### M8 — memory (resident set, sum over the copy's process tree)

| Session, files open | Total | main | renderers | GPU and utility helpers | extension hosts | Lean (lake serve, watchdog, workers) |
|---|---|---|---|---|---|---|
| `feel`: big5k + wide, infoview | 3,478 MB | 269 | 1,253 (2) | 597 (5) | 265 (2) | 1,094 (3) |
| `large`: 500k-line file, infoview | 3,519 MB | 282 | 902 | 536 | 412 | 1,386 |
MEMROWS

### M9 — idle CPU (whole tree, % of one core, five 10 s windows after 20 s of quiet)

| Session | Median [range] |
|---|---|
| `feel` (big5k, wide, infoview; editor focused) | **7.1 %** [7.0–7.4] |
| `large` (one window) | 1.5 % |
CPUROWS
