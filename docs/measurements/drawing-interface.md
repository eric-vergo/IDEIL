# One drawing interface: launch and pixels

The GUI's C and Objective-C files draw through one header, `c/ideil_r.h`, implemented once over raylib
(`c/ideil_r_raylib*.c`). This record compares the build before that interface (commit `924d741b7`) with
the build that draws through it: the same test executable `ideil-gui`, the same machine, the same
session. The design is in [`docs/design/pixel-chrome.md`](../design/pixel-chrome.md) ("The native
drawing interface").

## Set-up

Hidden background instances (`IDEIL_GUI_BACKGROUND=1`, never on screen). Recorded on 1 and 2 December
2026 on the M2 Ultra; one-minute load average 2.2 to 2.5 throughout.

- **Launch (M4)**: `bash scripts/parity.sh --only launch` three times for each build (three launches
  each, the process's exec to the first frame's swap, `tests/parity/ideil/parity.py`, `m4`), and a
  fourth run of the first build after the second build's runs.
- **Pixels**: `bash tests/gui/golden.sh` on each build (all fourteen goldens, `IDEIL_GUI_SCALE=2`), and
  the two builds' shots compared byte for byte, outside the status bar's card (`card:status`, which the
  golden comparison masks for its timing text and which differs between two runs of one build).
- **The cells-only window** (`IDEIL_PX_CHROME=off`): the quit dialog of `tests/gui/dialog_shot.txt`
  (without its two pixel-chrome target lines) shot twice on each build and compared byte for byte.

## Figures

| Figure | Before the interface | Through the interface | Change |
|---|---|---|---|
| launch, exec to the first swap, median of the warm launches | 264.1 ms [258.4–288.0] (n 11) | 261.1 ms [257.8–268.9] (n 9) | −3.0 ms (noise) |
| goldens, differing pixels (`golden_cmp.py`, 14 shots) | 0 | 0 | — |
| shots differing byte for byte from the first build's, outside the status card | — | 0 of 14 | — |

The first build's first launch of the session took 2,128 ms (cold caches) and is left out of its
median. The first build's three separate runs gave medians of 270.2, 267.8 and 263.6 ms, its fourth run
264.1 ms; the second build's three runs 259.9, 266.0 and 260.5 ms.

In the cells-only window the two builds differ only at the corners of the rounded decorations (the
dialog's box and the tab boxes' top corners): raylib's hard-edged triangle fans there, the interface's
anti-aliased boxes here, on the same rectangles. Everything else that differed between the builds also
differed between two runs of one build (the status line, a timing text).

## What the figures do not show

- The frame cost of a keystroke or a scroll: the interface adds one call and a colour conversion per
  primitive, which the launch figure does not separate.
- Memory was not measured; the interface allocates one small handle per texture.
- Hidden instances are never on screen; the window server's share is not in these figures.
