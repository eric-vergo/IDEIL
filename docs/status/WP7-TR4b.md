# WP7-TR4b status: recovery copies also when there is no settings folder

Branch `wt-tr4b` in `../IDEIL-wt-tr4b`, from `797f579b`. Model: Opus. Specification: the task brief
(no PLAN-7 block); owner's decision 2026-11-12: with no settings folder (`IDEIL_HOME=off`, no `HOME`)
the copies go to the per-user temporary folder.

## Plan

1. `Ideil.Project.Recovery`: with no settings folder the recovery directory is
   `<per-user temp folder>/ideil-recover` (`$TMPDIR` when it is a directory of this user nobody else can
   write, else `confstr(_CS_DARWIN_USER_TEMP_DIR)`; never the shared `/tmp`); the directory created 0700,
   checked to be this user's real directory (opened `O_NOFOLLOW`), tightened to 0700; copies through
   `Rt.IO.writePrivate`. C accessor beside the log helper in `c/ideil_errlog.c`.
2. The open message names the copy's place.
3. Test isolation: the pty harness gives launches without a settings folder a per-run `TMPDIR`
   (`<scratch home>/tmp`); `recovery_path` mirrors the product; GUI flows pass `TMPDIR` explicitly.
4. Tests: unit (`LocalHardening`), pty (`test_crash.py`: `IDEIL_HOME=off`, `HOME` unset, `TMPDIR=/tmp`,
   planted link), GUI hidden flows (`t1b.sh recover-off`, `recover-nohome`). Parent-commit run.
5. Docs: decision file, guide, architecture, FEATURES, BUGS, PURITY; gates; main merged.

## Steps

- [x] 1. Product change (`2670b68e`): `Recovery.userTempDir`, `privateDir`, `tempDir`, `dirFrom`, `inTemp`;
      `ensureDir` checks the temporary folder's directory; C `ideil_user_temp_dir` / `ideil_private_dir` in
      `c/ideil_errlog.c` (log lookup shares `temp_candidate`); open message names the copy's place
- [x] 2. Harness isolation (`33b7631a`): `harness_py.py` (`TMPDIR=<scratch home>/tmp` for launches without a
      settings folder; `recovery_path` mirrors), `gui-drive.sh` (`GUI_DRIVE_UNSET`, same TMPDIR rule)
- [x] 3. Tests (`33b7631a`, `87371b78`): `NoSettingsRecoveryTest` (6, pass), `LocalHardening.tempChecks`,
      `t1b.sh recover-off` / `recover-nohome` (pass with `recover`); parent `797f579b`: 5 of 6 pty tests and
      both GUI flows fail (no copy); TR4's pty tests, F1b scenarios pass unchanged
- [x] 4. Docs (`8d175df1`): decision file, TR4's decision paragraph, guide (Files, Settings, Environment),
      architecture (Project), FEATURES, BUGS, PURITY + chapter, API pages
- [x] 5. Coverage row (`manual/coverage.tsv`); main (`9a167c23`) merged in `d2c1d52a`, rebuilt `--wfail` with the
      test executables, own tests and `t1b.sh recover recover-off recover-nohome` pass after the merge.
      `qa.sh --quick` under load 60-95: run 1 (before the merge) QA FAIL (docs-coverage: the missing row, fixed;
      the rest timeouts and timing checks); run 2 (after the merge) QA FAIL only on `pty=FAIL(124)` (stage
      timeout: shards 4-7 did not finish in 900 s), every other stage ok; the pty suite re-run alone
      (`run_par.py`, load 57-73): 251 tests, all shards OK.
- [x] 6. Main merged again twice (TR6: `4cad318b`, conflicts in `t1b.sh` and FEATURES, both sides kept; FE7, EN5,
      FE14, FE3: `56387a6d`, a PURITY ledger conflict, both rows kept, chapter regenerated). Run 3 of
      `qa.sh --quick` (after `4cad318b`): every stage ok (unit, gui-test, pty, docs included) except `fuzz=FAIL(1)`:
      `web-location: shown "/Ð%2F" for the site path "/%c3%90%2F"`, deterministic, also alone, in code this package
      does not touch. After `56387a6d`: rebuilt `--wfail`, own tests, `t1b.sh` recover flows, gui-test, style,
      purity, docs-coverage, layer pass; the full quick gate was not repeated.
