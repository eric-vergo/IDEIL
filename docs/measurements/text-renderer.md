# One text renderer: launch and memory

The GUI draws and measures all of its text with CoreText (`c/ideil_gui_ct.m`, rasterised for the
atlas in Lean by `c/ideil_gui_raster.c`). A second renderer through raylib's stb_truetype loader built three font
atlases of 3,248 code points each at every start and every zoom, and the CoreText path never read
them. This record compares the build that had that renderer (commit `f7f08cdcd`) with the build that
has CoreText alone (commit `0dac6b514`): the same test executable `ideil-gui`, the same machine and
the same conditions. The design is in [`docs/design/pixel-chrome.md`](../design/pixel-chrome.md).

## Set-up

Hidden background instances (`IDEIL_GUI_BACKGROUND=1`, never on screen), `IDEIL_GUI_SCALE=1` unless
the row says 2×, on `tests/fixtures/big5k.lean`. Recorded on 1 December 2026; one-minute load average
2.6 to 3.2 for the first build and 4.2 to 4.3 for the second.

- **Launch (M4)**: `bash scripts/parity.sh --only launch` three times for each build, nine launches,
  the process's exec to the first frame's swap (`tests/parity/ideil/parity.py`, `m4`).
- **Memory**: one instance, 2 s after the first frames and 3 s of quiet, the resident set of the GUI
  process (`parity.py tree`, as M8's sampler) and its physical footprint (`vmmap --summary`); two
  instances at each scale for each build. The engine worker beside it held 412 MB in every run and
  is not in the figures. M8 itself (the GUI and its workers with `PartialSums.lean` of the
  `/tmp/rok6` test project checked) was not run: that project was not on the machine.

## Figures

| Figure | With the stb_truetype renderer | CoreText alone | Change |
|---|---|---|---|
| launch, exec to the first swap, median of the warm launches | 301.8 ms [287.6–326.2] (n 8) | 277.1 ms [268.2–293.2] (n 9) | −24.7 ms |
| GUI resident set, 1× | 253, 256 MB | 232, 232 MB | −21 to −24 MB |
| GUI resident set, 2× | 258, 259 MB | 234, 234 MB | −24 to −25 MB |
| GUI physical footprint, 1× | 148.9, 151.6 MB | 126.8, 126.5 MB | −22 to −25 MB |
| GUI physical footprint, 2× | 263.4, 263.9 MB | 237.2, 237.3 MB | −26 to −27 MB |

The first build's first launch of the session took 3,496 ms (cold caches) and is left out of its
median; the second build's nine launches were all warm. The IOSurface regions (13.8 MB at 1×,
54.9 MB at 2×) are the same in both builds.

## What the figures do not show

- The time of a zoom step, which also rebuilt the atlases, was not measured.
- The load average was higher for the second build; the launch change is the difference of the two
  medians, not a controlled comparison.
- Hidden instances are never on screen; the window server's share is not in these figures.
