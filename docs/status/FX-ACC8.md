# FX-ACC8: the findings of round 8's final acceptance and of the review before the release

Round 8, batch FX-ACC8. Worktree `IDEIL-wt-r8-fxacc8`, branch `wt-r8-fxacc8`, from main `87226e6d`.
Decision record: `docs/decisions/FX-ACC8-permits-and-project-settings.md`. Times read with `date`.

**Gate: `BATCH GATE PASS`** (16:20 on 2026-11-16, at `902aa98f`; every step ok:
[`docs/qa/round8/accept/fxacc8/batch-gate.txt`](../qa/round8/accept/fxacc8/batch-gate.txt)). Command: `bash
scripts/batch-gate.sh --id FX-ACC8 --targets "ideil ideil-gui ideil-engine ideil-engine-lib ideil-engine-rt
ideil-test ideil-gui-test ideil-engine-test ideil-product ideil-gui-product" --units
"LookupPermit, VerdictOracle, TabCheckStates, EngineStartMessages, VerdictCurrency" --test (the watchdog; the
terminal tests `test_project_settings`, `test_kernel`, `test_verdict_currency`; `mac-drive.sh selftest`;
`flicker_check.sh --selftest`; the whole unit suite; the site flows `replay codesite stats nodeview policy
staticmath`) --frames --manual`. Not run by the gate (left to the sentinel): auto-blueprint crashdump dmg-build
engine-unit fuzz fuzz-build gui-<k> gui-timing proofs provenance pty unit unit-timing. After the gate four small
commits followed (the fake Lake of the blueprint tests answers the lookup; one golden; a drag planned against the
real screens; documents), each checked by the runs below, without a second gate. Written 2026-11-16 17:48.

## Done

- R8-ACC-01: a running Lake lookup asks its own permit (`Permit.stillHeld`); `runWithTimeout` says how the
  child ended (`RunEnd`); a stopped lookup is never a timeout. Cause confirmed by reproduction on the build
  before the fix (`/tmp/FX-ACC8-old`): the re-check added in `c300d163`.
- R8-ACC-06 (the review's finding): a check without the project's settings is `EngineRun.noProject` (tab
  `L?`, no dash or tick in the gutter, status items without ticks, `ideil-engine` exit 3 and no verdict).
- R8-ACC-07 (found by the extended oracle): the gutter's tick only while the engine item is current.
- R8-ACC-02: named targets for an instance started with `IDEIL_GUI_INJECT`; the lights check passes on the
  display, and fails planted (`docs/qa/round8/accept/fxacc8/lights-check.txt`).
- R8-ACC-03: `flicker_run.sh` `place`; `mac-drive.sh edgedrag` refuses a press on no screen; self-tests.
- R8-ACC-04: `t1b.sh` refuses a flow's name as its folder; `accept.sh` runs `codesite replay`.
- R8-ACC-05: recorded in `docs/HANDOFF.md`; the fingerprint not changed (reason in the BUGS row).
- Small: `t1b.sh` stops its fake servers by pid; `LongLine.timing` capped at load 8; the batch gate's
  `engine-lookup` step; `elab-parity.sh --gate` fails on a run without the project's options.
- VersoBlueprint pin `fd59b81e` (pull request #13 merged on the fork's trunk): the generator rebuilt offline,
  `/tmp/rok5` and `/tmp/noper5` moved and their sites rebuilt offline (replay accepted, 15 and 62 modules).

- The fork's browser suite at `fd59b81e`, offline, by a subagent (a local clone under `/tmp/FX-ACC8-vbp`, the
  packages seeded by APFS copies, git limited to local transports, the fork checkout's own venv read-only):
  `test_each_node_has_its_own_divider` and `test_nodes_of_a_run_are_spaced_in_every_style` (five styles) passed
  in Chromium, their first run ever; the whole file 34 passed, 35 skipped (Firefox); the whole suite 146
  passed, 5 failed, 145 skipped, 2 errors. The five failures are in the known baseline of six (two graph
  layout, docstring Markdown, proof-uses panel, grouped uses alignment); the two errors are the slides tests'
  set-up (`lake update` in `project_template` wanted to fetch LeAnTeX; the transport refused it, nothing was
  downloaded). Firefox and WebKit not run.

- R8-ACC-08 (the second review's finding): lean4lean's replay has its own state (`K+`, a ring, "replayed N
  (imports as given)"); the double tick is the re-check's alone. Frame digests (30 frames of the workbench
  scene) and the golden `theme_designer.png` re-recorded, each in its own commit.
- A file whose own answer from Lake is still to come counts as still being checked (`⟳ [awaiting Lake]`).

## Run after the fixes (this branch; display 2560 × 1440 points, scale 2, 60 Hz)

| What | Result |
|---|---|
| Batch gate | `BATCH GATE PASS` (above) |
| `accept.sh --only docs-bundle,elan-default,mac-locked,flicker` (17:02) | `ACCEPT PASS (7 checks)`; flicker on its retry (25 drags, 2,177 frames, 0 affected, control 2 of 2); [`accept-rows.txt`](../qa/round8/accept/fxacc8/accept-rows.txt) |
| `accept.sh --only engine,…` (16:23) | engine PASS, 468 / 0; the three other rows failed in that run for the reasons in `accept-rows.txt` and passed in the run above |
| Whole terminal suite (`run_par.py`) | 354 tests OK, 5 skipped |
| Whole unit suite | 1,095 / 0 |
| Whole stub suite | 6,614 passed; 6 failed before their fixes (the digests, two checks adjusted) and long-line timing checks beside other builds; every unit named in the gate passes |
| Hidden GUI smoke | PASS, 102 flows |
| GUI regress with goldens | PASS after `theme_designer.png` was re-recorded (2,669 px in the preview's status row) |
| `elab-parity.sh --gate`, three large files of a pnt7 copy | GATE PASS: diagnostics the same; wall 0.84 ×, 1.06 ×, 1.00 ×; memory 1.00 ×; load 7.5 to 13.6 ([`elab-parity.txt`](../qa/round8/accept/fxacc8/elab-parity.txt)) |
| Lights check on the display, and planted | PASS 9 of 9; planted FAIL (5) ([`lights-check.txt`](../qa/round8/accept/fxacc8/lights-check.txt)) |
| `spawn-check.py --selftest`, `--plants`, plain | PASS, PASS, PASS |
| The terminal tests of the project's settings on the build before the fix | the four slow-lookup cases pass there (the editor could not meet R8-ACC-01); the options case fails there (`check: con-leche ✓ 33`) |
| The site flows at the new pin | PASS (in the gate) |

## The re-check by an agent that wrote none of it

A Sonnet reviewer ran its own slow-lookup and lost-options projects against the engine program before and
after the fix (as claimed), the new terminal tests, the three stub units, the tools' self-tests, and compared
the report's figures with the evidence files (they match). It found one gap: while Lake's own answer was
pending the gutter could keep its dash, and nothing tested that state. Fixed after the gate: such a file is
reported as found without the project's settings (no dash either), with a case in the verdict oracle; then
run again: the terminal suite (354 OK), the unit suite, the oracle, tab-state and digest units, the engine
lookup lane, the build with warnings as errors and the static and documentation checks. Not run again after
that change: the GUI suites and the manual build (its text changed in three sentences).

## Not run or not verified

- The full acceptance (all 25 rows) on the tree with these changes; the independent final check against the
  installed app; fuzz, provenance, parity and the th-timing rows.
- The flicker set on a 1080-point display (none attached): its placement there is checked by
  `flicker_run.sh --selftest-place` only.
- A GUI flow of the `L?` and `K+` states in the window: the bridge is shared with the terminal UI (tested end to
  end there); the window's icons and colours are checked by stub units.
- The proofs (`proofs-check.sh`): the branch touched nothing they import.
- `test_worker_that_stops_again_says_so`: four runs beside 30 CPU burners (load 18 to 30) passed; the failure
  seen once in the acceptance was not reproduced and the test is unchanged.
- The parity run's M4 launch figure printing `—`: not looked at.
- The external engine (another toolchain) on a project whose Lake lookup fails: Lean's own server makes that
  lookup; not tested here.

## Out of scope, noticed

- `scripts/gui-smoke.sh` still finds and ends its fake preview servers by a name pattern (`pgrep -f`, `pkill
  -f` on its own tag).
- `IDEIL_TEST_UNITS=<unit>` with `IDEIL_TEST_SHARD=timing` runs the whole timing shard.
- The engine program reads `IDEIL_FAULT`, `IDEIL_FAULT_HANG_MS` and `IDEIL_WORKER_RSS_FAKE` directly; the engine
  suite's watchdog test drives the product engine with the last, so moving them behind the test build needs a
  test build of the engine program first.
- `accept.sh --only mac-locked` or `flicker` without `docs-bundle` fails for want of the bundles instead of
  saying so.
