# WP7-LG1: the tuned logo (gold gradient turnstile, larger and thicker mark)

The owner tuned the app's mark in an interactive page that redraws `scripts/mac-icon.py`'s icon and handed back
the values he likes. This package makes them the shipped icon. Earlier decisions:
`WP6-A1-logo.md` (vector turnstile, variants), `WP6-A1b-logo-applied.md` (the shipped icon, the Welcome mark).

## Values

All lengths are pixels of the 1024 canvas; the tile is the standard 824 px macOS rounded square (radius 185)
at 100 px from each edge, with the shipped drop shadow.

| | before (round 6, `c-flip-gold-tuned`) | now (`ideil`) |
|---|---|---|
| tile gradient | 18°, `#068084` 0.00, `#14486E` 0.45, `#0A1030` 1.00 | unchanged |
| turnstile extent | 400 | **512** |
| turnstile stroke | 45 | **77** |
| turnstile fill | solid `#FFC45C` (255, 196, 92) | **gradient at 198°**: `#FFD98A` (255, 217, 138) at 0.00 to `#D9952B` (217, 149, 43) at 1.00 |
| bar ends, optical shift, lift | rounded by 0.18 × stroke, 0.28, 6 | unchanged |

They live in the script as plain data, `IDEIL_BACKGROUND` and `IDEIL_TURNSTILE` (stops as drawn, no flip), and
the `ideil` variant is built from them. Other generators (the disk-image art) load the script by path with
`importlib` (the module docstring's "Importing") and read those two dictionaries.

## Conventions

- **Angle.** Degrees from vertical. At 0, stop 0.00 is at the top and stop 1.00 at the bottom; a larger angle
  swings stop 1.00 toward the bottom right (90: left to right; 180: bottom to top). So at 198° the light gold
  (stop 0.00) sits at the bottom, slightly right, and the deep gold (stop 1.00) at the top, slightly left.
- **Axis.** Through the centre of the box the gradient fills: the tile for the background, the turnstile's
  bounding box (its unhinted `extent` square) for the turnstile. Stops 0.00 and 1.00 touch that box's extreme
  corners along the axis; the colour is clamped outside them.
- **Stops** are positions along the axis as drawn. The old variants' `flip` key is not used by `ideil`.
- These are the tuner's conventions (`axis()`, `gradientDef()` in the page) and were the script's already
  (`gradient_image`); the only new key is `ink_angle`, the turnstile's own angle (before, the turnstile
  gradient always followed the background's angle).

## Comparison with the tuner's drawing

Two references at 1024 px against `mac-icon.py --png` (throw-away scripts under `/tmp/lg1-tuner/`): the tuner
page's own `iconSVG()` rendered in headless Chromium, and an independent Python re-implementation of that
drawing (continuous gradients, analytic rounded rectangles sampled 4 × 4).

| reference | largest difference, inside the tile, outline excluded | on the anti-aliased outline |
|---|---|---|
| Chromium, the tuner's SVG | **1 level** (mean 0.55) | max 45, 99.9th percentile 6 |
| Python re-implementation | **1 level** (mean 0.22) | max 22, 99.9th percentile 1 |

"Outline" is the band within 2 px of a colour step (the turnstile's and the tile's edges): the renderers
anti-alias differently there. No edge is offset: fewer than half of the outline pixels differ by more than
3 levels. Figures: `docs/qa/round8/logo/tuner-vs-script-chromium.png`, `tuner-vs-script-python.png` (script,
reference, difference × 16).

## Contrast

WCAG 2 ratio of the turnstile against the tile beneath it, along the turnstile's outline:

| | analytic, on the outline | from the 1024 px render, 3 px each side of the straight edges |
|---|---|---|
| before | 4.5 : 1 | 4.6 : 1 |
| now | **2.5 : 1** at the top left corner of the stem | **2.6 : 1** at the top of the stem, ink (218, 151, 45) on (12, 103, 122) |

The owner was told it drops from about 4.6 : 1 to about 2.6 : 1 at the top of the stem and chose these values
knowingly; it is reported, not corrected.

## Files

- Regenerated: `mac/IDEiL.icns` (the app, Dock, Finder, About panel), `mac/logo.png` (the Welcome page's mark;
  the manual reads it at build time for its header logo and landing banner). No other tracked file is a copy
  of the mark (checked by checksum against every tracked image outside `docs/qa/`).
- The drift check: `python3 scripts/mac-icon.py --check`, a new `icon-sync` stage of `scripts/qa.sh`. It
  writes a fresh `.icns` and compares both unpacked iconsets pixel by pixel (iconutil stores 16 and 32 px in
  its own format, so the comparison is unpacked against unpacked), and `logo.png` against a render.
- Goldens: only `v3_0_empty` shows the mark. 379 pixels changed (point resolution), all inside x 308–340,
  y 114–146 pt; the mark's rectangle is x 291–355, y 99–163 pt (found by drawing an opaque test logo). The
  other eight compare at 0 px.
- Left alone: screenshots under `docs/qa/` (evidence of their time) and the manual's `static/shots/welcome-*`
  (screens that contain the mark; regenerating them needs the GUI lock and `scripts/docs-shots.sh`).

## Small sizes

`docs/qa/round8/logo/contact-sheet-old-new.png` shows old and new at 16 to 1024 px on light and dark, with 16
and 32 px magnified. At 77 px the stroke is 1.2 px at 16 px and 2.4 px at 32 px. The hinting snaps the
leading edge to the pixel grid and keeps the true width, so the remaining 0.2 / 0.4 px shows as a half-tone
column right of the stem and a half-tone row under the bar: the small sizes look heavier and less crisp than
the round-6 mark (whose 16 px stroke was widened to exactly one pixel). At 16 px the deep gold at the top of
the stem is close to the teal. Nothing was retuned.

## Defaults taken, pending the owner's review

1. The small sizes are drawn with the existing hinting unchanged (see "Small sizes"), not tuned per size.
2. The drift check compares pixels, not bytes, and runs in the quick gate as `icon-sync`.
