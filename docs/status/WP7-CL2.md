# WP7-CL2 status: the close of round 7

Branch `wt-cl2` in `../IDEIL-wt-cl2`, from main `b15e8c45`. Model: Opus. Spec: the task brief and
`docs/PLAN-7.md` (sections 1, 3.10, 3.13, 3.14, 5, 6). Preconditions FX-END and DOC6 merged (markers
present). Documentation is this package's own (the documentation pass has landed).

## Steps

- [x] 0. Worktree set up (symlinks, APFS-cloned `.lake`, `manual/.lake`, `proofs/.lake`; LeAnTeX at the
      pinned `856cb93b` in all three).
- [x] 1. `ownsrc`: `tests/gui/t1b.sh ownsrc` reads the line of `structure Pos` from the copied
      `Buffer.lean` and writes it for `@LINE@` into the page and the flow (`$work/d4_source.txt`, as
      `nodeview` does). Other pinned lines: `grep -rn 'ideil:source/\|\.lean:[0-9]' tests/` finds only
      fixture files of the tests themselves (scenario projects, fake toolchains) and line 1 of
      `c/ideil_sys.c` (the header; C files are outside the rule); `LeanTests/OwnSourceLinks.lean` and
      `WebGate.lean` parse `ideil:source/Ideil/Core/Buffer.lean:23:1` against files they write
      themselves, not the product's. `scripts/gui-flow-check.py` refuses a pinned line of a file under
      `Ideil/` or `IdeilGui/` in a flow, a served page under `tests/fixtures/` or a runner source under
      `tests/gui/`, and `expect cursor = <n>:…` after `expect file ~` such a file; self-test planted
      (four cases); on the parent's fixtures it names the two pinned places. `t1b.sh ownsrc` PASS
      (13 expects). **`bash scripts/gui-smoke.sh` in full, hidden, in a gate place: 92 jobs, 0
      failed, 91.4 s on 8 workers, `gui-smoke: PASS`** (load 1.2 at the start, 5.6 at the end).
- [x] 2. Crash dialogs. Measured with an aborting copy of `ideil-engine` (a fresh name, so the
      reporter's per-day limit cannot hide a report): ports reset to none (the product's spawn,
      `crashpad_off.detach`): a report; a stand-in handler that destroys the message (the test until
      now): caught **and** a report; a handler that answers it as handled: caught, **no report**.
      Platform binaries (`/bin/sh`) drop inherited handlers at exec, so a shell is no control; the
      CLT's hardened Python is killed for setting exception ports. So: `crashpad_off.QuietCrashes`
      (the answering handler), used by `test_spawn_attrs.py`'s stand-in; the control is now
      `ideil-engine --engine embedded --diags` on the deep-recursion fixture (our binary, not an
      app, aborting in its own process: no reset, so it reaches the stand-in); `App(quiet_crash=True)`
      in the terminal harness for the two tests whose `ideil` crashes on purpose
      (`test_crash.test_embedded_stack_overflow_recovers`, `test_unsaved_work.
      test_crash_handler_replaces_the_copy_whole`). Runs: spawn-attrs 1 / OK, then `test_crash`
      21 OK, `test_unsaved_work` 8 OK, `test_spawn_attrs` 1 OK, with 3 new reports, all
      `ideil-engine-rt` (before: also `ideil`, `Python` per run). **What remains, and why**: the
      crashes of children IDEiL starts itself (`ideil-engine-rt` and `ideil-engine` workers: the
      supervised overflow tests of the terminal and engine suites and the spawn-attrs case;
      `lean` workers of Lean's own server: the external route's crash tests, scenarios QA1-01 and
      QA1-05, the old-toolchain stop test): IDEiL resets their crash ports under any inherited
      handler (FE7, so that a terminal's reporter writes no dump), which hands them to the system's
      reporter; the test cannot reach them without a test-build switch in the C spawn, left for
      round 8. None of them is an app, so none raises a dialog. Nothing under the owner's Library
      was deleted. My first experiments (before the measurement above) ran the CLT's Python, which
      macOS killed for the exception-port call: three `Python` reports and possibly three dialogs
      at 17:53-17:54 came from that.
- [x] 3. FX-END's Docs to write: `Architecture/UiMath.lean` (a display formula scrolled above the
      pane, the smoke flow `math_scrolled`), `Architecture/Testing.lean` (a unit that throws, a
      selector naming no unit, the stub main's hook table, `TestEntryPoints`, `ctorNames%`; the flow
      gate's pinned-line rule, `QuietCrashes`), FEATURES (the pane-math row's coverage; the engine
      item row), `docs/QA-GUI.md` (the flow gate rule, quiet crashes). The user guide needed nothing.
- [x] 4. `docs/research/round7/s1/steps/jump.txt` from `/tmp/ideil-accept/sc1/steps/jump2.txt` (Back
      finds the file checked). The stale `✓` after a switch was real: `onDocSwitched` reset the
      bridge's label but the state kept the left tab's until the next engine poll (every 100 ms in
      the GUI); now the switch makes the poll due in its own tick (`App/Commands.lean`
      `docSwitched`). Test `LeanTests/EngineItemSwitch.lean` (stub suite, `IDEIL_TEST_UNITS=
      EngineItemSwitch.run`: 3 / 0) through the shared loop on the stub engine. BUGS CL2-01..03.
- [x] 5. `docs/qa/round8/accept/` (run 2's table, result, parity tables, elab-parity, theme timing,
      rebuild-compare; README with the summary and the figures of record); `PASS-SC1.md`.
- [x] 6. `bash /tmp/ideil-time/scripts/run_all.sh "2026-11-14 18:13"` (read-only on the repository; 15 s);
      the report's totals brought to the final figures and committed as `docs/TIME-SPENT-ROUND-7.md` with a
      one-page summary first (the verdict in its first paragraph: the slowdown was real by the calendar and
      by effort, not per package or per landed change) and its 20 tables in `docs/qa/round8/time/`; a copy
      back in `/tmp/ideil-time/TIME-SPENT-ROUND-7.md`. The scripts stay outside the repository.
- [x] 7. `docs/NIGHT-REPORT-7.md`: verdict, delivered by track, the numbers, the end batch, forks and LeAnTeX,
      incidents, not done or not verified, twelve hand-check recipes, round 8.
- [x] 8. `docs/qa/round8/OWNER-LIST.md`: 23 differences from VS Code, 7 flagged defaults, 7 licence and
      release questions, then 516 small defaults by track (generated from the ledger export with the
      curated and the already-decided ones left out), and the questions later decisions answered.
- [x] 9. `docs/HANDOFF.md` rewritten for round 8 (state, the fixtures after a reboot with the built
      Reference and the generator sources, the rules, the first items, "Carried to round 8");
      `docs/PLAN-7.md` 3.10, 3.13, 3.14, section 6's Scale and Close rows, the inputs; `docs/AGENT-RULES.md`
      gains the pinned-line and quiet-crash rules. The DM2 records' citation of the reference mock-ups
      (not in the repository: QA pictures are ignored) corrected.
- [x] 10. Checks on the head (main has not moved since `b15e8c45`: nothing to merge). Build `--wfail`: the
      default targets (889 jobs) and `ideil ideil-gui ideil-test ideil-gui-test ideil-engine-test ideil-fuzz
      ideil-product ideil-gui-product` (1404 jobs). In a gate place: the stub suite in four claiming shards
      1687 + 1665 + 1122 + 1375 = 5849 passed, 0 failed (181 units claimed), its timing units 74 / 0; unit
      1083 / 0, timing 7 / 0 (load 2.0-5.1); the terminal suite (`run_par.py`) 326 tests OK, 5 skipped (load
      1.7-2.9), new crash reports during it: 2 `ideil-engine-rt`, 4 `lean`, no `ideil`, no `Python`;
      `gui-smoke.sh` 92 / 0 (step 1). Static: style, brand (after one allow-list row for a recorded agent
      label in the time tables), purity, layer, local headers, walk-check, gui-flow-check and its self-test,
      trust-suites, toolchain-suites PASS; `proofs-check.sh` PASS (152 theorems in 33 modules, 0 faults).
      Documentation: docs-coverage (after the guide's line and the coverage row for the new FEATURES row),
      feature-coverage, api-coverage PASS; `docs-build.sh` PASS (514 pages, 165M, load 1.4-7.2), in the
      gate place.

Decision file: `docs/decisions/WP7-CL2-close.md`. Bug rows: `docs/qa/BUGS.md` CL2-01 to CL2-03.

## Tests and what each would catch

- `gui-flow-check.py` pinned-line rule (self-test: a pinned cursor line after an `expect file ~` of an
  `Ideil/` file, a pinned `ideil:source/IdeilGui/…:40` link, a served page, a runner source; and a clean
  flow with `@LINE@`): a flow, page or runner that pins a line of IDEiL's own source.
- `tests/gui/t1b.sh ownsrc`: the link and the cursor no longer at the declaration after the file changes.
- `test_spawn_attrs.py`: an aborting worker reaching a terminal's reporter; now with a control that is no
  app (no dialog) and is answered (no report).
- `test_crash.test_embedded_stack_overflow_recovers`, `test_unsaved_work.test_crash_handler_replaces_the_
  copy_whole` with `quiet_crash=True`: their crash leaving a system report again.
- `LeanTests/EngineItemSwitch.lean` (3 checks): the left tab's `✓` in the first frame after a switch to a
  tab without an engine, or to a Lean file without a worker.

## Docs to write

None outstanding: this package wrote its own documentation (the testing and shell chapters, the guide's
engine status section, `docs/QA-GUI.md`, `docs/AGENT-RULES.md`, FEATURES and coverage rows) and FX-END's
list. Outside this package's scope and left for round 8: the research probes' style violations under
`docs/research/round7/c/probe/`.
