# WP7-TR5 status: tests independent of `elan default`

Branch `wt-tr5` in `../IDEIL-wt-tr5`, from `e048fb13`. Model: Opus.

## Plan

1. One central place fixes the toolchain a suite runs under: `scripts/env.sh` (sourced by
   `scripts/home-isolate.sh`, so every suite gets it) reads the checkout's `lean-toolchain` and puts that
   toolchain's own `bin` (in `$ELAN_HOME/toolchains/`) first on PATH, without asking elan; its Python twin in
   `scripts/home_isolate.py`. A helper names the directory of another toolchain, or none when it is not
   installed (a test then skips with the reason).
2. Sweep: every bare `lean`, `lake`, `elan` in the suites goes through that set-up or by full path;
   `elan toolchain list` replaced by the directory check; `lean --print-prefix` lookups replaced.
3. `scripts/toolchain-suites-check.py` (qa stage `toolchain-suites`, beside `trust-suites`) with a self-test:
   bare calls outside the set-up, bare `elan`, fixtures without a `lean-toolchain`, scripts that write a lakefile
   without one.
4. `scripts/elan-default-check.sh`: a scratch `ELAN_HOME` whose default is 4.36.0-rc2 and whose toolchains are
   links to the installed ones (read-only folder); runs `qa.sh --quick` and the engine suite under it; fails when
   anything under the real `ELAN_HOME` changed. `accept.sh` row `elan-default` (not run: end batch).
5. Docs (decision file, QA-GUI, PURITY + chapter, BUGS rows), quick gate, main merged.

## Steps

- [x] 1. Central toolchain set-up (`env.sh` reads the checkout's file; works sourced from zsh too)
- [x] 2. Sweep (engine run.sh, gui-smoke, gui-drive, golden, v3-shots, gui-regress, qa2_run, t1b, fuzz-long,
      feel-baseline, three pty tests, layer_check.py, style-check.py; run_par's duplicate pin removed)
- [x] 3. Check + qa stage: on `e048fb13` 18 findings, on the branch PASS; self-test PASS
- [x] 4. elan-default-check.sh + accept row (`--probe` PASS; FAIL on the parent's env.sh)
- [x] 4b. The proof run: `elan-default: PASS (default leanprover/lean4:v4.36.0-rc2 in a scratch ELAN_HOME;
      qa=ok engine=ok; nothing changed under ~/.elan)`: qa --quick 154 s (pty 254 tests OK, 8 skipped), engine 308
      passed 0 failed, the 4.34.1 `oldtc` lane ran through its link (load 15-30)
- [x] 5a. Docs: decision file, QA-GUI, Testing chapter, PURITY + chapter, BUGS QA10-TR501
- [x] 5b. Quick gate before the merge: QA PASS (quick, 820 s; engine-unit ok on its retry; load 15-55)
- [x] 5c. Main (`2ed307db`) merged without conflicts (it touched none of this package's files); rebuilt with
      `--wfail` and the test executables; toolchain-suites (self-test and check), trust-suites, `elan-default-check.sh
      --probe`, purity, api-coverage: PASS

Not run (end-of-round batch): `accept.sh` (its new `elan-default` row included); the golden suite, `gui-smoke.sh`,
`gui-regress.sh`, `mac-smoke.sh` (they now take their toolchain from the set-up)
