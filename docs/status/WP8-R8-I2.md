# WP8-R8-I2: fix the resize flicker and prove it (R8-I2 + R8-I4)

Batch of seat O1, round 8. Worktree `/Users/eric/Github/IDEIL-wt-r8-i2`, branch `wt-r8-i2`. Scratch
`/tmp/r8-i2-*`: recordings `/tmp/r8-i2-rec` (`base`: the product before the fix; `final`: the pass-bar
series on the final product; the rungs `e3`, `e4`, `e16`, `f1`, `n6`, `fr`, `win`), frozen bundles
`/tmp/r8-i2-base.app` (main `b9e0db9d`) and `/tmp/r8-i2-final.app` (the branch with the final fix,
main merged), figures `/tmp/r8-i2-figs`.

## Done

1. **The fix.** Live frames are presented as the contents of a Core Animation layer set inside AppKit's
   resize transaction, a new IOSurface for every live frame, instead of a swap of the GL view's surface
   (`c/ideil_gui_livelayer.m`, new Objective-C allowed by the owner for this fix; `c/ideil_gui_live.m`
   calls it and logs `p=layer|swap`; `c/ideil_gui_trace.c` tells it when the loop has swapped, after
   which the layer goes). `IDEIL_GUI_LIVE=swap` keeps the old present as the control. Decision with every
   rung and alternative: `docs/decisions/WP8-R8-I2-live-present.md`.
2. **The measure** (`tests/gui/flicker_measure.py`): two new symptoms (corner chrome off its corner, content
   lost), so a crop or an empty frame is seen; edges named by their whole run and tracked by the nearest
   strong edge, pinned edges searched where the resize moves them, edge continuity not taken across a
   gap; the web page's own painting counted apart in the `web` scenario; self-test with crop and lost
   faults.
3. **The proof that stays.** `tests/gui/flicker_check.sh`: the acceptance's locked tail, row `flicker`
   (18 real drags on the product, zero affected frames, plus a control that must flicker; `SKIPPED (<why>)`
   without a display or the Screen Recording permission). `tests/gui/live_present_check.sh`: gui-smoke's
   `live_present` flow, hidden.
4. **Pacing at 60 Hz.** `tests/gui/a4_live_check.sh` bounds from the display's rate (45/s at 60 Hz),
   parity M1/M2 floors from the paced rate (self-test case at 60 Hz), VS Code metrics' one-refresh share
   from the measured rate, wincap's fallback documented. `c/ideil_gui_pace.c` already read the display.
5. **Docs.** `docs/qa/round8/flicker/RESULT.md` (with four frame strips), the architecture chapters (Gui
   "Live Resize", GuiTesting "Recording a Real Resize"), FEATURES rows, the purity ledger and the Non-Lean
   chapter, BUGS (R8-I1-01 fixed, R8-I2-01 the measure's blind spots), the AGENT-RULES line on `edgedrag`.

## Run

- Real drags on the owner's display (5K at 2x, 60 Hz), all under the GUI lock through `mac-drive.sh
  edgedrag`, 14 November 22:45 to 15 November about 02:00: the short baseline (18 drags on the base
  product, 24 more for the scenarios), the rungs (6-24 drags each), the pass-bar series twice (141 drags on
  the six-surface build, 141 on the final build), window-mode drags with the layer probe (6), the
  behaviour checks (zoom, full screen, minimise and restore, a web tab, a detached web window beside a
  drag), `tests/gui/a4_live_check.sh` (PASS, 59.9 live frames/s, all one refresh apart),
  `tests/gui/idle_cpu.sh` (PASS: 30 ms of CPU in 10 s idle, 40 ms with a web tab), `flicker_check.sh` on
  the merged head (it found the residue that led to fresh surfaces; see RESULT).
- `tests/gui/flicker_check.sh` on the final product bundle: `flicker: PASS (18 drags, 1700 frames, 0
  affected; control 2 of 2 drags affected)`.
- The feel set's `wheel-stream` and `resize-c5` at 60 Hz (hidden): 60.2 frames/s scrolling, all one
  refresh apart.
- The batch gate (`/tmp/R8-I2-gate`, main `05aec955` merged): every step ok except test-9
  (`gui-regress.sh`): `v2_dark2026` fails, as on main's own build on this display; the goldens passed
  (watched). `BATCH GATE FAIL` for that row only.

## Not run

- A physical mouse or trackpad drag; the earlier 1x 120 Hz display (not connected); a display of another
  scale; moving between spaces (needs a system key); the title-bar double-click by real input (a
  pid-posted double click does not reach the title row; the in-process check covers the title press).
- Parity's full run (`scripts/parity.sh`); only the feel set's `wheel-stream` and `resize-c5`.
- On this 2x display the goldens fail on hidden instances and pass visible (watch mode) or with
  `IDEIL_GUI_LIVE=off`, and `v2_dark2026` fails either way, with main's own build too (checked in a
  scratch worktree): not re-baselined, listed for the owner.

## Defaults taken, with their alternatives

- A new IOSurface per live frame (alternatives measured: three or six in turn; fresh surfaces cost 1.1
  ms a frame and remove the mechanism instead of making it rarer).
- `glFinish` before the contents are set (alternative `glFlush`: more affected frames).
- The layer pinned top-left with `masksToBounds` (a residual mismatch crops instead of scaling, as AppKit's
  own views do).
- The layer goes 50 ms after the loop's first swapped frame after the resize.
- The acceptance row's set: 12 drags with one Lean file, 6 with split, panel and side bar, and 2 control
  drags.

## For the owner (by hand)

1. Open a Lean file and drag the window's right edge, bottom edge and corner, slowly and fast, out and
   back: the text should stay still and sharp, the side bar and the panels in place, the status bar at
   the bottom in every frame.
2. The same with the panel open and with Help ▸ Documentation in a tab (the page's newly shown strip can
   be the page's background for a frame while WebKit paints it, as in Safari).
3. Zoom (double-click the title bar), full screen and back, minimise and restore, move the window to
   another space and back: nothing stuck or stale afterwards; type right after a drag and see the text.
4. If the earlier 120 Hz monitor is connected again: the same drags there.
