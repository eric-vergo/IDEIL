# WP7-FX-FE1b: Feel 1 QA fixes, editor behaviour

Package FX-FE1b (round 7, fix package of the Feel track after the QA pass QA-FE1, part "editor
behaviour"). Worktree `/Users/eric/Github/IDEIL-wt-fx-fe1b`, branch `wt-fx-fe1b`, from main
`52c59dee`. Preconditions on main: FE15, FE16, FE4, FE5 (markers in `/tmp/ideil-merged/`).
Record: `/tmp/ideil-qa/QA-FE1-result.json`, `/tmp/ideil-qa/PASS-QA-FE1.md`,
`/tmp/ideil-qa/QA-FE1/` (with `recheck/`).

## Items and state

| # | Item | State | Tests |
|---|---|---|---|
| 1 | QA10-QAFE1-02 smart case and non-ASCII capitals (Replace in Files rewrote lowercase letters) | started | |
| 2 | QA10-QAFE1-01 commands that neither move the caret nor change the text keep the editor's scroll | pending | |
| 3 | QA10-QAFE1-04 Go to Symbol in Workspace: query in the tick of its key, answer wakes the loop | pending | |
| 4 | QA10-QAFE1-07 wheel during a drag selection extends the selection | pending | |

## Log

- Worktree set up (symlinks, APFS clones of `.lake`, `manual/.lake`, `proofs/.lake/packages`); the
  base build of `ideil-test` and `ideil-gui-test` passes.
