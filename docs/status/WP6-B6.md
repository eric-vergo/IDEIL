# WP6-B6 status: the module layering, made real and gated (round 6)

Branch `wt-b6` (worktree `/Users/eric/Github/IDEIL-wt-b6`), cut from main `5589706` (D3a); main
`87f9b66` (C1) and then `03bd063` (F-2, H1) merged; the final acceptance ran on `69fa7ef`. Decision:
`docs/decisions/WP6-B6-layering.md`; the full violation list with the fix of each:
`docs/review/LAYERING.md`; the table: `scripts/layers.txt`.

## Outcome

* Every upward import fixed, none accepted: 8 upward edges and 2 layer cycles at `5589706` (the
  six D3a found, plus `Engine.Embedded` / `Embedded.GoTo` → `Project.SrcPath` and the Kernel ↔
  Engine pair split into its two edges), and the one forbidden import of the UI core
  (`Ideil.Rt.IO` through `Core.Document`). `layer-check: PASS (239 modules in 12 layers, 709
  imports between them, 0 exceptions, UI core of 167 modules)`.
* The order differs from the brief's in one place that matters: the pure UI core sits *below*
  `Ideil.Project` and only the shell loop (`UI.App`, `UI.EngineBridge`, `UI.Launch`) above it;
  that makes the eight Project → UI data imports downward without moving UI files (decision §1).
* Gate: `scripts/layer-check.sh` (→ `scripts/layer_check.py`), stage `layer` of `scripts/qa.sh`,
  about 1 s, writes nothing; self-test plants each kind of violation.
* Moves (one commit each): `ElabResult`/`CommandEnv` → `Ideil.Kernel.Types` (`131cba1`);
  `Project.SrcPath` → `Engine.SrcPath` (`892d2be`); `Edit.AbbrevTable` → `Lang.AbbrevTable`
  (`5eb66a0`, test follow-up `9b8f9a1`); `Edit.Run` → `UI.RunEdit` (`f88ed0e`); `Core.Document`
  split, IO half → `Project.Document` (`12ae41a`); decoder events → `Term.InputEvent`, `Event` →
  `UI.Event` (`2b1a485`). Gate `950d19c`, manual `26312ac`, docs `8de843f`, style/doc gates on the
  moved modules `1d7751b`, brand `e84998e`, H1 headers `69fa7ef`; merges `8f897c1`, `90f7b2f`.

## Acceptance (final tree `69fa7ef`, main `03bd063` merged)

| Check | Result |
|---|---|
| `lake build --wfail` (default targets + `ideil-gui ideil-test ideil-gui-test ideil-engine-test ideil-kernel-test ideil-rt-test ideil-interp-test ideil-features ideil-doc-check`) | no warnings |
| `scripts/qa.sh` (full) | **QA PASS** (604 s), every stage ok incl. `layer`, `purity`, `style`, `doc-check`, `docs`, `crashdump` (0 new); unit 1076/0, gui stub 2958/0, engine-unit 349/0, pty 225 OK (4 skipped). Before the second merge: PASS 591 s |
| check names (`IDEIL_TEST_NAMES=1`, sorted, digits normalised; main `03bd063` built in a detached worktree) | `ideil-test` 1076 = 1076, `ideil-gui-test` 2958 = 2958, `ideil-engine-test` 349 = 349: identical (also against `87f9b66` before the second merge) (B6 adds no Lean checks; its tests are the gate's self-test) |
| `R6B5aHit` | digests pass; full dumps (`IDEIL_B5_HIT_DUMP`, 33 scenes) byte-identical to main's |
| `home-leak-check.sh` × 3 test executables | nothing written under HOME |
| `tests/engine/run.sh` | 300 passed, 0 failed |
| `purity-check.sh` | PASS; runtime-IO call sites 19 = 19 on main, no allow-list row moved (none of the moved code uses `IO.FS`/`IO.Process`) |
| `brand-check.sh` | PASS |
| `gui-smoke.sh`, `gui-regress.sh`, `bundle-app.sh --test`, `mac-menu-check.sh`, `mac-smoke.sh` (under `/tmp/ideil-gui.lock`) | gui-smoke PASS, gui-regress PASS (every golden 0 px), bundle-app --test OK, mac-menu-check PASS, mac-smoke PASS (incl. its own gui-smoke, bundle, lights-check, mathlib-check). An earlier mac-menu-check on the first merge failed its frontmost check (VS Code was in front) and passed on the retry |

## Build time (measured; the machine was shared with other agents' QA runs, load 14–30)

| Measure | main `87f9b66` | B6 |
|---|---|---|
| full rebuild of all targets (`rm -rf .lake/build`) | 86 s, 670 modules (first run on `5589706`: 82 s) | 82 s, 674 modules |
| a definition added to `Ideil/Core/Buffer.lean`, rebuild | 44 s, 63 s (212 jobs) | 72 s, 87 s (211 jobs) |
| a definition added to `Ideil/Core/Text.lean`, rebuild | 48 s (192 jobs) | 45 s (192 jobs) |
| a comment added to `Ideil/Core/Text.lean` | 1 s (1 job: Lake cuts off unchanged `.olean`s) | 1 s |

The rebuilt sets are the same size (one module fewer for Buffer). The Buffer wall times differ with
the load: the summed per-module times of the two logs are 500 s (main, load 14) and 768 s (B6, load
30) for the same 211–212 modules, so the gap is contention, not the graph. Not verified on a quiet
machine.

## Open notes

* Namespaces kept for the style pass: `Ideil.Term.Event` in `Ideil/UI/Event.lean`;
  `Ideil.Core.Document.load` etc. in `Ideil/Project/Document.lean` (decision §3).
* `qa.sh`: the `layer` line, plus the `abbrev-sync` line's path (the table moved).
* `Ideil.Project.Search` → `UI.Sorries` → `UI.State`: downward and allowed, but that one project
  module rebuilds on any UI-core change (LAYERING.md "Observations").
* Pre-existing docstring gaps in `Term.Input`, `Kernel.Types`, `Core.Document` (modules touched,
  not moved) left to the style pass; the moved and new modules pass `--enforce` of both checkers.
* Stale D3a items done: `Kernel/Route.lean` (and `Verify.lean`) comment; the overview's layering
  prose. `WP6-D1-manual.md` §2 left as history.

## Re-merge onto main `a93dbee` (C2f test style pass, X3 test infrastructure)

Merges `c963cbf` (main `75e2c8b`: the three conflicting test files take main's formatted text with
B6's seven call-site changes re-applied) and `373c4fe` (main `a93dbee`: the `layer` stage and the
`abbrev-sync` path carried into qa.sh's `tstage` structure; `accept.sh` runs it inside qa).

| Check | Result |
|---|---|
| `lake build --wfail` (all targets) | no warnings (731 jobs) |
| `style-check.sh --enforce`, `ideil-doc-check --enforce` | PASS (79 / 83 files, 0 violations) |
| `scripts/accept.sh` | **ACCEPT PASS (13 checks)**, wall 335 s, GUI lock held 115 s: build, qa (incl. `layer` ok 1.9 s), pty 225 OK, engine 301/0, docs-bundle, gui-smoke, gui-regress, mac-free, bundle-test, menu-check, mac-locked, idle-cpu, crashdump 0 new; logs `.lake/accept/20261111-222107` |
| check names vs main `a93dbee` (detached worktree; sorted, digits normalised) | 1076 = 1076, 2958 = 2958, 349 = 349: identical. The raw gui-test diff shows one line, `R6M2 stub: one math render per formula…`, split at a different point by a script's `expect ok` line printed from another task (stdout interleaving, same name both sides). Main's first engine-test run failed 3 checks for lack of a built `ideil-engine` worker in the fresh worktree; after building it, 349/0 and names identical |
| `R6B5aHit` | full dumps (33 scenes) byte-identical to main's |
| `layer-check.sh`, `purity-check.sh`, `brand-check.sh` | PASS |
