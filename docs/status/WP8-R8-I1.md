# WP8-R8-I1: flicker instrument and baseline

Worktree `/Users/eric/Github/IDEIL-wt-r8-i1`, branch `wt-r8-i1`. Scratch under `/tmp/r8-i1-*`.

## State

1. `tests/tools/wincap/` (Swift, ScreenCaptureKit; `build.sh` into `.lake/build/tools/wincap`): done;
   records the display configuration and stops (exit 5) when it changes; rate = the display's refresh.
2. `mac-drive.sh edgedrag`: done; HID event stream with guards (decision
   `docs/decisions/WP8-R8-I1-real-edge-drag.md`); motion profiles; pointer log; display check;
   `axmove` and `display` verbs.
3. `tests/gui/flicker_run.sh`, `tests/gui/flicker_measure.py` (`--self-test`, `--aggregate`): done.
4. `tests/tools/layerdump/`: done (`FLICKER_LAYERDUMP=1`).
5. Baseline: earlier display (2560 x 1440 at 1x, 120 Hz) in `/tmp/r8-i1-base`; the owner's new display
   (5120 x 2880 px, 2560 x 1440 pt at 2x, 60 Hz) in `/tmp/r8-i1-5k` (`product/lean`: 60 drags, the
   owner-witnessed set, 21:10-21:20 on 14 Nov). Profiles, other scenarios, window mode and the test
   build: batch 4 (`/tmp/r8-i1-exp/batch4.sh`).
6. `docs/qa/round8/flicker/BASELINE.md`, ranked causes: to write.
7. Docs: `docs/QA-GUI.md`, the GUI testing chapter, the ledger: written; to bring up to date with the
   profiles at the end.
