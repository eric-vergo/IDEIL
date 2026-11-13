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
- [x] Engine suite three times in a row with async on: 308/308 each; 10x determinism probe on four
      fixtures (`--diags`, `--decl-status`, `--symbols`): one output each. `qa.sh`: unit, stub, pty,
      engine-unit green (purity/api fixed by regenerating).
- [x] Profile: the worker's CPU equals `lean` with the server's options; IDEiL adds the Lake lookup
      (`setup-file` 1.9 s vs `lake env` 1.0 s); server-mode elaboration costs about 20 % on Wiener.
      Baseline binary for 'before': worktree `IDEIL-wt-en5-base` at `ae46c73d` (remove when done).
- [x] Campaign 1 (lost with /tmp in the power cut; medians kept in the decision file).
- [x] Campaign 2 after the reboot (large files done; small files and rok not re-measured, load 60-90): outputs in `.lake/en5-campaign/` (survives /tmp), copies
      `/tmp/en5-pnt`, `/tmp/en5-rok`; driver `/private/tmp/claude-501/en5/campaign.sh`.
- [ ] GUI hidden-instance check, typing latency, idle CPU: not done (load 60-90 after the reboot); left
      to the end-of-round batch. Worker memory from the CLI runs is in the decision file.
- [x] Docs: decision file, manual (Environment, Engine chapter), PURITY row, WP-02 note.
- [x] Main merged (`bfbf3a99`), build --wfail and test executables green after the power cut.
- [x] Main `84f44692` merged; build --wfail green; engine suite 308/308 after the merge.
- [ ] `qa.sh --quick` at load 80-90: QA FAIL only on load: unit (two UI timing checks), engine-unit
      and pty (120 s / 900 s caps). Unbounded reruns: engine-unit 354/354 (282 s), pty 245 OK (1451 s).
- [x] Baseline worktree and /tmp copies removed.
