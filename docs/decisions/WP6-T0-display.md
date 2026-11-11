# WP6-T0: GUI suites on a 1x display (2x offscreen frame for scripted runs)

## Situation
From 2026-11-11 the Mac drives a single 2560 x 1440 display at 1x (not Retina), 120 Hz. The goldens in
`tests/gui/golden/` were recorded on a 2880 x 1800 (2x) display. No golden was regenerated.

## What the suites did on the 1x display (measured on `wt-x1` after merging main `2536560`, before this change)
- `tests/gui/golden.sh`: the shots were 1440 px wide, so it printed
  `golden: SKIP (… not a 2x Retina display)` and **exited 0**: `gui-regress.sh` ended `gui-regress: PASS`
  without comparing any golden.
- Comparing those 1x shots with the goldens anyway (`golden_cmp.py`, the goldens' own masks): every one fails,
  6.5–15.5 ‰ of the pixels differ (the limit is 5 ‰ and 20 px per 64 pt tile): v3_0_empty 7.0 ‰, v3_1_project
  13.1 ‰, v3_2_split_tabs 15.5 ‰, m2_golden_doc 9.4 ‰, m2_golden_preview 6.5 ‰ (the four 2880 px goldens
  cannot be compared at all: other size). The diff images show **only glyph pixels**: every text run is
  rasterized at 1 px per point instead of the 2x rendering averaged over 2 x 2 pixels; rectangles, lines,
  icons and the layout are identical. So the difference is the display's backing scale, not a regression.
- `scripts/gui-regress.sh` `infoview_click`: `png_probe.py inkpt … 0 …` (`0` = "a Retina shot, 2 px per point")
  read a rectangle outside the 763 px wide 1x shot; Python raised `ValueError: max() iterable argument is empty`, the shell's
  `[ "" -lt 1000 ]` errored, and **the check passed** (no FAIL line).
- Everything else passed at 1x: `gui-smoke.sh` (all scripts, its own pixel probes take the window width in
  points), qa6_a12, the v2_dark2026 colour probes, idle-cpu.

## Change (test hook only; a real launch is unchanged)
`IDEIL_GUI_SCALE=2` (the existing hook had `1` only, round 5 V6):
- `c/ideil_gui.h` `ideil_gui_dpi()` gives 2, so fonts, glyph atlases, the cell size and Lean's
  `rlDpiScale` are 2x.
- New `c/ideil_gui_scale.c`: when the window's backing is 1x, the canvas is made at 2 x the window's points;
  `ideil_gui_compose` draws the frame into a 2x render texture under `rlScalef(2, 2, 1)` (the same transform
  raylib's Retina viewport applies), reads a pending shot from it (RGB, as `LoadImageFromScreen`), then draws
  it onto the window at half size. Scissor rectangles are set in that texture's pixels (`ideil_gui_scissor`,
  used by the four `BeginScissorMode` sites), the shape shader gets its height (`ideil_gui_target_h`).
- The math view (`c/ideil_gui_math.m`, an offscreen WKWebView) is told device scale 2 with WebKit's
  `_setOverrideDeviceScaleFactor:` (the hook WebKit's own tests use; called only when the view responds to it,
  through the Objective-C runtime), and the snapshot width is divided by that scale. Without it the formula
  bitmaps were a 1x rendering scaled up: 755 / 259 px differed in the two math goldens, all inside formulas.
- On a 2x backing the variable only pins `ideil_gui_dpi()` to 2 (what the display gives anyway); nothing else
  changes. `IDEIL_GUI_SCALE=1` is unchanged.
- The three scripted launchers (`scripts/gui-drive.sh`, `scripts/v3-shots.sh`, `tests/gui/golden.sh`) set
  `IDEIL_GUI_SCALE=2` before their extra-env hook, so `V3_SHOTS_ENV=IDEIL_GUI_SCALE=1` (gui-smoke's `v6_1x`,
  `v7_sweep.sh`) still gets 1x. `golden.sh` now **fails** on a shot that is not 2880 px wide instead of skipping.
- `gui-regress.sh`: a probe that prints no number is a FAIL (`isnum`), for qa6_a12, infoview_click and the v2
  colour checks.

## Result on the 1x display
`tests/gui/golden.sh`: all nine goldens **0 / N px** (v3_0…v3_6, m2_golden_doc, m2_golden_preview), the same
result F-1 recorded on the Retina display. Interactive launches (`mac-smoke`, `mac-menu-check`, `bundle-app.sh
--test`) do not set the variable and run at the display's real scale.

## Build-system note (found while doing this)
Lake's C object targets (`guiObj` and the hand-written `target … _o` in `lakefile.lean`) trace only their own
`.c` / `.m` file, not `c/ideil_gui.h`. Changing only an inline function in the header left
`ideil_gui_input.o` / `ideil_gui_ui.o` with the old code (the first 2x run had 1x cell heights). This change
therefore also edits a comment in those two files so their hashes change and every checkout recompiles them.
A proper fix (the header in each object's trace) is a `lakefile.lean` change left for a build package.

## Not covered
- A 2x display seen through this path (the Retina path is the unchanged one; the goldens were made there).
- Live-resize frames (`ideil_gui_present_only`) use the same compose path; not compared with a golden.
- Web tabs (native WKWebViews over the window) are composited into shots by Lean at the pixel rect from
  `rlDpiScale`, so they follow the 2x scale; their page snapshots still render at the screen's scale.
