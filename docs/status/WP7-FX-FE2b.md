# WP7-FX-FE2b status: Feel 2 QA fixes, scroll bars and presses

Branch `wt-fx-fe2b` in `/Users/eric/Github/IDEIL-wt-fx-fe2b`, from main `5746ce81`. Model: Opus. Spec: the task
brief (no PLAN-7 block). Preconditions FE13, FE13b, FX16b, FX-FE2: merged (`/tmp/ideil-merged/`). Record:
`/tmp/ideil-qa/QA-FE2-result.json`, `/tmp/ideil-qa/PASS-QA-FE2.md`, `/tmp/ideil-qa/QA-FE2/` (with
`recheck/flows/`). Scratch and logs `/tmp/fx-fe2b-*`.

## Plan

1. QA10-QAFE2-02: scroll bar thumb drag and track press in points with pixel chrome (the inverse of how the
   thumb is drawn), for every scroll bar the app draws; the terminal UI keeps rows.
2. QA10-QAFE2-07: a press on a panel list row keeps the wheel's view when the row is drawn; the trace's `lp`
   after the view is dropped.
3. QA10-QAFE2-08: a press in the same batch as a wheel event resolves against what was drawn.
4. QA10-QAFE2-03: the quick pick press check with points from a target that does not move.
5. Light gate; main merged; Docs to write.

## Steps

- [x] 0. Worktree, symlinks, `.lake` clones; status file.
