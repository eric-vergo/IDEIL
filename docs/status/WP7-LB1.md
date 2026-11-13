# WP7-LB1 status: Theorem Proving in Lean and the Language Reference, built offline

Worktree `../IDEIL-wt-lb1`, branch `wt-lb1` (from `e5c2be6d`). Scratch: `/tmp/lb1-src` (fetched
sources), `/tmp/lb1-books` (build trees), logs `/tmp/lb1-*.log`.

## Sources (fetched once, shallow)

| Book | Repository | Revision | Toolchain upstream | Size (shallow) |
|---|---|---|---|---|
| Lean Language Reference | `leanprover/reference-manual` | tag `v4.35.0` = `54e83e8e886c960ae86deb160e52c8f234290364` | v4.35.0 | 75 MB |
| Theorem Proving in Lean 4 | `leanprover/theorem_proving_in_lean4` | `master` = `4e28129fdd58037f8f5857548d5e99fe4fb0cc57` | book v4.34.0-rc1, examples v4.33.0 | 72 MB |

GitHub's sizes before the fetch (whole history): reference-manual 470 MB, TPIL 39 MB; both under
the 500 MB stop.

## Steps

1. Read AGENT-RULES, PLAN-7 (1, 2, 3.6, 4.2, 5, 6, 7), WP5-forks, BP1 / BP2 records. Worktree set
   up. Preconditions: none.
2. Fetched both sources. Build trees: APFS copies, the forks' verso `ea2e2ab3` and subverso
   `7202fb62` (the manual's pins) as APFS clones of `manual/.lake/packages`, no network.
