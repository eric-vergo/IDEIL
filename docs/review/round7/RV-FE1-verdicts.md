# RV-FE1 batch 1: verifier's verdicts

Reviewed code: main at `c838533c`. Runs: `/Users/eric/Github/IDEIL-wt-qa` at `f5a895b5`; the files
that matter (`c/ideil_spawn.c`, `c/ideil_term.c`, `c/ideil_sys.c`, `c/ideil_pty.c`, `c/ideil_net.c`,
`Ideil/Rt/`, `Ideil/Engine/Supervised.lean`) are identical between the two (`git diff c838533c
f5a895b5` touches only `c/ideil_gui_imgmem.c` and `c/ideil_gui_px.c`). Scratch:
`/tmp/rev-rv-fe1-verify/` (probe `probe.py`, output `probe.out`). Scratch HOME from the harness
(`home_isolate.isolate()`: ELAN_HOME kept, toolchain pinned); nothing downloaded; every process the
probe started was stopped (cleanup check: no leftovers).

## AB1: CONFIRMED (P3, fix small)

Children spawned through `ideil_sys_spawn` inherit every descriptor of IDEiL's that is not
close-on-exec, and the terminal UI holds one for its whole session.

Evidence:

- Read (`c838533c:c/ideil_spawn.c:52-57`): the file actions are three `adddup2` (onto 0, 1, 2) and
  an optional `addchdir_np`; `child_attrs` sets only the QoS clamp and the exception ports; no
  `posix_spawnattr_setflags` call, so no `POSIX_SPAWN_CLOEXEC_DEFAULT`. Nothing serialises spawns
  against descriptor creation (no lock in `Ideil/Rt/`), and spawns run on many task threads
  (`Ideil/UI/App/Jobs.lean`, `Project/Setup.lean`, `Project/Git.lean`, `Project/Build.lean`, the
  site server's accept loop in `Project/Serve.lean`), while the pty spawn runs on the UI loop.
- Ran (my own probe, not the reviewer's): the terminal UI under the pty harness on a scratch
  `.lean` file with `IDEIL_ENGINE=supervised`. `lsof +fg`: the TUI (pid 57527) holds
  `9u CHR R,W,0x10000;SH /dev/ttys000` (the harness's terminal, no `CX` flag), and its worker
  `ideil-engine-rt` (pid 57563) holds the same `9u ... /dev/ttys000`. The worker's 0-2 are its
  pipes; its 3-6 (kqueue, a runtime pipe, `/`) are its own, with pipe identities other than the
  TUI's, so the TUI's close-on-exec descriptors did not leak. Fd 9 is `g_err =
  dup(STDERR_FILENO)` (`c/ideil_term.c:84`), the only plain `dup` in `c/`.
- Read, the windows the finding names, all at the cited lines: `ideil_sys_pipe` (`pipe` then two
  `fcntl`, `c/ideil_sys.c:69-70`), `ideil_net_listen` (`socket` ... `fcntl`, `c/ideil_net.c:26-30`),
  `ideil_net_accept` (`accept` ... `F_SETFD`, `:46-53`), and the pty slave, opened without
  `O_CLOEXEC` (`c/ideil_pty.c:31`) and closed in the parent only after `fork()` (`:48`); that window
  includes the fork of the whole editor process, so it is longer than the others.
- Read, the consequences: `Rt.IO.run` waits for the child, then `IO.wait` on `drainTask`, which
  reads to EOF with no time limit. A pipe write end held by a long-lived child (worker, resident
  blueprint session) therefore blocks `run` until that child exits. The terminal panel ends a tab
  only when `readAvailable` returns `none` (`Ideil/UI/App/Terminal.lean`, `drainTerminal`), and the
  master reports that only once the last slave descriptor is closed (`Ideil/Rt/Pty.lean:124`). So a
  slave taken by the worker keeps the tab open after its shell exits.
- Not run (needs a GUI run): the GUI's Metal shader-cache descriptors reaching posix_spawn
  children. It is consistent by reading: QA6-118 saw them in the terminal's zsh before the pty fix,
  so they were not close-on-exec. Settled by a hidden GUI instance (`IDEIL_GUI_BACKGROUND=1`) on a
  scratch file and `lsof +fg -p <its ideil-engine-rt>`.
- Not reproduced: the races themselves (hung `run`, a stuck terminal tab, a held listening port).
  They need a spawn on another thread inside a window of microseconds (pipe, sockets) or of the pty
  open; for a visible effect the child that takes the descriptor must be long-lived. Settled by a
  stress run of concurrent `Rt.IO.run` calls beside a loop that spawns a long-lived child, checking
  with lsof for foreign pipe ends in it, or by a test-only delay between `pipe` and `fcntl`.

What does not refute it: nothing on the path closes inherited descriptors for posix_spawn children.
QA6-118's fix is the close loop in the forked pty child only (`c/ideil_pty.c:39`). The pipe window
is recorded, but only as an open issue of an earlier package (`docs/status/WP-09.md` §6,
`docs/decisions/WP-09-external-io.md` "Close-on-exec on macOS"). That record assumed only "delayed
EOF for a build pump", not a long-lived holder, and it is neither a BUGS row nor an FE7 record. No
decision makes inheritance intended; the QA6-118 check's name ("pty child inherits only 0-2")
states the opposite intent. Not an FE7 regression: before FE7, `c/ideil_sys.c` called
`posix_spawnp` with no attributes at all (`c3ea502e^`). FE7's rewrite of this function is the
natural place for the fix.

Severity P3, not P2. The confirmed part (the user's terminal held by the worker and its
descendants) has no visible effect in normal use and crosses no boundary: the children run as the
same user in the same session and can open `/dev/tty` themselves. The effects that would matter
(a hang of `run`, a tab that does not close) would be P1/P2-class if hit, but they need the race
and none was reproduced. The signal part of the direction is hygiene, not a shown defect: IDEiL's
code ignores no signal (no `SIG_IGN` in `c/`, `Ideil/`, `IdeilGui/`), and the probe showed
`BLOCKED 0` for the TUI and the worker.

Fix (narrowest accepted):

- In `child_attrs` (Apple branch) set `POSIX_SPAWN_CLOEXEC_DEFAULT`, keeping a stream passed as
  itself (`.inherit`, f_i == i) open with `posix_spawn_file_actions_addinherit_np`.
- Create `g_err` with `fcntl(STDERR_FILENO, F_DUPFD_CLOEXEC, 0)`.
- Open the pty slave with `O_CLOEXEC`.

Test: a pty-suite check that the TUI's worker holds, by `lsof`, nothing beyond 0-2 and descriptors
it opened itself, in particular nothing naming the TUI's terminal. It fails today: fd 9 =
`/dev/ttys000`. Also a spawn check with an `.inherit` stream. The existing
`"pty child inherits only 0-2 (QA6-118)"` check cannot serve: its probe files come from
`Fd.openRead`, which is `O_CLOEXEC` (`c/ideil_sys.c:32`, since WP-09), so `execve` closes them
with or without any fix; and it covers only the pty path. A new unit check must make its probe
descriptor without close-on-exec.
