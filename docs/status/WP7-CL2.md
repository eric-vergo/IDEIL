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
      `c/ideil_sys.c` (the header; C files are outside the rule); `LeanTests/R6D4Source.lean` and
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
- [ ] 6. The time-spent report.
- [ ] 7. `docs/NIGHT-REPORT-7.md`.
- [ ] 8. `docs/qa/round8/OWNER-LIST.md`.
- [ ] 9. `docs/HANDOFF.md`, `docs/PLAN-7.md` end sections.
- [ ] 10. Documentation checks, static checks, suites, proofs; main merged.
