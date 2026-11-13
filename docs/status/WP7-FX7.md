# WP7-FX7 status: far jumps in very large files (QA10-FX203, QA10-FX205)

Branch `wt-fx7` (worktree `/Users/eric/Github/IDEIL-wt-fx7`), cut from main `f2a088d5`. Model: Opus. Spec: the
task brief (no PLAN-7 block). Bug rows: QA10-FX203, QA10-FX205. Preconditions FX2, FE12, TX9 merged
(`/tmp/ideil-merged/`).

## Plan

1. Highlight cache: a line budget for the frame's synchronous lexing, a provisional window (the visible lines
   lexed from a guessed start state of the current text), the catch-up computed in a task and adopted by the
   reducer (rebased through the version log when edits came in between).
2. Math cache: the same budget, window and catch-up (its region scan unchanged).
3. `prepareFrame` and the shells: the budgeted caches, the catch-up job started after the frame.
4. The reducer's own lexer reads (`texAt`, `inCommentOrString`, `keywordAt`) bounded the same way.
5. `RunNav.engineOutline` of a big file in a task (QA10-FX205).
6. Tests: far-jump timing ratio, fuzz `edit-caches` with jumps and catch-ups, stub test (no stale colours),
   the outline merge task.
7. Parity rows for the far jumps (C-End, Go to Line, scroll-bar click), VS Code's beside them.
8. Docs, decision file, BUGS rows, gate, main merged.

## Step log

| Step | Commit | What |
|---|---|---|
| 0 | (this commit) | worktree set up; status file |
