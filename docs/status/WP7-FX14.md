# WP7-FX14 status: open defects of the round that no package owns

Branch `wt-fx14` in `/Users/eric/Github/IDEIL-wt-fx14`, from `dd5b737c`. Model: Opus. Spec: the task
brief (no PLAN-7 block). Preconditions FX2, EN9, FX8, EN4 merged (`/tmp/ideil-merged/`).
Scratch `/tmp/fx14-*`. Light gate (build `--wfail`, own tests, fast static checks).

## Plan (one commit per item, in the brief's order)

1. QA10-TR10-02: Markdown inline tokenizer linear (`linkAt?`, `findSeq`); Extreme cases strict.
2. QA10-FE903: stray caret over the side bar with the find widget open.
3. EN6 limits: kept workers after a Lake build; kernel results on return to a tab; 24 vs 25.
4. `lake setup-file` timeout message.
5. Empty HOME / no settings folder.
6. Library page pointer: pointing hand on links and buttons.
7. M1 side-bar parity row (222 vs 220).
8. QA10-EN9-01: can a product user reach embedded mode?
9. Other open / mitigated QA10 rows (QA10-EN7-02).
10. Toast drawn twice (GUI); long terminal message over the editor's last lines.

## Steps

- [x] 0. Worktree, symlinks, `.lake` clones (root, manual; `proofs/.lake` has no leantex package in
      the main checkout either).
- [x] 1. `d6b6beb1` Markdown tokenizer linear: `closers` (one pass for every `[`), one `>` search per
      line, and (found on the way, QA10-FX1401) `emphClosers` and `tickRuns`; fuzz target
      `markdown-inline` against the old scan from each opener (90,000 inputs, 3 seeds, a planted
      fault caught); extreme cases strict (0-37 ms against 50).
- [x] 2+10. `3d6d28e2` `PxFrame.screen` drops the cell cursor without a point; `View.render` leaves
      the message to the toast with pixel chrome; `LeanTests/MessageCaret.lean` (GUI and terminal);
      `tests/b5/hit-digests.txt` re-baselined (8 scenes: the message row's cells).
- [x] 3a/3b. `1ad3623c` `markRestartAfterBuild`, `restoreDoc` carries `restartAt`; `restoreKernel`
      and the leave-time filter; `DocumentPool` 27/27 (5 new; a planted fault fails 2).
- [x] 3c. `f3793be8` the 25th diagnostic is the header's deprecated-import warning: Lean's processor
      drops a reused header's messages; `Embedded.headerAgain`; `--header-diags` 5/5 (3 fail without).
