# WP7-BP9 status: project stats data captured with the render model

Worktree `../IDEIL-wt-bp9`, branch `wt-bp9` (from `8d51e991`). Fork work: verso-blueprint
`feat/project-stats` off `sbs` (`1bb4bd56`), worktree
`/Users/eric/Github/verso-blueprint/.worktrees/project-stats` (the fork's `blueprint_harness
create-worktree`, reference sync skipped). Fork tooling: `/tmp/bp8-env.sh` (WP5-S3's recipe). Pins
are not moved here (BP13 moves them).

## Steps

1. Read the brief, AGENT-RULES, the fork decisions, BP8's records and the stats discovery
   (`/tmp/doc4-input/stats-theme-discovery.json`; the design record is not on main yet).
   Preconditions: BP8 is in `/tmp/ideil-merged/`.
2. Fork `feat/project-stats` (worktree `.worktrees/project-stats`): `ba7c7557` line scanner
   (`Stats/Source.lean`, test `BlueprintStatsSource`), `86fe7865` project identity
   (`Stats/Repo.lean`, test `BlueprintStatsRepo`). Line totals: Rokicki 18 files, 2,133 lines
   (= `wc -l`); Noperthedron 165 files, 13,616 lines: one more than `wc -l` because
   `Noperthedron/Cayley/Soundness/KGapPoly.lean` has no final newline (its last line counts).
   Identity: Rokicki LICENSE → Apache-2.0; Noperthedron has no licence file at its root.
