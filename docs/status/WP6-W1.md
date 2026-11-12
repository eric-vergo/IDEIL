# WP6-W1 status: watch mode (round 6) — in progress

Branch `wt-w1` (worktree `/Users/eric/Github/IDEIL-wt-w1`), cut from main `7c1e432a`. Decision:
`docs/decisions/WP6-W1-watch-mode.md` (to come).

## Steps
1. Hook `IDEIL_GUI_BACKGROUND=watch` (`c/ideil_gui_bg.m` hands windows to the new `c/ideil_gui_watch.m`:
   shown, click-through, raised once without activation, caption panel below the window). Probe under the
   GUI lock: window on screen with the caption, `lsappinfo front` = Code in 10 of 10 samples (never active).
2. `scripts/watch.sh` (on/off/status, want, drive, pace, claim/release/record, selftest): selftest PASS.
