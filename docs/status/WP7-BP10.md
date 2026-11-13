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
4. Freshness of the compiled challenge: a modification-time check gave a permanent false "out of
   date" after a stash/checkout touched the fixtures (Lake, hashing contents, rightly did not
   rebuild). Replaced by a check that each theorem's name range in the compiled module spells
   its name in the source; Lake decides rebuilds (`vbp build` builds the challenge). Test: the
   compiled Sorry challenge with its real source (written after it) is read; with a different
   source it is out of date. On the Rokicki copy `touch Comparator/Challenge.lean` then
   `vbp build`: headline unchanged (proved).
5. Fork commits (one concern each): `7a361740` compare a challenge with its solution (fixtures,
   test), `94004276` headline in the statistics (schema version 2), `ae086db4` vbp builds the
   challenge, `2b28f2a8` MANUAL. Fork suites at `2b28f2a8`: `lake build`, `lake test` exit 0;
   `validate-test-blueprints.sh` (root checkout's browser venv copied in, `UV_OFFLINE=1`):
   generation and panel checks OK, browser suite 6 failed, 98 passed, 100 skipped (the same six
   as BP2/BP8/BP9's baseline). Rokicki and Noperthedron copies rebuilt at `2b28f2a8`
   (`vbp build --reproducible` exit 0 both): Rokicki headline `rho_irrational` same, proved,
   standard three, node `main`; Noperthedron none, `hasComparatorChallenge: false`.
6. Fork: `feat/comparator-headline` merged into `sbs` (`08e77690`, tree equal to the branch);
   pushed `feat/comparator-headline` and `sbs` to `origin` only. Fork worktree removed. Pins not
   moved (BP13).
7. IDEiL gate, first run: build `--wfail` and test executables OK; `qa.sh --quick` QA FAIL only on
   `engine-unit=FAIL(124)` (timeout under load; this package changes only docs here).
8. Main (`claude/ideil-research-scope-az6yia`) merged (no conflicts; this package changes only
   its status and decision files); rebuilt with `--wfail` including the test executables;
   `qa.sh --quick` → QA PASS (993 s; `unit` and `engine-unit` passed on retry under load).
9. Cleaned up: `/tmp/rok5-bp10`, `/tmp/noper5-bp10` removed. Left in `/tmp`: `/tmp/bp10-scratch/`
   (dump scripts, captured stats JSON, fork logs) and `/tmp/bp10-*.log`.

## Not run here (for the end batch)

- `bash scripts/accept.sh`; anything visible on a site (the card is BP13's); the pins (BP13);
  `lake comparator` itself (needs `bwrap`, not on macOS) as a cross-check of the verdicts.
