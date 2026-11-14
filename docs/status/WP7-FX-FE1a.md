# WP7-FX-FE1a: processes and test tools (fixes from RV-FE1 and QA-FE1)

Branch `wt-fx-fe1a`, worktree `/Users/eric/Github/IDEIL-wt-fx-fe1a`. Decision file:
`docs/decisions/WP7-FX-FE1a-build-group.md`. Bug rows: `docs/qa/BUGS.md`, block FX-FE1a.

## Steps

| # | Item | State |
|---|---|---|
| 1 | AB1: children get only 0-2, every signal at its default, none blocked; the saved stderr and the pty slave close-on-exec | done |
| 2 | QA10-QAFE1-05: a build in its own process group that ends with the editor | done |
| 3 | AB9: one clean-up for a failed spawn | done |
| 4 | AB12: a NaN scroll offset | done |
| 5 | AB8: settled by QA's runs; the decision file's sentence corrected | done |
| 6 | AB4, AB5, AB6, AB7, BG_NICE | done |
| 7 | AB11, AB10 | done |
| 8 | main merged (`30685fd1`), rebuilt, own tests and static checks again | done |

## Reproduced before the fix

- AB1: read in `c/ideil_spawn.c` (no `POSIX_SPAWN_CLOEXEC_DEFAULT`), and QA's lsof listings
  (`/tmp/ideil-qa/QA-FE1/a-descriptors/`: the worker, `lake` and `lean` of a hidden GUI hold fds 8,
  9, 11, 12 of the GUI's Metal files). The new checks were written against that state; per the
  round's rule the parent was not built again.
- QA10-QAFE1-05: the orphaned-group mechanism was tried first in isolation (a parent that is killed
  with SIGKILL, a stopped placeholder and a shell with three `sleep`s in its group: the group was
  gone at once); the control without the stopped placeholder kept the shell and its sleeps running
  to their end (33 s).
- AB9, AB4, AB6, AB7, AB10, AB11: by reading; each test below plants the case.
- AB12: by reading; on arm64 the conversion of NaN gives 0, so no run can show the difference.

## What each new test catches

- `LeanTests/SpawnHygiene.lean` (unit suite, unit `SpawnHygiene.run`, 8 checks; the suite runs
  itself as a probe through `/bin/sh`):
  - "a descriptor without close-on-exec stays out of the child": a child inheriting the probe's
    descriptor 9 (opened by the shell without close-on-exec), as the worker inherited the
    terminal and the Metal files.
  - ".inherit hands the parent's own 0, 1 and 2 to the child": a stream handed on as itself lost
    under the close-on-exec default.
  - "a failed pipe with 3 / 5 free descriptors leaks none": AB9 (the second, the third pipe fails
    under `ulimit -n 64`).
  - "ownGroup: … share a group", "SIGKILL of the parent ends the whole group within 1 s": a build
    tree that outlives a killed parent (QA10-QAFE1-05).
  - "an exited / a killed child's placeholder is gone": a placeholder left behind.
- `tests/pty/test_child_fds.py` (2 tests): the terminal UI's worker holding the UI's terminal or a
  descriptor the UI was started with (fails on the unfixed code: fd 9 = the terminal); a build's
  grandchild holding them; SIGKILL of the UI during a build leaving the build's group alive.
- gui-smoke flow `child_fds` (`tests/gui/child_fds_check.sh`, `tests/gui/child_fds_flow.txt`):
  the hidden GUI's worker or a build's grandchild holding a file the GUI holds without
  close-on-exec, or any Metal file (QA's fds 8, 9); SIGKILL of the GUI leaving the build's group.
- `LeanTests/Wheel.lean` "wheelHund: …": the model of the C side's size (NaN 0, rounding, the cap);
  the C side itself cannot be seen to differ on arm64.
- `tests/parity/vscode/test_drive.mjs` (12 checks, no VS Code launch): the fence letting an
  outbound connection through (TEST-NET-1, refused at once with EPERM; loopback allowed); a scratch
  or output folder inside the home, also through a link; `isolate.sh` accepting such a
  `VSCODE_SCRATCH`; `endTree` killing a process that runs the copy's program but was not started by
  the session (AB4: the old prefix kill did).
- `tests/parity/ideil/test_qa2_pid.sh` (two new cases): a launch whose pid runs another program by
  the first check or only by the last one being signalled (AB6).
- `tests/parity/ideil/test_burners.sh`: burners left after SIGKILL of the runner (AB7), or not
  ending when their time is up.
- `parity.py --selftest` (new plants): M1 text x passing on a side bar that changed at the second
  sample, or on a track of three samples (AB11); M3 without keystroke rows, or a 30 ms keystroke
  p95 not missing its target (AB10).
- `ideil-engine-test --spawn-class` (new flag): run as a zsh background job (nice 5) it now fails
  one check with the reason instead of reading offset priorities; before, the active-worker check
  failed with readings 31-32 and the bounds of the other checks passed on shifted numbers.

## Measurements

- M3 on IDEiL after the change (one run of the feel runner's `type` and `taps-long`, under the
  timing lock it takes itself, load 3.6 to 5.9): keystroke to swap p95 8.85 ms, median 6.51 ms
  (n 42); taps p95 8.13 ms, median 5.37 ms (n 58). VS Code: 10.9 / 5.3 ms. Both report rows.
- The burners' check period (100,000 loop turns) took 0.64 s on this machine at load about 5.

## AB8: settled, nothing to fix

QA-FE1 measured the return of a parked worker to the active priority (from the press to every
thread of the newly shown worker at 37): 86, 123, 142, 193, 215 ms and 103, 129, 179, 182, 241 ms
beside 32 default-class burners (load 28-52), 79, 137, 147, 148, 180 ms without (load 26-44). The
100 ms loop thread is not starved at the parked priority. `docs/decisions/WP7-FE7-qos.md` no longer
says the signal acts at once; it gives these figures.

## BG_NICE: which recorded figures may have been taken at nice 5

- zsh's `BG_NICE` starts every `&` job at nice 5. Measured here: the active worker's threads then
  read 31-32 instead of 33 or more, a default-class process still 31, a utility-clamped one 20.
  The shift differs per class, so the spawn-class checks refuse a raised level and `parity.sh` does
  not measure M10 at one (`m10/refused.txt`; `meta.json` has `nice`).
- FE7's M10 table (`docs/decisions/WP7-FE7-qos.md`, 2026-11-12 21:41-21:54, load 61-117) and FE7's
  SpawnClass runs: their records do not say how they were started. The M10 table compares the
  branch with the parent interleaved in the same conditions, so a common nice level would not
  favour either, but it would shrink the gap between the worker's class and the burners' (37 read
  as 32 against 31), so the branch's 0.78-0.84 may understate the effect. The end-of-round batch
  re-measures M10 on a quiet machine anyway.
- IDEiL's parity runs under `docs/qa/round8/parity/ideil/` and `docs/qa/round8/*/parity/`: their
  `meta.json` has no nice field (it was added here), so it cannot be told from the record. M10 does
  not read priorities; its burners and the engine inherit the runner's level, so a niced runner
  biases M10 through the per-class shift above, not through the readings.

## Not verified

- The VS Code copy was not launched (the brief says not to): the fence's new network rule, the
  path checks and `endTree` are tested on stand-ins only. Whether the copy needs any non-loopback
  connection to start (it should not: updates, telemetry and extension fetches are off) is for the
  next VS Code session to show; DNS lookups go through mDNSResponder, outside the fence.
- The NaN case on hardware where the conversion is not 0.
- The orphaned-group rule on a real Lake build of Mathlib-size: tested with the fake toolchain's
  `lake` (a shell) and its python3 grandchild in both UIs, and with `sh` and `sleep` in the unit
  suite.

## Docs to write

- Architecture, Runtime layer (`manual/Manual/Architecture/`, the chapter on `Ideil.Rt.IO`): a
  spawned child gets only the descriptors 0, 1 and 2 that `SpawnArgs` names (close-on-exec by
  default, `Stdio.inherit` handed on as itself), every signal at its default action and none
  blocked; `SpawnArgs.ownGroup` (used by `Build.startWith` and the resident blueprint session)
  runs the child in a process group led by a stopped `/bin/sleep` placeholder (`Child.guard?`), which
  the system ends with SIGHUP and SIGCONT when the editor ends in any way (the orphaned-group rule);
  the placeholder is killed when the child is reaped; `spawn` closes every descriptor it opened
  when any step fails.
- Architecture, the GUI's input chapter: `IdeilGui.Mouse.wheelHund` is the model of
  `c/ideil_gui_mbtn.c`'s `hund`; a NaN offset is no step.
- User guide, Build (terminal and GUI): quitting or killing IDEiL ends a running build (lake and its
  lean processes) at once; nothing it was writing is finished afterwards.
- `docs/QA-GUI.md` / the VS Code harness notes: the copy's fence also refuses outbound connections
  except to loopback; the scratch folder (`VSCODE_SCRATCH`, now kept when set) and `--out` are
  refused inside the account's home, which is read from the account database; the harness ends
  only processes its session started; crash reports of the copy cannot be fenced and fail the
  session through the guard.
- Parity documentation (`docs/qa/round8/parity/ideil/README.md` and the plan's M-table): M3's rows
  are now the keystroke scenario `type` (40 keys 60 ms apart, step start to swap), with the taps as
  second rows; M1 text x needs at least five samples before the side bar changes and a side bar
  that changes only at 220 points; M10 is refused at a raised nice level; `parity.sh --burners N
  SECS` exists for the burners' test.
- Test docs (`docs/AGENT-RULES.md` or the testing chapter): `ideil-engine-test --spawn-class`; the
  spawn-class checks fail at a raised nice level (a zsh background job) with the reason; the new
  gui-smoke flow `child_fds`.
- FEATURES rows: none (no user-visible feature); the build-ends-with-the-editor behaviour could be a
  row "a build ends with the editor" covered by `tests/pty/test_child_fds.py` and flow `child_fds`.
- No manual text names anything this package removed or renamed; no screenshot changed.
