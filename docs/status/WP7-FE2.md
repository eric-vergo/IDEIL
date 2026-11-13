# WP7-FE2 status: the IDEiL parity runner and its gates

Branch `wt-fe2` (worktree `/Users/eric/Github/IDEIL-wt-fe2`), cut from main `2c631493` (TR8 merged: trust on by
default). Model: Opus. Spec: `docs/PLAN-7.md` §3.1 FE2 and the task brief. Targets: `docs/qa/round8/parity/VSCODE.md`
(FE3). Test-project copies: `/tmp/rok5-fe2`, `/tmp/pnt7-fe2`, `/tmp/pfm-fe2` (remove when done).

## Plan

1. Script step `idle <ms>` (`IdeilGui/Script.lean` `frameWanted`), stub tests (`LeanTests/ScriptIdle.lean`).
2. `docs/qa/round7/tools/qa2_cpu.sh`: the pid file per launch, checked against the live process; a test.
3. `c/ideil_gui_wheelinj.c`: events at absolute times and the idle wait woken, so a wheel stream can run at the
   display's rate (M2's frames per second).
4. `scripts/parity.sh` + `tests/parity/ideil/` (scenarios, `parity.py` aggregator: one JSON per run, a Markdown
   table, the gate with report-only and failing metrics, `--selftest` with planted regressions).
5. M11 row: `scripts/elab-parity.sh --server` (lean with the language server's options, decision 55).
6. `accept.sh` `parity` block.
7. Runs: the quick set five times (gate decisions), the project set, M9 idle-step against script-less.
8. Docs: decision file, manual, PURITY, FEATURES, BUGS, API pages; `qa.sh --quick`; main merged.

## Step log

| Step | Commit | What |
|---|---|---|
| 1 | (this commit) | `idle <ms>` step; `LeanTests/ScriptIdle.lean` (6 checks pass; `ideil-gui-test` 3576 passed, 0 failed) |
| 2 | (this commit) | `qa2_cpu.sh` waits for its own launch's token beside the pid file and checks the pid runs the measured executable; `qa2_run.sh` writes the token; `tests/parity/ideil/test_qa2_pid.sh` PASS on the branch, FAIL on the parent's tools (run 2 sampled the dead pid of run 1: RSS 0, and waited 45 s for its own launch's timeout) |
| 3 | (this commit) | `c/ideil_gui_wheelinj.c`: events on a grid of absolute times (fractional ms), so a 120 Hz stream is possible; probe key `progress` (`IdeilGui/Probe.lean`); test module renamed `LeanTests/ParityHarness.lean` (7 checks) |
| 4 | `ec05795e`…`aa02598f` | `scripts/parity.sh`, `tests/parity/ideil/{parity.py,launch_stamp.py}`, feel scenarios `wheel-stream`, `taps-long`, `idle-step/-wait/-none`; `elab-parity.sh --server`; `accept.sh` parity block; decision file, PURITY, FEATURES, BUGS (FE201–FE203), manual |
| 5 | `e3d7a24c` | quick set five times, full set once, M9 pairs: `docs/qa/round8/parity/ideil/` (README with the table); M2 distance rows failing, the rest report-only |
| 6 | `e3d7a24c` | gate: build `--wfail` + test executables, own tests, `qa.sh --quick` QA PASS (836 s; unit retried: 50k first-frame timing) |
| 7 | `15c70131`, `f66dd1c9` | main `aa5ddaaf` merged (accept.sh: TR5 and FE2 rows kept; BUGS both sides); M12 probe (EN6 landed); rok session `rok-2` |

## Resume notes

- Run outputs live in `/tmp/fe2-*` until copied into `docs/qa/round8/parity/ideil/`.
- Project copies `/tmp/rok5-fe2`, `/tmp/pfm-fe2`, `/tmp/pnt7-fe2`: remove at the end.
