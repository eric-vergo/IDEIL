# R8-E1: enabling (round 8)

Branch `wt-r8-e1`, worktree `/Users/eric/Github/IDEIL-wt-r8-e1`. Seat O2.

## What was done

1. **`docs/PLAN-8.md`**: the round-8 plan (context, rules, the three lanes with their batches and
   done-conditions, verification, stops that need the owner, the end of the round, the record of answers
   including decisions 108-114). Written by a Sonnet subagent from the overseer's plan, checked here (one
   path outside the repository replaced).
2. **The shared lists** (`scripts/gen-registry.py`, `.gitattributes`). Per list, what was chosen and why:

   | List | Choice | Why |
   |---|---|---|
   | `lakefile.lean`, the `test_libs` table (225 rows, one per test module) | **removed**: one library `LeanTests` whose glob covers every module under `LeanTests/` | the rows only made Lake find the modules; a glob does that, so a new test module touches no shared file here. The build rebuilt nothing because of it |
   | `LeanTests/Gui.lean`'s unit lines (209) and test-module imports (160) | **moved** to `LeanTests/StubUnits.lean`: imports **generated** from the unit lines (sorted), unit lines **union-merged** | a unit line has to be written by hand (it may take arguments, some run twice with different sizes), but its order is not a contract: the shards of `qa.sh` already run units in cost order. The imports follow from the lines, so they are generated. `main` stays in `Gui.lean` (the modules' docstrings point there) and calls `LeanTests.StubUnits.all r ck coreChecks`; unit names, selectors and the cost file are unchanged |
   | `scripts/gui-smoke.sh` `FLOWS`, `tests/gui/t1b.sh` default flows (one line each) | **moved** to `tests/gui/smoke-flows.list`, `tests/gui/t1b-flows.list`, one flow per line, **union-merged** | a one-line list conflicts on every append; the order only sets which flow starts first. `--list` prints the same 92 flows as before. The flows' arms in the scripts stay code (an arm goes beside a related flow) |
   | `manual/coverage.tsv` | **union**, key (kind, id) checked | a lookup table, order free |
   | `tests/b5/hit-digests.txt`, `tests/th/frame-digests.txt`, `tests/th/screen-digests.txt` | **union**, key checked | keyed lines; a key twice after a merge means two branches recorded it: re-record on the merged head (the rule already) |
   | `docs/PURITY.md` (the ledger) and `manual/Manual/NonLean.lean` (generated from it) | **union**; ledger paths checked; the chapter is checked against the ledger by `purity-check.sh` | ledger rows are keyed by path. The check found one real leftover: `tests/gui/nodeview_flow.py` was in the ledger twice (an old and a new version of the row, the trace of an earlier merge); the old row is removed |
   | `scripts/brand-allow.txt`, `manual/api-allow.txt` | **union**, no line twice | allow-lists, order free |
   | `docs/FEATURES.md`, `docs/qa/BUGS.md` | **union**, no table row twice | rows are appended at the ends of their sections; IDs repeat across tables in both files, so the check is on whole rows |
   | `LeanTests/Unit.lean` main, `LeanTests/Engine.lean` main | **left as they are** | the unit suite's units are mostly defined in `Unit.lean` itself and its order matters (the spawn-hygiene unit runs last); the engine main is a dispatcher of command-line flags, each with its own set-up. Both changed rarely in round 7 |
   | `lakefile.lean` `c_objects` tables, `scripts/style-enforced.txt`, `LeanTests/TestEntryPoints.lean` `gateSelectors` | **left** | code or rarely changed |

   `gen-registry.py --check` (in the batch gate and the new `qa.sh` stage `registry`) fails on a unit or an
   import out of step, a unit line twice, a listed flow without its arm, a key or a table row twice (what a
   union merge of two edits of one line leaves) and a list without its `merge=union` rule. Its `--selftest`
   copies the lists into a scratch repository, has two branches each add to every list, merges them (no
   conflict, the check passes) and then has two branches change one key differently (merges, the check names
   the key). A second proof on the real tree: a clone of this branch, two branches each adding a test module
   with its unit line and imports, a `coverage.tsv` row and a `BUGS.md` row, merged without a conflict and
   `--check` PASS; the same merge without the union rules conflicts in `StubUnits.lean`, `BUGS.md` and
   `coverage.tsv`.

   The rules in `docs/AGENT-RULES.md` now say how to add to each list, and that no package `begin`/`end`
   marker comments and no new `IDEIL_<X>_ONLY` blocks are added (`IDEIL_TEST_UNITS` selects units).
3. **`scripts/batch-gate.sh`**: the build with warnings as errors (`--targets`), the batch's own tests
   (`--units`, `--test`, run with pipefail), the fast static checks every time (style, brand, purity, layers,
   local headers, walk-check, gui-flow-check, the registry check, docs-coverage), the digests' guard units
   (`--frames`), the full manual build in a gate place (`--manual`); a table of steps and one `BATCH GATE PASS`
   or `FAIL` line; `--selftest` (also a `qa.sh` stage). **`scripts/gate-slot.py`**: the gate-slot helper moved
   into the repository, same commands and places (`/tmp/ideil-gate`), two heavy runs at once, the one-time
   notice dropped; `docs/AGENT-RULES.md`, the agent definitions and `docs/HANDOFF.md` name the repository copy;
   `/tmp/ideil-gate-slot.py` is replaced by a copy of it after the landing, so agents already running keep
   working.
4. **Load-proof checks.** The Lean suites already judged their timing checks by load (timing units under the
   timing lock with the *not comparable* verdict, `loadBoundCheck` in the engine and document-pool suites).
   Three wall-time checks of the terminal suite did not: `test_stress` (a 50,000-line file opens in under 15 s),
   `test_th16` (start-up with a silent terminal no slower than with the query off) and `test_settings_files`
   (a refused theme file does not delay the first screen). They now go through `harness_py.load_bound`: a
   failure above `IDEIL_TIMING_MAX_LOAD` (default the core count) prints `NOT COMPARABLE: …` and skips the
   test, as the Lean suites report; at or below it the test fails. `test_stress`'s functional waits went from
   20 to 60 s so that the waits do not fail first. New `tests/pty/test_load_bound.py` checks the verdict.
   **What remains load-sensitive**: the GUI flows' fixed waits (`wait <ms>` steps and `expect` time-outs in
   `tests/gui/*.txt`), the stage time limits of `qa.sh` (raised in round 7, still fixed), and the parity
   gate's figures (measured under the timing lock; a busy machine makes them not comparable, by design).
5. **`docs/AGENT-RULES.md` and `.claude/agents/ideil-*.md`**: three Opus seats each with at most one Sonnet
   subagent, every agent counts; batches with one gate at the end (`batch-gate.sh`), no second gate after a
   clean merge; a batch keeps its own documentation current and builds the manual when it touched it; the
   sentinel every three or four landings (`qa.sh --quick` and the manual build); verification by a non-author
   against the real artifact; no token tracking; each seat lands its own batch under the merge lock; the
   shared-list rules; the load-proof rule; pull requests only inside the owner's forks with `--repo` named.
   The manual's Testing chapter describes the stub suite's registry, the `registry` stage and the batch gate.

## What was run

- `batch-gate.sh --id R8-E1` with the build of `ideil ideil-gui ideil-product ideil-gui-product ideil-gui-test
  ideil-test ideil-engine-test ideil-fuzz` (warnings as errors), the whole stub suite in one process, the
  four changed terminal tests (18 tests, OK), both self-tests, every static check and the full manual build:
  every step ok except two found and fixed (a long line in the Testing chapter; `gui-flow-check` read the
  flow lists as flows while they were `.txt` files under `tests/gui/`, so they are `.list` files), and the
  ledger rows of the two lists.
- **The landing gate** (`a4ce9aaa`): `BATCH GATE PASS`: build of the eight executables, the stub suite as
  `qa.sh` runs it (four claiming shards 1,399 + 1,652 + 868 + 1,930 = 5,849 passed, 0 failed; the timing
  units 74 passed), `test_load_bound`, both self-tests, every static check, the full manual build.
- The whole stub suite in one process: 5,922 passed, 1 failed: `engine item: a switch to a Lean file without a
  worker shows it starting in the tick of the switch` (`LeanTests.EngineItemSwitch.run`); it passes alone
  (3 / 3), and main's binary at `e6564ca2` fails it the same way in one process; likewise
  `IDEIL_TEST_SHARD=2/4` without claims fails `shown: after an eviction, the next frame fills the mask it draws
  again` on both binaries. Both are order-dependent checks that came with main: BUGS row R8E1-01.

## Not run

- `qa.sh` (the sentinel's), the unit and engine suites as a whole (their sources did not change; their
  executables were built), the GUI suites (only the flow lists' reading changed; `gui-smoke.sh --list`
  prints the same flows).

## Defaults taken

- The flow lists are `.list` files (not `.txt`) because `gui-flow-check.py` treats every `tests/gui/*.txt` as a
  flow script.
- `FEATURES.md` and `BUGS.md` are union-merged with a whole-row check rather than an ID check (IDs repeat
  legitimately). Two different edits of one row are not caught; the rule "take main's side in a row another
  batch owns" stays.

## Open questions for the owner

- None.
