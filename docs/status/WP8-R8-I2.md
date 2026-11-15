# WP8-R8-I2: fix the resize flicker and prove it (R8-I2 + R8-I4)

Batch of seat O1, round 8. Worktree `/Users/eric/Github/IDEIL-wt-r8-i2`, branch `wt-r8-i2`. Scratch
`/tmp/r8-i2-*` (recordings `/tmp/r8-i2-rec`, frozen bundles `/tmp/r8-i2-base.app` (main `b9e0db9d`) and
`/tmp/r8-i2-fix.app` (branch `44fa41a8`), figures `/tmp/r8-i2-figs`).

## State

In progress: the pass-bar series on `/tmp/r8-i2-fix.app` (`/tmp/r8-i2-series.sh`, log
`/tmp/r8-i2-series.log`), then RESULT.md, the behaviour checks (zoom, full screen, minimise, title
double-click, detached web tab), idle CPU, the parity feel set at 60 Hz, the gate, landing.

## Done

1. The fix: live frames presented as layer contents in AppKit's resize transaction, six IOSurfaces in turn
   (`c/ideil_gui_livelayer.m`, `c/ideil_gui_live.m`, one call in `c/ideil_gui_trace.c`); decision
   `docs/decisions/WP8-R8-I2-live-present.md`.
2. The measure: corner and content-lost symptoms, tie-stable edges, edge continuity across gaps;
   self-test with crop and lost faults.
3. The proof: `tests/gui/flicker_check.sh` (acceptance locked tail, row `flicker`, SKIPPED with a reason),
   `tests/gui/live_present_check.sh` (gui-smoke `live_present`, hidden), `IDEIL_GUI_LIVE=swap` control.
4. Pacing at 60 Hz: `a4_live_check.sh` bound from the display's rate, parity M1/M2 floors from the paced
   rate (self-test case at 60 Hz), VS Code metrics' one-refresh share from the measured rate, wincap
   fallback documented.
5. Docs: architecture (Gui, GuiTesting), FEATURES rows, PURITY rows and the Non-Lean chapter, AGENT-RULES
   line on `edgedrag`.

## Run

## Not run

## Defaults taken, with their alternatives

## For the owner
