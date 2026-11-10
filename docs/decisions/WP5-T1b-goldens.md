# WP5-T1b: golden images of the chrome

Status: `docs/status/WP5-T1b.md`; how to run / update: `docs/QA-GUI.md` "Golden images".

## Decision

- **States**: the seven states of V3/V4's reference script (`scripts/v3-shots.sh`, `tests/gui/v3_reference_mouse.txt`
  and the empty window), which V4 found pixel-identical between two runs except for the run's random folder name.
  `tests/gui/golden_mouse.txt` repeats those steps with an `expect` before each shot (the state the golden shows:
  the split exists, the panel is on Problems, the palette / tab menu / find widget is open), so a golden never
  compares a frame that is still being drawn, and `probe cursorpt` / `probe targetrects` for the masks.
- **No random names**: the fixture is copied to the fixed path `/tmp/ideil-golden/review` (the cwd for the empty
  window is `/tmp/ideil-golden`), so the side bar's root header, the command centre and the status bar's path are
  the same in every run: no mask is needed for them (V4's suggestion).
- **Storage at point resolution**: the Retina shot averaged over 2 × 2 pixels (1440 × 900, 43–117 KB each, 7 files
  ≈ 680 KB). A quarter of the size, and the averaging takes out most of the sub-pixel text antialiasing noise.
  Shots that are not 2880 pixels wide (a non-Retina display) skip the comparison with a message.
- **Tolerance**: a pixel differs when a channel differs by more than 8 (PLAN-5); a shot fails when more than 0.5 %
  of its unmasked pixels differ **in the whole image or in any 64 × 64 point tile** (with at least 20 differing
  pixels). The per-tile rule was added after the mutation check: the tab labels one point smaller changed 1.5 ‰ of
  the window (under PLAN-5's 5 ‰) but 115 ‰ of the tile with the tabs.
- **Masks**: the status bar card (`@card:status`: the check's timing text changes per run, and V5 is still moving
  its right group's spacing) and the text cursor (blink). Other masks can be added per call (`x,y,w,h` in points or
  `@target` / `@prefix*`).
- **Diff image** on failure: the shot darkened, differing pixels magenta, masked regions blue.

## Not chosen

- Comparing full-resolution PNGs: 4× the repository size and sensitive to sub-pixel glyph placement.
- SSIM or perceptual metrics: more code (pure Python, no numpy here) for no gain on a deterministic renderer.
- Masking the folder name instead of fixing it: a mask hides regressions in those regions.
