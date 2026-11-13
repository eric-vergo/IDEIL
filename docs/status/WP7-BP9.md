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
3. Fork `9dbc39fc` capture (`Stats/Data.lean`, `Stats/Collect.lean`, `RenderModel` fourth
   member and `stats` overview, `refreshStats` in both generator entry points; test
   `BlueprintStats`), `e639eaed` MANUAL section and `doc/schemas/project-stats.schema.json`
   (the test checks the schema's fields against the captured JSON at every level; a drifted
   schema fails it, checked by hand). Decision file `docs/decisions/WP7-BP9-project-stats.md`.
4. Test copies `/tmp/rok5-bp9`, `/tmp/noper5-bp9` (APFS clones): VersoBlueprint commit fetched
   from the local clone into `.lake/packages/VersoBlueprint`, manifest `rev` set to `9dbc39fc`
   (no `lake update`); `lake build VersoBlueprint vbp`, `lake exe vbp build --reproducible`.
   The statistics are read back from the generator's compiled C file
   (`/tmp/bp9-dbg/extract_stats.py`), since no page shows them yet.
