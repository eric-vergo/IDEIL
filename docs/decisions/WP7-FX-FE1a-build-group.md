# WP7-FX-FE1a: a build ends with the editor; what children inherit

## Context

An editor killed with SIGKILL left its build running (QA10-QAFE1-05): `lake` and its `lean`
processes were reparented to launchd, ran to their end and wrote their outputs into the project.
The engine workers already end within a fraction of a second, because they read their standard
input and see its end when the editor's pipe closes. `lake` reads nothing (its standard input is
`/dev/null`), and macOS has no "end me with my parent" attribute (Linux's `PR_SET_PDEATHSIG`).
Whatever ends the build must therefore run outside the editor, or be the kernel itself.

Separately, every child inherited each descriptor of the editor that was not close-on-exec
(RV-FE1 AB1).

## Decision

### A build's process group, ended by the kernel's orphaned-group rule

`SpawnArgs.ownGroup` (used by `Build.startWith` and the resident blueprint session) starts a
placeholder first: `/bin/sleep 86400` in a new process group, immediately stopped with SIGSTOP.
The build is then spawned into that group (`POSIX_SPAWN_SETPGROUP`). While the editor lives, the
group has members whose parent (the editor) is in the same session but another group, so it is not
orphaned. When the editor ends, however it ends, its children are reparented to launchd, which is
in another session: the group becomes orphaned while it holds a stopped member, and POSIX requires
the kernel to send SIGHUP and SIGCONT to every member. `lake`, `lean`, the shell of a stand-in and
the placeholder all take SIGHUP's default action. When the build is reaped normally, the
placeholder is killed and reaped with it (`Child.wait`, `Child.tryWait`).

Checked in the unit suite and in both UIs: no process of the group is left 1 s after SIGKILL of
the parent (polled every 20 ms).

Alternatives:

- **A supervisor between the editor and `lake`** (the re-checker's suggestion: a small process that
  holds a pipe from the editor and ends the group when the pipe closes, as the workers do). It
  needs an executable to run: a new C program (a new target in the lakefile and in the bundle,
  both hot files this round), a mode of `ideil-engine` or `ideil-engine-rt` (an extra process of
  that name per build, which the suites count as workers), or a fork of the editor itself (an extra
  process with the editor's name and arguments, which `scripts/mac-drive.sh` would pick as the
  newest IDEiL). It also stands between the editor and `lake`, so `Run.cancel`'s SIGSTOP and its
  tree listing would act on the supervisor instead, changing what Cancel does. And it reacts only
  after reading the pipe's end, then needs its own SIGTERM-then-SIGKILL timing.
- **A kqueue `NOTE_EXIT` watcher on the editor's pid** in such a helper: the same need for an
  executable, and a pid can be reused.
- **The orphaned-group rule** (taken): no new executable or C file, `lake` stays the editor's
  direct child (Cancel is unchanged), the kernel acts at the editor's exit, and the placeholder,
  which leads the group, keeps the group's number from being reused while the build runs. Its
  limits: a build process that ignores or catches SIGHUP survives (Lake and Lean do neither), and a
  process that leaves the group (`setsid`) is not covered. The placeholder is a stopped `sleep`
  visible in `ps`.

Spawns other than builds keep the editor's group: git, the generators and the setup calls are
short, and a per-spawn placeholder would double their spawn cost.

### Only 0, 1 and 2 reach a child

`POSIX_SPAWN_CLOEXEC_DEFAULT` closes every descriptor at exec except the file actions' targets;
a stream handed on as itself (`Stdio.inherit`, descriptor `i` onto `i`) is kept with
`posix_spawn_file_actions_addinherit_np`, since `dup2(i, i)` neither clears close-on-exec nor
counts as a file action. Every signal starts at its default action and none is blocked, as the pty
child already did. This also closes the windows between `pipe`/`socket`/`accept` and their
`fcntl(FD_CLOEXEC)` for spawned children; Darwin offers no atomic form of those three calls
(`pipe2`, `accept4`, `SOCK_CLOEXEC`), and the forked pty child closes everything above 2 itself.
The two descriptors that have an atomic form are now created close-on-exec: the terminal UI's copy
of its stderr (`F_DUPFD_CLOEXEC`) and the pty slave (`O_CLOEXEC`).

### Priority readings and a raised nice level

zsh's `BG_NICE` starts every background job at nice 5. Measured here: at nice 5 the threads of an
active (user-initiated) worker read 31 to 32 instead of 33 or more, while a default-class process
still reads 31 (also at nice 10). The shift
differs per class, so no offset corrects a reading. The spawn-class checks
(`LeanTests.SpawnClass`) therefore first check that they run at nice 0 and, when not, fail that
one check with the reason instead of reading priorities; `scripts/parity.sh` records its nice
level in `meta.json` and does not measure M10 at a raised level (`m10/refused.txt`, shown in the
M10 row's note). A process cannot lower its own nice level without privileges, so "independent of
how it was started" is reached by refusing, not by correcting.

## Defaults taken, pending the owner's review

None that the user sees: no setting, message or key changed.
