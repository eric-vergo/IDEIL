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

- [ ] 1. Product change
- [ ] 2. Harness isolation
- [ ] 3. Tests (and the parent run)
- [ ] 4. Docs
- [ ] 5. Gate (`qa.sh --quick`), main merged
