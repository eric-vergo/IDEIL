# WP7-BP10 status: the Comparator challenge as the stats headline

Worktree `../IDEIL-wt-bp10`, branch `wt-bp10` (from `d13b3006`). Fork work: verso-blueprint
`feat/comparator-headline` off `sbs` (`24cb6242`), worktree
`/Users/eric/Github/verso-blueprint/.worktrees/comparator-headline` (the fork's `blueprint_harness
create-worktree`, reference sync skipped). Fork tooling: `/tmp/bp8-env.sh`. Pins are not moved
here (BP13 moves them).

## Steps

1. Read the brief, AGENT-RULES, the fork decisions, BP8's and BP9's records, the stats discovery,
   `lake comparator` (Lean v4.35.0: `Lake/CLI/Check.lean`, `Lake/Check/Compare.lean`) and the
   Rokicki `Comparator/` folder. Preconditions: BP9 is in `/tmp/ideil-merged/`.
2. Fork `feat/comparator-headline` (worktree `.worktrees/comparator-headline`): `Stats/Comparator.lean`
   (comparator.json or the default modules; the compiled challenge read with
   `readModuleDataParts`; `lake comparator`'s rule for "the same statement"; statement and
   docstring from the source by the stored declaration ranges), `Headline` types and
   `ProjectStats.headline`/`hasComparatorChallenge` (schema version 2), `VbpComparator.lean`
   (vbp builds the challenge first, also in resident sessions), MANUAL section. Fixtures
   `tests/VersoBlueprintTests/ComparatorFixtures/{Match,Sorry,Statement,Definition,Hole}`
   (library `VersoBlueprintComparatorFixtures`, challenges in the test library's `needs`), test
   `BlueprintComparator`; the schema test of `BlueprintStats` now fills a headline and rejects an
   object where the schema says null. Decision file `docs/decisions/WP7-BP10-comparator-headline.md`.
3. Test copies `/tmp/rok5-bp10`, `/tmp/noper5-bp10` (APFS clones; VersoBlueprint commit fetched
   from the fork worktree, manifest `rev` edited, no `lake update`). `lake exe vbp build
   --reproducible` on Rokicki with `Comparator/Challenge.*` removed: vbp built
   `Comparator.Challenge` first, site built (exit 0). Headline read back with
   `/tmp/bp10-scratch/dump/rok.lean` (captures as the generator does):
   - Rokicki: `rho_irrational`, solution `same`, proved, sorry-free, axioms `Classical.choice`,
     `Quot.sound`, `propext`, node `main`, statement `theorem rho_irrational : Irrational rho`,
     docstring "Rokicki's constant is irrational.", definition `rho` same.
   - Noperthedron: `headline: null`, `hasComparatorChallenge: false`.
   - Cost (timing lock, native code via `lake lean`, three runs, load 38): Rokicki
     `captureJson` 81–101 ms of which the headline 36–48 ms; Noperthedron headline 2–9 ms.
4. Fork suites: `lake build`, `lake test` exit 0.
