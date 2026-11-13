# WP7-BP11 status: one shared set of status tokens; the dependency graph on tokens

Worktree `../IDEIL-wt-bp11`, branch `wt-bp11` (from `a6c074f2`). Fork work: verso-blueprint
`feat/status-tokens` off `sbs` (`08e77690`), worktree
`/Users/eric/Github/verso-blueprint/.worktrees/status-tokens` (the fork's `blueprint_harness
create-worktree`, reference sync skipped). Fork tooling: `/tmp/bp8-env.sh`. Pins are not moved
here (BP13 moves them).

## Steps

1. Read the brief, AGENT-RULES, the fork decisions, BP8/BP9/BP10's records and the stats
   discovery (`/tmp/doc4-input/stats-theme-discovery.json`, package BP11). Preconditions: BP10 is
   in `/tmp/ideil-merged/`. Fork worktree created.
2. Test copies `/tmp/rok5-bp11`, `/tmp/noper5-bp11` (APFS clones; VersoBlueprint at `sbs`
   `08e77690` fetched into `.lake/packages/VersoBlueprint`, manifest `rev` edited, no
   `lake update`); `lake exe vbp build --reproducible` exit 0 both. "Before" captures of both
   graphs, light and dark: `/tmp/bp11-scratch/evidence/*-before-*.png` and `.json` (computed
   colours per node).
3. Fork `feat/status-tokens`: `7824a6e0` tokens (`StatusColors.lean`, `Commands/Common.lean`),
   `cd762cea` summary status cards, `8f367843` graph on tokens (SVG classes, generated
   stylesheet rules, legend swatches, Lean test `BlueprintGraph/StatusColors`, browser test
   `TestGraphStatusColours`), `0114c089` docs. `lake build`, `lake test` exit 0. Fork-suite
   quirk: in a fresh fork worktree the shared artifact cache leaves the Comparator challenge
   fixtures' `.olean` unmaterialised (nothing imports them), so `BlueprintComparator` fails
   until they are rebuilt without the cache (`lake build VersoBlueprintComparatorFixtures`
   after removing their `Challenge.trace`); not caused by this package.
