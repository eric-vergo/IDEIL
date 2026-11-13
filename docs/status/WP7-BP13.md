# WP7-BP13 status: the Project Stats page on every blueprint site; the pins

Worktree `../IDEIL-wt-bp13`, branch `wt-bp13` (from `77b6adf5`). Fork work: verso-blueprint
`feat/project-stats-page` off `sbs` (`887c5f1f`), worktree
`/Users/eric/Github/verso-blueprint/.worktrees/project-stats-page`. Fork tooling: `/tmp/bp8-env.sh`.

## Steps

1. Read the brief, AGENT-RULES, the fork decisions, BP8–BP11's records and the stats discovery
   (`/tmp/doc4-input/stats-theme-discovery.json`; the design record is not on main yet).
   Preconditions: BP11 is in `/tmp/ideil-merged/`. Worktree set up.
2. Fork `feat/project-stats-page` (worktree `.worktrees/project-stats-page`): `56a53c22` the page
   (`Commands/Stats.lean`, `Commands/stats.css`, `{blueprint_stats}`, test `BlueprintStatsPage`),
   `5a2229e7` the page on every generated site (`blueprintMain` / `blueprintMainWithPreviewData`
   append it to the HTML document's table of contents unless the document places it;
   `statsPage := false` or `--no-stats-page` leaves it out; browser test
   `tests/browser/test_project_stats_runtime.py`), `8f5e9b40` MANUAL "Project Stats page".
   `lake build`, `lake test` exit 0 (the Comparator fixtures rebuilt without the artifact cache
   first, the quirk BP11 recorded). The reproducibility test of `BlueprintMainWrapper` now passes
   `--no-stats-page`: the page says which modules are compiled, which changes while Lake builds the
   other tests in parallel (seen once as a failing byte comparison).
3. IDEiL: flow `stats` in `tests/gui/t1b.sh` with template `tests/gui/t1b_web_stats.txt` (the copy
   trusted through `IDEIL_TRUST`), FEATURES row, coverage line, the guide's "Project Stats".
