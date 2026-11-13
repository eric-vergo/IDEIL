# WP7-FX3 status: the goal request after a cursor move (M7), the second read at open, smoke-flow checks

Branch `wt-fx3` in `/Users/eric/Github/IDEIL-wt-fx3`, from main `769f5701`. Model: Opus. Spec: the task brief
(no PLAN-7 block). Test copy `/tmp/rok5-fx3` (APFS copy; remove at the end). Scratch and logs `/tmp/fx3-*`.

## Plan

1. Baseline M7 under the timing lock (`scripts/parity.sh --only rok`), with traces of where the time goes.
2. Goal request: a short trailing debounce (VS Code's infoview: 50 ms, `lean4.infoview.debounceTime`), the request
   and the answer handled every frame instead of at the 100 ms engine poll; single-flight, newest position wins.
3. Stub test pinning the timing (one move, a burst, a held key).
4. QA10-FX204: the guard counts the tab's own text; `onDocChanged` stops storing the buffer on every key.
5. The three smoke flows (`scratchpad`, `sorry_tracker`, `menus`) get checks.
6. M7 after; parity row to a failing gate; docs, BUGS, FEATURES; light gate; main merged.

## Steps

- [x] 0. Worktree, symlinks, build directories cloned; build OK.
