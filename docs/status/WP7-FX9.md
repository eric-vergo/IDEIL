# WP7-FX9 status: gate speed

Branch `wt-fx9` in `/Users/eric/Github/IDEIL-wt-fx9`. Scratch: `/tmp/fx9-*`.

## Steps

- [x] 0. Worktree, symlinks, APFS-cloned `.lake` and `manual/.lake`; preconditions FX6, FX2, TH14, TH6 merged.
- [x] 1a. Baseline stub suite: 4,128 checks, 123 s wall at load 10-21 (`/tmp/fx9-base1.out`).
- [x] 1b. HOME: the suite under an empty HOME (as `gui-test-home`) passes the same 4,128 checks; the only
      differences in the names are measured numbers inside three timing checks' names. Nothing is written
      under the empty HOME.
- [x] 2a. `LeanTests/Support/Units.lean`: `units% do` makes every `f … ck` / `f … r` line of the stub
      suite's `main` a unit; `IDEIL_TEST_SHARD`, `IDEIL_TEST_UNITS`, `IDEIL_TEST_UNIT_TIMES`. The inline
      checks of `LeanTests/Gui.lean` moved into `coreChecks` (unit 0). Same 4,128 check names.
- [x] 2b. Dynamic claiming of units by the shards (`IDEIL_TEST_CLAIMS`), cost order (`IDEIL_TEST_COSTS`),
      claims recorded per shard, `IDEIL_TEST_RERUN` for the retry.
- [x] 2c. Timing checks moved into timing units (list in `docs/decisions/WP7-FX9-gate-speed.md`); the five TH
      timing checks into the registry; bounded lock wait; not comparable above load 33 or without the lock.
- [x] 2d. `qa.sh` stages `gui-1..4` (under the HOME guard), `gui-timing`, `th-provenance` without timing;
      the claims' coverage checked; failed stages name their checks.
- [x] 2e. `par.py`: admission by cores and load, at most `IDEIL_TEST_HEAVY` heavy stages, `--late`.
- [x] 3a. Equal check counts: 4,128 + 108 = 4,236 before; 4,100 + 33 + 103 = 4,236 after, names equal.
- [x] 3b. Planted failures, first run (`/tmp/fx9-qa-planted1.log`): `gui-1=FAIL(1; failed: planted failure B;
      planted failure D)`, `gui-2=FAIL(1; failed: planted failure A; planted failure C)`,
      `gui-timing=FAIL(1; failed: planted timing failure; …)`. Shards 3 and 4 started after the plants were
      claimed; second run with longer plants under way. The not-comparable path by hand: `IDEIL_TIMING_MAX_LOAD=0`
      gives `1 not comparable` and exit 0; `=1000` gives the failure and exit 1.
- [ ] 3c. Ten runs side by side; before figures from the base tree `/tmp/fx9-base` (3e075d1c).
- [ ] 4. Main merged, gate.

## Measurements (load average beside each figure)

Per unit (whole suite, one process, load 25-37), the slowest: `R6F2Misc.run` 33.3 s (2 checks: opening the
theme designer at 1440 × 900), `ThRecipeJobs.run` 23.5 s, `ThRecipe.run` 11.2 s, `R6B5aHit.run` 8.3 s,
`R6S5Resident.run` 7.1 s, `PxEmbed.run` 6.7 s, `LargeFileKeys.run` 2.9 s; 125 units, 118.9 s in all.
