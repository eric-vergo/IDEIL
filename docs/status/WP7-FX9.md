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
- [ ] 2b. Dynamic claiming of units by the shards (`IDEIL_TEST_CLAIMS`), cost order (`IDEIL_TEST_COSTS`).
- [ ] 2c. Timing checks moved into `timing` units; the TH timing into the registry.
- [ ] 2d. `qa.sh` stages: shards under the HOME guard, `gui-timing`, `th-provenance` without timing.
- [ ] 2e. `par.py`: admission by cores and load, heavy stages spread.
- [ ] 3. Proof: ten runs, planted failures, equal counts, limits lowered.
- [ ] 4. Main merged, gate.

## Measurements (load average beside each figure)

Per unit (whole suite, one process, load 25-37), the slowest: `R6F2Misc.run` 33.3 s (2 checks: opening the
theme designer at 1440 × 900), `ThRecipeJobs.run` 23.5 s, `ThRecipe.run` 11.2 s, `R6B5aHit.run` 8.3 s,
`R6S5Resident.run` 7.1 s, `PxEmbed.run` 6.7 s, `LargeFileKeys.run` 2.9 s; 125 units, 118.9 s in all.
