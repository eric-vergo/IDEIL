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
      claimed. Second run (`/tmp/fx9-qa-planted2.log`, plants of 60 s): `gui-1=FAIL(1; failed: planted
      failure C)`, `gui-2=FAIL(124; failed: planted failure D)`, `gui-3=FAIL(1; failed: planted failure B)`,
      `gui-4=FAIL(1; failed: planted failure A)`, `gui-timing=FAIL(1; failed: planted timing failure)`. The
      not-comparable path by hand: `IDEIL_TIMING_MAX_LOAD=0` gives `1 not comparable`, exit 0; `=1000` the
      failure, exit 1. The lock held elsewhere (by hand, 2 s wait): 16 units `measured without it`, exit 0.
- [x] 3c. Ten runs on the branch, three on main, interleaved (table below).
- [x] 3d. Limits: `gui-<k>` 240 s, `th-provenance` 120 s (was 600), `gui-timing` 300 s; `engine-unit` stays 360.
- [x] 4a. Main merged (`2483e51f`; `FarJump.runWithKeys` became the timing unit `FarJump.timingWithKeys`).
- [x] 4b. Main merged again (TH15's `ThCompose.runTiming` registered as a timing unit; main's `thSuites` and
      `IDEIL_TR15_ONLY` kept). Counts on this head: the whole suite in one process 4,379 = 4,338 in four
      claiming shards + 41 in `gui-timing`, the same names; `IDEIL_TH_ONLY=1` 143 = 137 with
      `IDEIL_TH_NO_TIMING=1` + 6 timing checks, all among `gui-timing`'s.
- [x] 4c. Quick gate on the merged head `b3f15aca`: QA PASS (quick, 442 s); `gui-3=ok(retried)`: its first
      run failed `FX4 trusted folder: the graph page's declarations: the node view's from the manifest`
      (`LeanTests/WebJumpTrust.lean`, a wait on the web tab's page; passed alone on the retry).

## Measurements (load average beside each figure)

Per unit (whole suite, one process, load 25-37), the slowest: `R6F2Misc.run` 33.3 s (2 checks: opening the
theme designer at 1440 × 900), `ThRecipeJobs.run` 23.5 s, `ThRecipe.run` 11.2 s, `R6B5aHit.run` 8.3 s,
`R6S5Resident.run` 7.1 s, `PxEmbed.run` 6.7 s, `LargeFileKeys.run` 2.9 s; 125 units, 118.9 s in all.

## The gate, before and after (`qa.sh --quick`, one gate slot each, interleaved, 14:59-16:19)

"Beside" lists the other gate holding a slot at the start | at the end. Before = main at `fa1dcb86` in
`/tmp/fx9-base`; after = this branch at `2483e51f`/`21f44a43`.

| Run | Wall | Load (1 min) | Beside | Result | Retried | Within half of its limit |
|---|---|---|---|---|---|---|
| after01 | 399 s | 54 → 21 | TH16 \| TH16 | PASS | – | engine-unit 187/360 |
| before01 | 490 s | 21 → 22 | TH16 \| TR15 | PASS | engine-unit | gui-test 267/300, gui-test-home 265/300, engine-unit 239/360, api 160/300 |
| after02 | 211 s | 22 → 16 | TR15 \| TR15 | PASS | – | – |
| after03 | 369 s | 17 → 14 | TR15 \| FE13b | PASS | – | – |
| after04 | 379 s | 14 → 20 | FE13b \| – | PASS | – | – |
| before02 | 191 s | 20 → 11 | – \| TR15 | PASS | – | – |
| after05 | 431 s | 13 → 8 | TR15 \| – | PASS | engine-unit (B6 evalScratch) | – |
| after06 | 168 s | 8 → 20 | alone | PASS | – | – |
| after07 | 255 s | 20 → 12 | – \| TH7 | PASS | – | – |
| before03 | 157 s | 12 → 8 | TH7 \| – | PASS | – | – |
| after08 | 198 s | 8 → 13 | – \| TH7 | PASS | – | – |
| after09 | 469 s | 13 → 32 | TH7 \| TH7 | FAIL: engine-unit (B6 evalScratch, twice) | gui-timing (TH5b 13 ms > 10 at load 18) | – |
| after10 | 355 s | 16 → 34 | TH7 \| TH7 | PASS, gui-timing not comparable (TH14) | – | gui-1 105/150 (limit now 240), engine-unit 181/360 |

What changed: the stub suite's stages went from `gui-test` + `gui-test-home` (110 s each on a quiet machine,
up to 267 s beside a gate, against 300 s) to four shards of 28-40 s quiet, at most 105 s beside a gate, plus
`gui-timing` (9-51 s). The gate's wall time is now set by the pty suite (150-296 s) and, when the manual
changed, the docs stage: quiet, before and after are alike (157-191 s against 168-198 s); beside a gate the
after runs took 211-469 s against 490 s for the one comparable before run. No stub-suite stage was retried
or timed out in the ten runs. The retries and the failure in the table are in `engine-unit` (B6
`evalScratch`, also seen in other packages' gates today) and in TH5b's own timing check.

## Stage starts under `par.py` (after01, load 54)

`docs`, `pty`, `engine-unit`, `auto-blueprint` at 0 s; `provenance` held for the heavy cap until 28 s; at load
44 admission allowed 4 stages at once, so the light stages started from 147 s on; `gui-timing` last.

## Last merge of main (TH7's `ThCheck.runTiming` registered as a timing unit)

Counts on this head: the whole suite in one process 4,406 = 4,364 in four claiming shards + 42 in
`gui-timing`; `IDEIL_TH_ONLY=1` 171 = 164 with `IDEIL_TH_NO_TIMING=1` + its 7 timing checks, all in
`gui-timing` (a theme timing check's name says `not comparable` when its own load rule applies, so names are
compared with that in mind).

Quick gate on `7533779d` (main merged, `d2393311`): `QA FAIL (quick, 296s)`, every stage ok but `docs=FAIL(1)`:
`docs-coverage: FAIL` on three pending FEATURES rows of BP7 (FEATURES.md:858-860, "BP7: no section in
manual/coverage.tsv"), which came from main. No stage retried; the stub-suite stages and `gui-timing` passed.
The gate before it (`b3f15aca`, one merge earlier) passed: `QA PASS (quick, 442s)`.
