# WP8-R8-I1: flicker instrument and baseline

Worktree `/Users/eric/Github/IDEIL-wt-r8-i1`, branch `wt-r8-i1`. Scratch under `/tmp/r8-i1-*`.

## State

1. Capture tool `tests/tools/wincap/` (Swift, ScreenCaptureKit; built by its `build.sh` into
   `.lake/build/tools/wincap`): done.
2. `mac-drive.sh edgedrag`: done. A pid-posted press on the window's edge does not start AppKit's resize
   (tried: no live frame, size unchanged), so the verb posts through the HID event stream, with guards.
3. `tests/gui/flicker_run.sh` and `tests/gui/flicker_measure.py` (with `--self-test`): done.
4. Layer-tree dump: in progress.
5. Baseline: product bundle built in the worktree's `dist/` (books from `/tmp/lb2-books`, generator from
   `/tmp/rok5/.lake/packages`, the manual's `_out` cloned from the main checkout); first recordings in
   `/tmp/r8-i1-rec1`.
6. Ranked causes, 7. docs: to do.
