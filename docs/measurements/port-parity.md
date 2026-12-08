# The app on AppKit and Metal against the figures measured on raylib

The GUI draws with the Metal backend in AppKit's native view and links no library outside the macOS
SDK (`docs/design/native-view.md`). This record holds its parity figures (`scripts/parity.sh`, the
metrics of `vscode-parity.md`) beside the figures measured on the same machine with the GUI on raylib
(its OpenGL surface and GLFW's window and input), from two sources: the "today" figures that were
measured before the port began, and the two executables measured one after the other on one tree
(`metal-parity.md`).

## Set-up

`bash scripts/parity.sh --gate --out <dir>` on the test build `ideil-gui` (the same Lean, C and
Objective-C as the product `ideil-gui-product`, with the test hooks the scripts need), M2 Ultra,
2 December 2026, hidden background instances, under the machine-wide timing lock; load averages
2.3 to 4.0. The display reported 60 Hz, so the rates' floors are those of a 60 Hz display.
`parity: PASS (8 failing rows checked, 24 reported)`. Idle CPU again with `tests/parity/ideil/feel.sh`
(`idle-none`, `idle-step`), the same load.

## Figures

| Metric | Before the port (raylib, OpenGL) | raylib and Metal on one tree | AppKit and Metal (this build) |
|---|---|---|---|
| M1 live frames/s while the window shrinks, caret c5 / c200 | — | 177 / 122.2 (raylib), 113.9 / 116.4 (Metal) | 125.8 / 125.8 |
| M1 live frames one refresh apart | — | 100 % / 100 % | 100 % |
| M1 document column 0 moves during the shrink | — | 0 pt / 0 pt | 0 pt |
| M2 points per notch, in a burst, per precise step | 50, 50, 12.5 | 50, 50, 12.5 | 50, 50, 12.5 |
| M2 frames/s under a 120 Hz notch stream | 118.7–119.2 (120 Hz display) | 60.3 / 60.4 (60 Hz) | 60.4 (60 Hz) |
| M3 keystroke to swap, median / p95 (Metal: to the present call's return, no drawable; not comparable with the OpenGL columns, see below) | frame work 2.80 / 5.04 ms; key to swap 7.99 / 9.19 ms (60 Hz) | 4.64 / 5.49 ms (raylib), 3.2 / 3.74 ms (Metal) | 2.79 / 3.23 ms |
| M3 input to swap, woken from idle, median / p95 (Metal: likewise, not comparable) | 7.2 / 25.9 ms (load 14–18); 10.88 / 12.72 ms (quiet, 60 Hz) | 4.77 / 5.95 ms (raylib), 3.41 / 4.22 ms (Metal) | 3.2 / 10.71 ms |
| M4 launch, exec to the first frame, median of 3 (Metal: to the first present call; not comparable) | 337–386 ms | 292.0 ms (raylib), 269.8 ms (Metal) | 253.6 ms |
| M6 Go to File to the text drawn | — | 70.9 ms (raylib), 68.6 ms (Metal) | 90.6 ms |
| M6 key work p95, 500,001 lines | 5.89 ms | 5.27 ms (raylib), 5.05 ms (Metal) | 5.55 ms |
| M6 far jumps, slowest frame (C-End, Go to Line, thumb) | — | 2.48, 2.7, 3.28 ms (raylib); 2.54, 2.61, 3.41 ms (Metal) | 2.41, 2.51, 3.2 ms |
| M6 declarations, key work p95 (start, middle, end) | — | 8.38, 6.75, 6.74 ms (raylib); 8.9, 6.82, 6.88 ms (Metal) | 8.77, 7.2, 7.04 ms |
| M9 idle CPU of the GUI process | 1.9–3 % | 0.4 % (raylib), 0.6 % (Metal) | 1.5–2.0 % |

## What the figures say

- **M1.** The live-resize hook (`anim`, `c/ideil_gui_inject3.m`) puts its steps on a grid of absolute
  times, so each step gives one live frame and the rate is the steps' rate (8 ms apart: 125 a second).
  The earlier figures of 177 and 114 came from the hook's wait after each frame, which an event of the
  OpenGL window's run loop ended early (`metal-parity.md`). With steps 2 ms apart, as fast as frames
  can come, Metal gives 134 to 154 live frames a second and the OpenGL build 109 to 127
  (`docs/design/live-resize.md`, "Measurements").
- **M2.** The display reported 60 Hz during these runs; the notch stream is drawn at the display's
  rate. The distances are the same.
- **M3, M4: not comparable until measured on a visible window.** Every figure here is from a hidden
  instance. On Metal a hidden window acquires no drawable (`docs/measurements/display-link.md`, "What is
  measured"), so its "swap" stamp is the return of a present call that copied nothing and showed nothing;
  the raylib builds swapped a real OpenGL surface. The Metal key, input and launch figures therefore leave
  out the drawable's acquisition, its copy and its way to the screen, and they say nothing about which
  build shows a key sooner. The measurement that may be set beside the OpenGL figures is the one on a
  visible window, with the screen's answer per frame (`docs/hand-tests/frame-pacing.md`, check 7).
- **M6.** Key work and far jumps are within noise of the earlier figures. Go to File (90.6 ms) is
  slower than in the one-tree run; it is one measurement of a picker's open, well inside its bound of
  1,000 ms. The declarations row at the start misses its 8 ms bound on every build alike (a row of the
  lowering, not of the backend).
- **M9.** The idle CPU is under 3 % of a core. The Metal executable of `metal-parity.md`, run in the
  same minutes, gives the same figure (1.6 to 1.7 %, against 1.5 to 1.8 % for this build): the figure
  follows the machine's state, not the switch.

Resize flicker on real drags (`tests/gui/flicker_check.sh`, under the GUI lock): 25 drags, 2,189
frames, 0 affected; the control 2 of 2 drags affected (`live-resize-flicker.md`).

Not measured here: M8 (memory; its test project does not check within its time on this machine) and
M5, M7, M10 to M12 (not parts of the quick set).
