# FX-ACC8: the findings of round 8's final acceptance and of the review before the release

Round 8, batch FX-ACC8. Worktree `IDEIL-wt-r8-fxacc8`, branch `wt-r8-fxacc8`, from main `87226e6d`.
Decision record: `docs/decisions/FX-ACC8-permits-and-project-settings.md`. Times read with `date`.

**Gate: not run yet when this was written (2026-11-16 14:18).** The steps below are done and committed;
the batch gate, the acceptance rows, the suites and the landing are still to come (resume from "To do").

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

## To do

- The site flows at the new pin; `elab-parity.sh --gate` on a pnt7 copy; the batch gate (`--manual`,
  `--frames`); the four acceptance rows; the pty and engine suites; the verdict tests; `spawn-check.py
  --plants`; a re-check by an agent that wrote none of it; the report sections; the landing.
