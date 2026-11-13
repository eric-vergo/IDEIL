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

Sessions of 2026-11-12, 23:56–00:14 UTC (`feel`, `launch`, `large`) and 2026-11-13, 00:44–01:54 UTC (`lean`, `pnt`); load averages
8–86 over one minute (other agents' suites).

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
| far jump from the top, input → first frame showing the lines: C-End (Cmd-Down), 3 runs | **12 ms** [12–13] |
| far jump: Go to Line 375000 (Ctrl-G, Enter), 3 runs | **9 ms** [9–9] |
| far jump: the scroll bar's slider dragged to the end | no figure (a slider drag over CDP did not move the view) |

The far-jump rows (FX7, `metrics.mjs` `farJumps`, session `large`, load average 8.2 at the start) are in-page
`requestAnimationFrame` times, not presentation; VS Code shows the file uncoloured in its large-file mode, so it has no
colours to catch up.

VS Code switches on its large-file mode (no tokenisation and some features off) above 300k lines.

### M5 — file open (Rokicki `PartialSums.lean`, 295 lines, Mathlib imports)

Quick Open by absolute path, Enter, five times (the tab closed between, which ends the file's worker).

| Figure | Median [range] |
|---|---|
| Enter → the file's text in the editor | **38 ms** [30–78] |
| Enter → the Lean server's `$/lean/fileProgress` with nothing left to process (every diagnostic published before it) | **7.8 s** [7.4–16.0] (the first open 16.0 s, the four later 7.4–8.0 s) |

### M7 — infoview after a cursor move

Cursor Down / Up between lines 60 and 61 (column 3) of `PartialSums.lean`, whose goals differ by the hypothesis
`hN`; ten moves.

| Figure | Median [range] |
|---|---|
| keydown in the workbench → the infoview webview's DOM shows (or drops) `hN` | **91 ms** [69–361] (n 10; one outlier 361) |


### M10 — under 24 default-QoS burners

`PartialSums.lean` open; "Lean 4: Server: Restart File" from the command palette, its Enter to the Lean server's
end of processing, five times; then 20 keys on a new comment line (file reverted after); first without, then
beside 24 `/usr/bin/yes`. **The "idle" phase was not idle**: the machine's load average was 82–87 from other
agents during the whole session (`load.json`), so the ratio below says nothing about VS Code and is not a target.

| Figure | Without burners | With 24 burners |
|---|---|---|
| Restart File → end of re-elaboration, median [range] | 163 s [128–260] | 38 s [29–107] |
| key → swap, median / p95 | 7.4 / 13.0 ms | 7.2 / 15.8 ms |
| key → presentation, median / p95 | 23.6 / 30.0 ms | 23.7 / 33.5 ms |

(The restart takes far longer than M5's open, 7.8 s: the command also refreshes the file's dependencies. Not
analysed further.)

### M11 — elaboration of large files (PrimeNumberTheoremAnd, an APFS copy of `/tmp/pnt7` at `938912b`)

Quick Open Enter → `$/lean/fileProgress` with nothing left (the full diagnostics), five fresh opens each (the tab
closed between; the worker ends with it). **The machine's load average was 72–86 throughout** (other agents'
builds and suites, 24 cores), so these are not the numbers of a quiet machine: SCALE-PNT measured `lake env lean`
at 17.6–21 s (ZetaAppendix) and 8.8 s (Wiener) at load ≈ 8.

| File | Lines | VS Code (lean4 extension, `lake serve`, `Elab.async` on), median [range] |
|---|---|---|
| `PrimeNumberTheoremAnd/IEANTN/ZetaAppendix.lean` | 5,805 | 203 s [124–348] |
| `PrimeNumberTheoremAnd/Wiener.lean` | 4,391 | 159 s [141–181] |

For the gate (M11 is relative: ≤ 1.1 × `lake env lean` and first full diagnostics ≤ VS Code's) the two must be
measured in the same quiet window as EN5's `elab-parity.sh`; `bash tests/parity/vscode/run.sh pnt --runs 5
--project <copy>` does the VS Code half.

### M12 — return to an elaborated file

Both files open and elaborated; Quick Open to the other tab, ten switches.

| Figure | VS Code |
|---|---|
| re-elaborations after a switch (Lean log: new "processing" notifications for that file within 3 s) | **0 of 10**: each file keeps its worker while its tab is open |
| time to the finished state | immediate: the diagnostics and goals are kept; the harness's "shown" figure (52 ms [38–119]) only bounds the switch's first frame, its text check matched any editor and is not a text-drawn time |

### M8 — memory (resident set, sum over the copy's process tree)

| Session, files open | Total | main | renderers | GPU and utility helpers | extension hosts | Lean (lake serve, watchdog, workers) |
|---|---|---|---|---|---|---|
| `feel`: big5k + wide, infoview | 3,478 MB | 269 | 1,253 (2) | 597 (5) | 265 (2) | 1,094 (3) |
| `large`: 500k-line file, infoview | 3,519 MB | 282 | 902 | 536 | 412 | 1,386 |
| `lean`: `PartialSums.lean`, infoview | 5,158 MB | 249 | 853 (2) | 353 (4) | 268 (2) | 3,435: lake serve 671, watchdog and worker 2,764 (2) |
| `pnt`: ZetaAppendix + Wiener (both elaborated), infoview | **9,104 MB** | 187 | 617 (2) | 283 (4) | 280 (2) | 7,737: lake serve 587, watchdog and two workers 7,150 (3) |

### M9 — idle CPU (whole tree, % of one core, five 10 s windows after 20 s of quiet)

| Session | Median [range] |
|---|---|
| `feel` (big5k, wide, infoview; editor focused) | **7.1 %** [7.0–7.4] |
| `large` (one window) | 1.5 % |
| `lean` (`PartialSums.lean` elaborated, infoview) | **1.7 %** [1.5–1.8] |
| `pnt` (two large files elaborated; one window) | 1.4 % |
## Targets for FE2

The gate side of each row is PLAN-7 §3.1's; this table fills in the VS Code numbers it refers to. "Same method"
says which IDEiL figure (FE1 trace, FE2 probes) to compare with.

| Metric | Gate (PLAN-7) | VS Code number to gate against | Same method on IDEiL |
|---|---|---|---|
| M1 rate | ≥ VS Code's rate | **117 frames/s**, **97.8 %** one refresh apart, 0 % stale (programmatic width steps) | FE1 live frames (`k=live`) during an `anim` shrink; IDEiL's floor 90 / 70 % stays |
| M1 layout | text x 0 pt while the editor is above its minimum; side bar constant until the editor reaches 220 pt | VS Code: text x **0 pt**; side bar **300 pt until the editor group is 220 pt** (window 770–780), then 170 | FE1 `tx`, `side`, `ed` |
| M2 distance | N notches in a frame = N × 50 pt | **N × 50 px exactly**, N = 1…10; precise deltas × 1.28 | FE5's stub checks; FE1 `wv` and `sl` |
| M2 rate | ≥ 110 frames/s while moving | **120 frames/s** (wheel events at 120 Hz), 119.2 (precise gesture) | FE1 frames while `sl` changes |
| M2 latency (report) | — | wheel → swap **15.8 ms** median | FE1 input → swap of wheel frames |
| M3 | p95 ≤ 12 ms and ≤ VS Code's median and p95 | key → swap **5.3 ms** median, **10.9 ms** p95 | FE1 input → swap (GLFW path, `taps`) |
| M4 | ≤ VS Code | first contentful paint **800 ms**; editor restored 810 ms; text by 907 ms | `gui-launch` main → first frame (and bundle `open -n` → first frame) |
| M5 text | ≤ VS Code | **38 ms** (Enter → text) | open command → first frame with the text |
| M5 diagnostics | within 10 % of VS Code | **7.8 s** to the end of elaboration (warm imports) | open → engine idle with diagnostics, same file |
| M6 | open ≤ 1 s, keystroke work ≤ 8 ms at 500k lines | open **113 ms**; key → swap 5.0 ms median, 11.6 ms p95 | FE2's generated 500k fixture |
| M7 | ≤ VS Code | **91 ms** (key → infoview DOM) | `expect goals` arrival timestamps |
| M8 | ≤ VS Code's sum, same files | **5,158 MB** with `PartialSums.lean` (Lean 3,435 of it); 3,478 MB with big5k + wide; 3,519 MB with the 500k file | `ps` of the GUI, every worker, web content processes |
| M9 | ≤ 1 % and ≤ VS Code | **1.7 %** with `PartialSums.lean`; 7.1 % with big5k + wide + infoview focused | idle CPU inside an `idle` step |
| M10 | goal ≤ 1.2 × idle under 24 burners; keystroke p95 unchanged | keystroke: key → swap p95 13.0 → 15.8 ms with the burners; the goal-latency ratio was **not measured validly** (the machine was at load ≈ 85 in both phases) | same file, same burners |
| M11 | ≤ 1.1 × `lake env lean`; first full diagnostics ≤ VS Code's | ZetaAppendix **203 s**, Wiener **159 s** at load ≈ 80 (not a quiet-machine figure: re-measure beside EN5's run) | EN5's `elab-parity.sh` on the same copy |
| M12 | ≤ 1 s, no re-elaboration | **0 re-elaborations in 10 switches**; the finished state is back at once | EN6's tab switch / Back scripts |

## What each method sees and cannot see

- **Traces are app-level.** Every latency starts at the event's creation inside Chromium (CDP injection) and ends
  at the end of the swap or at the presentation feedback. The OS input path (HID, WindowServer, `NSEvent`) and the
  display after presentation are in neither app's numbers; the owner's hand check covers them.
- **CDP wheel events are notches.** Whatever `deltaY`, VS Code takes a CDP `mouseWheel` as one notch (50 px).
  Precise deltas reach it only through `Input.synthesizeScrollGesture`, which carries no momentum phase. A real
  trackpad trace (with momentum) cannot be replayed: M2's trace-replay row and momentum are hand checks.
- **Resizes are programmatic.** `window.resizeTo` relayouts the window one step per call; AppKit's live-resize mode
  and a dragged edge are not exercised, and the rate is bounded by the 8.3 ms step, not by a drag.
- **The infoview's frame time is not taken.** Chromium throttles animation frames in the infoview's cross-origin
  webview frame; M7 and M10 stop at the DOM mutation (MutationObserver), before its paint.
- **Elaboration end is the server's word.** M5 and M11 end at `$/lean/fileProgress` with an empty list in the
  extension's message log (polled every 10 ms; the log's own time stamps are whole seconds), not at the last
  painted squiggle.
- **Memory is RSS.** Shared pages count once per process; no footprint or compressed memory.
- **Chromium's sandbox is off** in the copy (the seatbelt fence replaces it); the effect on these numbers is
  expected to be small (helper start-up), not measured.
- **The window is visible but not frontmost** (CDP focus emulation); a frontmost window may pace differently.

## Not measured, and why

- Light theme (only the default dark theme was run).
- The 1,155-line Mathlib file of PERF-PARITY §1 (not in the fixtures; big5k and the Rokicki file were used).
- Physical input of any kind, momentum, a dragged window edge, photons: no capture tool (decision 29), no real
  input to the copy; the owner's hand checks.
- **M10's goal ratio**: both phases ran on a machine loaded by other agents (≈ 85), so idle and loaded differ by
  noise, not by the burners. Re-run `run.sh load` on a quiet machine.
- **M11 on a quiet machine**: as above (load ≈ 80); re-run `run.sh pnt` beside EN5's `elab-parity.sh`.
- **M12's time to the drawn tab**: the text check of the switch matched any editor; only "no re-elaboration" is
  measured.
- **M2's monotone check** in 2 of 5 runs: not analysed (see M2).
