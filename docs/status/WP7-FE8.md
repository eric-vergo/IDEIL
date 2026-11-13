# WP7-FE8 status: the `SplitView` core, pure, with properties

Branch `wt-fe8` (worktree `/Users/eric/Github/IDEIL-wt-fe8`), cut from `e5c2be6d`. Model: Opus.
Spec: `docs/PLAN-7.md` §3.1 FE8, decision 3. Decision file: `docs/decisions/WP7-FE8-point-first.md`.

## Plan

1. `Ideil/UI/Layout/SplitView.lean` (new, pure): the port of Code-OSS `splitview.ts` (`layout`, `resize` with
   priorities, `distributeEmptySpace`, `relayout`, `resizeView`, `setViewVisible`, `distributeViewSizes`, sash
   drags with snap, cached sizes of hidden views, saved proportions), the workbench part table, and `layoutFit`.
2. `LeanTests/SplitView.lean` (run by `ideil-gui-test`): property tests over generated split views and the two
   cases FE4 measured (the side bar at 750 points; the split's right group).
3. Credit (module docstring, `docs/THIRD-PARTY.md`), decision file, architecture chapter, api coverage.
4. Gate: `lake build --wfail`, the test executables, `bash scripts/qa.sh --quick`; merge main.

## Step log

| Step | Commit | What |
|---|---|---|
| 0 | (this commit) | worktree set up; status file |
