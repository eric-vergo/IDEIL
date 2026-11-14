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
