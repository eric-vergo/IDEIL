# WP7-TR4 status: logs, recovery copies, input caps, C1 controls (SECURITY S-8, S-11, S-13, S-14; HARDENING H2)

Branch `wt-tr4` in `../IDEIL-wt-tr4`, from `bfbf3a99`. Model: Opus.

## Plan

1. Recovery copies under `<settings dir>/recover/` (0700 directory, 0600 files, never through a link), found
   again by a name derived from the file's canonical path; nothing written beside the user's file (S-11).
2. Stderr logs: one plain C helper opens `$TMPDIR` or the per-user temp dir (never `/tmp`), `O_NOFOLLOW`,
   0600, a regular file owned by the user (S-8); the GUI entry and the terminal tty layer use it.
3. `LineReader`: a maximum line (16 MiB, then a truncation marker, the rest of the line dropped) and a
   linear append; LSP `Content-Length` capped at 256 MiB in `readLspBody` (H2).
4. C1 controls shown as U+FFFD by `Screen.putStr` (S-14).
5. `-ffile-prefix-map` for the toolchain path in `cObj` (S-13).
6. Tests failing on `bfbf3a99`, passing on the branch; crash recovery end to end in a hidden instance.
7. Docs, ledgers, gates; main merged; `qa.sh --quick`.

## Steps

- [x] 1. Fixes (`d1c9dee8`, `839bf94e`): `Ideil.Project.Recovery` (settings folder `recover/`, FNV-1a names,
      0700 / 0600, `Rt.IO.writePrivate`; `ideil_sys.c` kind 3 and a mkdir mode, in place), `c/ideil_errlog.c`
      (both stderr logs), `LineReader` cap and linear append (`LineCut.find`), `readLspBody` `maxBody`,
      `Screen.safeChar` in `putStr` and `Ansi.renderUpdates`, `-ffile-prefix-map` in `cObj`
- [x] 2. Tests: `LeanTests/LocalHardening.lean` (`behaviour`: old APIs only; `afterFix`), pty `test_crash.py`
      (`check_signal`, `StderrLogTest`), `test_f6_signals.py`, scenarios with `$RECOVER{…}`, GUI flow
      `t1b.sh recover` (hidden instance, scratch `IDEIL_HOME`, SIGKILL, offered, restored, nothing in the project)
- [x] 3. Parent run (throw-away worktree `../IDEIL-wt-tr4-base` at `bfbf3a99`, `behaviour` copied in): every
      behaviour check fails there (1 GiB line not read in 90 s; 15 MiB line 4.1 s; 1 MiB of a 1 GiB body read;
      C1 passed through; `a.lean.ideil-recover` in the project folder; `$ELAN_HOME/toolchains/` in the binary);
      `StderrLogTest` 3 of 4 fail there (the terminal's link test passes: it already used `O_NOFOLLOW`)
- [x] 4. Docs (`dd49fb56`): SECURITY / HARDENING rows, BUGS, FEATURES, decision file
      `docs/decisions/WP7-TR4-logs-recovery-caps.md`, guide, architecture, PURITY + chapter, API pages
- [x] 5. Gates with main merged (main still `bfbf3a99`, nothing to merge): `lake build --wfail`, `ideil-test`,
      `ideil-gui-test` (3208 passed), `home-leak-check`, pty `test_crash` / `test_f6_signals` / F1b scenarios,
      `t1b.sh recover` PASS; `qa.sh --quick` → QA PASS at `3d4ce87e` (an earlier run had `engine-unit` time out
      under load and pass on its retry, and `docs` fail on missing coverage rows, fixed in `3d4ce87e`)

Not run (end-of-round batch): `accept.sh`, the golden suite, the other `t1b.sh` flows.
