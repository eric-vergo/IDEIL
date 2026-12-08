# The Metal executable beside the raylib one: parity, idle CPU, resize flicker

The quick set of `scripts/parity.sh` (M1 live resize, M2 wheel, M3 keys, M4 launch, M6 the large
files, M9 idle CPU) on `ideil-gui` and on `ideil-gui-metal`, one after the other on the same tree,
M2 Ultra, 2 December 2026, hidden background instances, under the machine-wide timing lock; load
averages 5.4 to 8.4 (other work on the machine). The display reported 60 Hz during these runs.
The design is in [`docs/design/native-view.md`](../design/native-view.md).

`bash scripts/parity.sh --gate --out <dir>` and the same with
`--bin .lake/build/bin/ideil-gui-metal`: both `parity: PASS`.

| Metric | raylib | Metal |
|---|---|---|
| M1 live frames/s, caret c5 / c200 | 177 / 122.2 | 113.9 / 116.4 |
| M1 live frames one refresh apart | 100 % | 100 % |
| M1 document column 0 moves | 0 pt | 0 pt |
| M2 points per notch, burst, precise step | 50, 50, 12.5 | 50, 50, 12.5 |
| M2 frames/s under a 120 Hz notch stream | 60.3 | 60.4 |
| M3 keystroke to swap, median / p95 (not comparable: below) | 4.64 / 5.49 ms | 3.2 / 3.74 ms |
| M3 input to swap (woken), median / p95 (not comparable) | 4.77 / 5.95 ms | 3.41 / 4.22 ms |
| M4 launch, exec to the first swap, median of 3 (not comparable) | 292.0 ms | 269.8 ms |
| M6 Go to File to the text drawn | 70.9 ms | 68.6 ms |
| M6 key work p95, 500,001 lines | 5.27 ms | 5.05 ms |
| M6 far jumps, slowest frame (C-End, Go to Line, thumb) | 2.48, 2.7, 3.28 ms | 2.54, 2.61, 3.41 ms |
| M6 declarations, key work p95 (start, middle, end) | 8.38, 6.75, 6.74 ms | 8.9, 6.82, 6.88 ms |
| M9 idle CPU inside an idle step (no script) | 0.4 % (0.4 %) | 0.6 % (0.8 %) |

**The M3 and M4 rows are not comparable until measured on a visible window.** The runs are hidden: the
raylib executable swapped a real OpenGL surface, while the Metal one acquires no drawable on a hidden window,
so its "swap" is the return of a present call that showed nothing (`display-link.md`, "What is measured").
The visible-window measurement, with the screen's answer per frame, is check 7 of
`docs/hand-tests/frame-pacing.md`.

The M1 live-frame rate in this table depends on the resize hook (`anim` in `c/ideil_gui_inject3.m`),
which waited the step's 8 ms after each live frame: an event the OpenGL window's run loop took ended
that wait early, the Metal window's run loop took none, so the Metal steps were a live frame plus
8 ms apart. With the steps on a grid of absolute times both give one live frame per step, 125.4 to
126.0 a second, and Metal's live frame is the shorter (`docs/design/live-resize.md`, "Measurements").
The declarations row at the start misses its 8 ms bound on both executables alike (a row of the
lowering, not of the backend). Under the GUI lock, with the window visible and in front:
`IDEIL_GUI_EXE=metal bash tests/gui/idle_cpu.sh` 30 ms of CPU in 10 s, editor and web tab (0 %).

Resize flicker on real drags: `tests/gui/flicker_check.sh` on `ideil-gui-metal`, PASS
(`live-resize-flicker.md`, "The Metal executable").
