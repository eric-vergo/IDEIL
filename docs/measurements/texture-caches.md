# The texture caches in Lean: frames, launch and memory

The glyph atlas, the glyph table and the stores of masks and pictures are decided in Lean
(`IdeilGui/Atlas.lean`, `IdeilGui/MaskStore.lean`, `IdeilGui/Caches.lean`); the native side
rasterises, decodes and carries out Lean's texture commands. This record compares the build before
that change (commit `5a0a4c13c`) with the build that has it (branch head of the change): the same
test executable `ideil-gui`, the same machine, the same session. The design is in
[`docs/design/pixel-chrome.md`](../design/pixel-chrome.md) ("The atlas and the texture caches in
Lean").

## Set-up

Hidden background instances (`IDEIL_GUI_BACKGROUND=1`, never on screen), on the M2 Ultra, 2 December
2026, the two builds in separate checkouts.

- **Frames (M2, M3)**: `bash scripts/parity.sh --only feel` three times for each build, the second and
  third runs of the two builds in turn (one-minute load average 1.6 to 2.2 for those; 6.0 to 6.8 for the
  first pair), and from each run's frame trace the median time from a frame's begin to the end of its
  flush (`ftc` lines, `b` to `w`) and of its Lean side (`ft` lines, `t0` to `tl`).
- **The large files (M6)** and **launch (M4)**: `bash scripts/parity.sh --only big,launch` once for each
  build (load average 6.0 to 6.8).
- **Memory**: the peak resident set (`ps -o rss`, sampled every 50 ms) of a hidden instance that opens
  `tests/fixtures/math/Doc.lean` with the math preview on at 2×, waits for its nine formulas, pages
  down twice, goes back to the top and waits three seconds; three runs of each build in turn.
- **Pixels**: `bash tests/gui/golden.sh` on the new build (all fourteen goldens).
- **The cost of an ask**: the time from a glyph's request to the Lean thread to its answer, summed
  over a launch, from a counter compiled into a scratch build only.

## Figures

| Figure | Before | After |
|---|---|---|
| typing (`type`, about 282 frames): frame's begin to its flush, median, the second and third pairs | 1.80, 1.76 ms | 1.82, 1.77 ms |
| typing: the frame's Lean side, median, the same runs | 2.45, 2.47 ms | 2.53, 2.34 ms |
| M3 keystroke to swap, median, the same runs | 7.97, 8.25 ms | 8.46, 7.34 ms |
| a 120 Hz notch stream (`wheel-stream`, 130 frames): begin to flush, median | 1.08, 1.04 ms | 1.07, 1.08 ms |
| M2 frames per second while the notch stream scrolls (display at 60 Hz) | 60.2, 60.3 | 59.8, 60.2 |
| M6 key work at the end of the 500,001-line file, p95 | 4.86 ms | 4.08 ms |
| M6 declarations, key work at the start, the middle, the end, p95 | 9.04, 7.44, 6.86 ms | 8.76, 7.11, 6.83 ms |
| M6 Go to File Enter to the text drawn | 69.5 ms | 70.3 ms |
| M4 launch, exec to the first swap, median of three | 268.2 ms | 295.7 ms |
| memory, peak resident set on the math document (three runs) | 219.1, 219.1, 220.4 MB | 221.4, 221.3, 220.6 MB |
| goldens, differing pixels (14 shots) | 0 | 0 |

The first frames rasterise about 2,600 glyphs (the measured faces of `UiMetrics` and the editor's
warm-up set): each is one ask of the Lean thread, which took 7.7 µs on average and 20 ms in all for
that launch. In a first build of the change the glyph table was a hash table in a reference that
threads share, whose value the runtime copies on each change: the asks then grew to 38 µs each and
58 ms in all; the balanced tree keeps each change to one path.

## What the figures do not show

- The launch figure is one run of three launches for each build at a load average of 6; the ask's
  20 ms is the part of the difference that the asks added. The asks are gone: the lowering reads the
  caches in Lean and rasterises the missing glyphs in batches
  ([`lowering-caches.md`](lowering-caches.md): launch 279.5 ms).
- The memory figure is the GUI alone on one document; the change adds about 2 MB of peak resident set
  there (the Lean glyph table and the transient buffers of the asks). Memory with the engine and a
  checked project (the parity runner's M8) was not measured: its project copy was not on this machine.
- Hidden instances are never on screen; the window server's share is not in these figures.
