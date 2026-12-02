# Glyphs lowered from Lean's caches: launch, frames, large files

The lowering of a frame reads the glyph table, the text metrics and the textures of the masks and
pictures from the caches' view in Lean (`IdeilGui/LowerText.lean`, `IdeilGui/Lower.lean`,
`IdeilGui/Caches.lean`), and the drawing code never asks the Lean thread for a glyph or a picture.
The missing glyphs of a lowering are rasterised in one main-thread call and placed in one batch. The
design is in [`docs/design/pixel-chrome.md`](../design/pixel-chrome.md) ("The atlas and the texture
caches in Lean").

## Set-up

Hidden background instances (`IDEIL_GUI_BACKGROUND=1`), on the M2 Ultra, 2 December 2026, the test
executable `ideil-gui` of the change's branch: `bash scripts/parity.sh --gate --only feel,launch,big`
once (one-minute load average 2.5 to 2.9 during the feel and launch rows). The figures before the change
are those of [`texture-caches.md`](texture-caches.md) and of its review on the same machine: the build
before the caches moved to Lean launched in about 289 ms under the reviewer's load, the build with the
per-glyph asks in about 323 ms.

## Figures

| Figure | With the asks | This change |
|---|---|---|
| M4 launch, exec to the first swap, median of three | about 323 ms (review), 295.7 ms (record) | 279.5 ms |
| M3 keystroke to swap, median | 8.46, 7.34 ms | 8.55 ms |
| M3 keystroke to swap, p95 | — | 12.68 ms |
| M2 frames per second while a 120 Hz notch stream scrolls (display at 60 Hz) | 59.8, 60.2 | 60.2 |
| M6 Go to File Enter to the text drawn | 70.3 ms | 70.0 ms |
| M6 declarations, key work at the start, the middle, the end, p95 | 8.76, 7.11, 6.83 ms | 8.77, 7.25, 6.69 ms |
| goldens, differing pixels (14 shots) | 0 | 0 |
| `parity.sh --gate` (failing rows) | PASS | PASS |

The launch is below the build before the caches moved to Lean: the about 2,600 glyphs of the first
frames are rasterised in a few batched calls instead of one hand-off each. The frame figures are within
the spread of the earlier runs.

## What the figures do not show

- One parity run, not three alternating runs of two builds: the before figures are from the earlier
  records, so a difference of a few per cent is not a measurement of this change.
- M8 (memory with the engine and a checked project) was not measured: its project copy (`/tmp/rok6`) is
  not on this machine, and nothing was fetched.
- The mask store's use mark: a use is two path copies of balanced trees; it was not timed apart from
  the frames.
