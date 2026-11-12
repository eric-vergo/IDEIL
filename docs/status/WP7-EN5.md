# WP7-EN5 status: elaboration parity with plain `lean`

Branch `wt-en5` in `/Users/eric/Github/IDEIL-wt-en5` (from `ae46c73d`). Test copy `/tmp/en5-pnt`
(APFS copy of `/tmp/pnt7`; delete when done). Decision file `docs/decisions/WP7-EN5-elab-parity.md`.

## Steps

- [x] Worktree, symlinks, build directories cloned.
- [x] Baseline probes (exploratory, outside the lock): Wiener lean 8.4-9.2 s; lean with the server's
      options (`-Dinternal.cmdlineSnapshots=false -DElab.inServer=true`) 10.0-10.7 s; engine with
      `IDEIL_ELAB_ASYNC=1` 11.6-13.9 s. ZetaConj: lean 2.7 s (1.0 s of it `lake env`), engine 4.8 s
      (2.1 s of it the search path: two Lake runs in series).
- [x] `Elab.async` on by default (`IDEIL_ELAB_ASYNC=0` turns it off). Engine suite: one difference,
      the toolchain's `Try this: _m` for an unused variable now reaches code actions too; listed
      once under IDEiL's title (`sameAsUnusedFix`), expected files unchanged.
- [x] `scripts/elab-parity.sh` (timing lock per file, interleaved runs, medians, spread, diagnostics).
- [ ] Engine suite repeated (determinism), stub, unit, pty suites with async on.
- [ ] Profile the remaining gap (sample, rusage); remove what IDEiL adds.
- [ ] Locked measurement campaign (before/after), small projects (`/tmp/rok5`).
- [ ] GUI hidden-instance check, typing latency, idle CPU, worker memory.
- [ ] Docs: decision file, manual (Environment, Engine chapter), FEATURES/PURITY rows.
- [ ] Merge main, `bash scripts/accept.sh`.
