# The frame lowered in Lean: frames and pixels

The GUI's stored layers (the pixel chrome, the canvas tiles, the cell decorations, the cursor) are
kept and lowered to the drawing interface's primitives in Lean (`IdeilGui.Lower`, `IdeilGui.Prim`),
and the C side draws one byte array of primitives a frame (`c/ideil_gui_pxplay.c`). This record
compares the build before that change (commit `5a0a4c13c`, the op store and its replay in C) with the
build that lowers in Lean: the same test executable `ideil-gui`, the same machine, the same session.
The design is in [`docs/design/pixel-chrome.md`](../design/pixel-chrome.md) ("The frame as
primitives").

## Set-up

Hidden background instances (`IDEIL_GUI_BACKGROUND=1`, never on screen), recorded on 2 December 2026
on the M2 Ultra, with other work on the machine; the one-minute load average at each run's start is
given beside it.

- **Pixels**: `bash scripts/gui-regress.sh --flow golden` (all fourteen goldens, `IDEIL_GUI_SCALE=2`).
- **Frames**: `bash scripts/parity.sh --only feel` four times on the first build and three times on
  the second (the second build's first run is `parity.sh --gate`, the whole quick set, which passed),
  interleaved. From each scenario's frame trace, the time from a frame's begin to the end of its flush
  (`ftc` lines, `b` to `w`): this holds the lowering, the encoding and the C side's drawing.
- **M6**: the 500,001-line file and the file of 500,001 declarations (`parity.sh --only big` on the
  first build, the `--gate` run on the second).

## Figures

| Figure | Op store in C | Lowered in Lean |
|---|---|---|
| goldens, differing pixels (14 shots) | 0 | 0 |
| typing (`type`, about 280 frames), begin to flush, median | 1.22, 1.82, 1.83, 1.67 ms | 1.84, 1.28, 1.79 ms |
| a 120 Hz notch stream (`wheel-stream`, about 130 frames), begin to flush, median | 0.74, 1.03, 1.06, 0.82 ms | 1.07, 0.87, 1.26 ms |
| a live resize (`resize-c200`, about 90 frames), begin to flush, median | 1.64, 1.51, 1.62, 1.34 ms | 1.63, 1.60, 1.68 ms |
| M2 frames/s under the 120 Hz notch stream | 60.2, 60.2, 60.1, 60.3 | 60.0, 60.2, 60.2 |
| M3 keystroke to swap, median | 4.10, 7.95, 8.32, 6.05 ms | 8.85, 4.32, 7.95 ms |
| one-minute load average at the run's start | 10.3, 2.0, 1.9, 2.0 | 6.6, 5.7, 3.2 |

| M6 (one run each) | Op store in C | Lowered in Lean |
|---|---|---|
| open: Go to File Enter to the text drawn | 72.7 ms | 86.6 ms |
| key work at the end of the 500,001-line file, p95 | 5.45 ms | 5.75 ms |
| far jump, C-End: the slowest frame's work | 3.14 ms | 2.48 ms |
| declarations, key work at the start / middle / end, p95 | 8.84 / 6.77 / 6.87 ms | 8.77 / 7.73 / 6.55 ms |

Both builds' typing frames fall into two groups from run to run (about 1.25 and about 1.8 ms), and
the runs of one build differ by as much as the builds do. The second build's first run encoded each
primitive through a list of its words; the other two write the words directly.

## What the figures do not show

- The cost of the lowering alone: it is inside the begin-to-flush figure and is not separated from
  its spread. A frame whose chrome did not change takes the chrome's bytes from the cache.
- Memory was not measured; the frame's bytes are one array a frame, held by the C side until the
  next.
- Hidden instances are never on screen; the window server's share is not in these figures.
