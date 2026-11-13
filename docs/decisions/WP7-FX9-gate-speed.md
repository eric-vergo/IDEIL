# WP7-FX9: the quick gate's speed: shards, a timing stage, one HOME-guarded run

## Problem

`bash scripts/qa.sh --quick` ran the whole stub suite (`ideil-gui-test`, 4,128 checks) twice, as `gui-test`
and as `gui-test-home` (the same binary under an empty HOME, its output thrown away), and its theme slice a
third time (`th-provenance`), beside the other stages. Alone the suite took 123 s at load 10-21; beside other
gates `gui-test` passed its 300 s limit, and timing checks failed under load and passed on the retry.

## Measured first (load average beside each figure)

| What | Figure |
|---|---|
| The whole suite, one process | 123 s (load 10-21), 122 s (load 25-37); 125 units (lines of `main`), 118.9 s in all |
| Slowest units | `R6F2Misc.run` 33.3 s (2 checks: the theme designer opened at 1440 × 900), `ThRecipeJobs.run` 23.5 s, `ThRecipe.run` 11.2 s, `R6B5aHit.run` 8.3 s, `R6S5Resident.run` 7.1 s, `PxEmbed.run` 6.7 s, `LargeFileKeys.run` 2.9 s |
| The suite under an empty HOME (`gui-test-home`) | the same 4,128 checks pass; the names differ only in three timing checks that print their measured milliseconds; nothing is left in the HOME |
| `th-provenance` (`IDEIL_TH_ONLY=1`) | 23 s, 108 checks (load 14-17) |
| Retries seen in today's gates (40 logs in `/tmp`) | `unit` 13 × on `50k first frame < 150 ms`; `engine-unit` 6 ×; `th-provenance` 2 ×; `gui-test` 3 × on named timing checks (`R6M1`, `R6M2`, the large file), the rest of its retries after a time-out (124) |
| `par.py` with 29 stages | 8 workers (min(8, cores / 3)); the four `--first` stages, then the rest in file order; machine-wide flock slots (cores / 2) shared by every runner; no notion of load or of which stages are heavy, so the pty suite, the manual, the doc check, the engine suite, the auto-blueprint builds, two stub suites and `th-provenance` started within the first seconds |

## Choices

1. **Units without a list** (taken): the stub suite's `main` is written `units% do`; a macro
   (`LeanTests/Support/Units.lean`) makes every top-level line `f … ck` or `f … r` a numbered unit, so a
   package that appends `Foo.run ck` to the registry adds a unit without touching anything else, and the
   registry keeps its line-per-module format (the integrator's union merge). The inline checks of
   `LeanTests/Gui.lean` moved into `coreChecks` (unit 0); their early `return 1` after a failed step became
   `return` (the failed step's check still fails the run). Alternatives: a hand-kept list of modules per
   shard (rejected by the brief: someone must edit it); a hash of the module name per shard (no list, but
   the 33 s unit and its neighbours land wherever the hash puts them).
2. **Shards that claim units** (taken): `IDEIL_TEST_SHARD=k/n` with `IDEIL_TEST_CLAIMS=<folder>`: every
   shard walks the units, the costliest first by the last run's unit times (`IDEIL_TEST_COSTS`, written
   by `qa.sh` after each run; units it does not know first), and runs a unit when it is the first to make
   the folder's entry for it. The shards end within seconds of each other whatever a module costs, and
   together run each untimed unit exactly once; `qa.sh` fails a shard stage when the claims do not cover
   every unit. A retried shard runs again exactly the units it claimed (`IDEIL_TEST_RERUN`). Without the
   folder, `k/n` is a fixed round-robin (for a hand run). Alternative: fixed round-robin in the gate: the
   shard holding `R6F2Misc.run` ends 20 s after the others.
3. **Four shards** (taken; `IDEIL_GUI_SHARDS`): one shard's floor is the 33 s unit; four shards of about
   30 s each reach it at 24 cores beside the other stages; more shards would only wait on that unit.
4. **The HOME guard on every shard, the suite run once** (taken): every check passes the same under the
   empty HOME, so no check depends on HOME; what depends on it is the guard. Each shard (and the timing
   stage) runs under `scripts/home-leak-check.sh`, which now passes the output through, so every check
   runs once under an empty HOME that must stay empty. Alternative: keep the second full run: twice the
   CPU for no check that the first run lacks.
5. **Timing checks in one stage** (taken): a unit whose function's last name component contains `timing`
   is a timing unit; the checks that bound a measured time moved into such functions (list below) and run
   in `gui-timing`, one unit after the other, each under the machine-wide timing lock, started by
   `par.py` once every other stage has started and at most two still run. A failure while the load stays
   above the core count (`IDEIL_TIMING_MAX_LOAD`; above it the processes wait for a core), or without the lock (other runs held it more than 120 s in all,
   `IDEIL_TIMING_LOCK_WAIT`), runs the unit once more and is then reported `not comparable`, named in the
   stage's result, as `th-provenance`'s timing checks already did; at or below that load under the lock a
   failure fails the gate. `th-provenance` keeps its other checks (`IDEIL_TH_NO_TIMING=1`). The unit suite's
   `50k first frame` check stays in `unit` (the unit suite has no units; outside this package's suite).
6. **`par.py` admission** (taken): at most N stages while the load average is at most the core count,
   N × cores / load (at least 2) above it; at most `IDEIL_TEST_HEAVY` (max(2, cores / 6)) heavy stages at
   once (`--heavy`: the pty suite, the manual, the auto-blueprint builds, the engine suite, the provenance
   clone), a waiting heavy stage letting light ones start; `--late` for the timing stage. Alternative: a
   fixed lower worker count: slower on a quiet machine for no gain.

## Checks moved

The count is the same. On the branch point: 4,128 checks in `gui-test` + 108 in `th-provenance` = 4,236; after:
4,100 in the shards + 33 in `gui-timing` + 103 in `th-provenance` = 4,236, the same names. On the merged head
(main added `FarJump`): main's `gui-test` 4,238 + `th-provenance` 108 = 4,346; after: 4,203 in the shards + 40
in `gui-timing` + 103 in `th-provenance` = 4,346; the whole suite in one process (4,243, the 5 theme timing
checks now among its units) has the same names as the shards and `gui-timing` together.

| From | To (timing unit) | Checks |
|---|---|---|
| `LargeFileKeys.run` and `FarJump.run` (`FarJump.runWithKeys`) | `FarJump.timingWithKeys` (`LargeFileKeys.timing`, then `FarJump.run`: most of their checks are time ratios on the same 500,001-line file) | 17 |
| `R6M1Math.run` | `R6M1Math.timing` | 1 |
| `R6M2Math.run` | `R6M2Math.timing` | 1 |
| `V6Pages.run` | `V6Pages.infoTiming` | 1 |
| `RepoHardening.behaviour` | `RepoHardening.globTiming` | 4 |
| `LocalHardening.behaviour` (`lineLinear`) | `LocalHardening.lineTiming` | 1 |
| `O1Outline.run` (part 7) | `O1Outline.timing` | 1 |
| `R6A3Regex.run` (the time bounds) | `R6A3Regex.timing` | 4 |
| `R6A3Find.progress` (the scan's time) | `R6A3Find.scanTiming` | 1 |
| `R6F7Resize.run` (`Screen.fill`) | `R6F7Resize.fillTiming` | 1 |
| `B9Fresh.run` (`real`) | `B9Fresh.realTiming` | 2 |
| `V1Pixel.timing` | (already a timing unit) | 1 |
| `th-provenance` | `ThProv.runTiming`, `ThDesigner.runTiming`, `ThRecipeJobs.runTiming`, `ThPixel.runTiming`, `ThCompose.runTiming`, `ThCheck.runTiming` | 7 |

Not moved: checks on a simulated clock (the frame pace, fades, debounces: they read the state's `nowMs`),
and `LB3 shell runGit: Cancel ends git and its child within a second` (a one-second bound on a kill, part of
a larger fixture; it has not failed in a gate).

## Limits

From the longest run of each stage in ten gates on this branch (loads 8-54, most beside another gate):
`gui-<k>` 240 s (longest 105 s; `gui-test` and `gui-test-home` had 300 s and took up to 267 s in the
comparison runs on main), `gui-timing` 300 s (longest 51 s in the gates, 93 s by hand with the lock held
elsewhere; the lock wait alone may take 120 s), `th-provenance` 120 s (longest 23 s; was 600 s).
`engine-unit` keeps 360 s: it took up to 187 s here (239 s on main), more than half its limit, so the
measurements do not allow a lower one.

## Defaults taken, pending the owner's review

- Four shards; the timing stage's load limit is the core count (24 here): the checks' own limit, 33, let
  three of them fail at load 26 beside other agents' work (R6M2's frame 10.9 ms against 9, TH14's and TH5's
  p95); the lock wait 120 s.
- A timing failure without the timing lock (other runs held it) is reported not comparable, like one above
  the load limit.
