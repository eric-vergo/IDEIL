# WP7-EN7 status: worker memory and CPU within reach of `lean`; Lake's plugin libraries

Branch `wt-en7` in `/Users/eric/Github/IDEIL-wt-en7` (from `378e6eaa`). Model: Opus. Test copies
`/tmp/pnt7-en7`, `/tmp/rok5-en7` (APFS copies; delete when done). Spec: `docs/PLAN-7.md` §3.3 EN7,
the task brief (owner's decision 55; QA10-EN5b-02).

## Plan

1. `scripts/elab-parity.sh`: the server-options run is the `--gate` baseline; plain `lean` a
   second column; decision file, Engine chapter, parity table (M11).
2. The worker's system time (`sample` on the worker; the QoS loop, the watchdog, the reporter).
3. Plugins: the worker loads the libraries `setup-file` lists under `plugins`, as Lean's server.
4. Memory against `lean` in server mode; the decision file `WP7-EN7-worker-memory.md`.
5. Measurements under the timing lock; docs; gate; main merged.

## Steps

- [x] 0. Worktree, symlinks, build directories cloned; `/tmp/rok5-en7` copied.
- [x] 1. Lake's `options` (the lakefile's `leanOptions`) were never applied by IDEiL's engines
      (Wiener: 2 `sorry` warnings VS Code does not show, pnt7 sets `warn.sorry = false`); now parsed
      (`SetupResult.options`), carried (`--options`), applied as the server does (`elabOpts`).
- [x] 2. Plugins: the static worker cannot load them (dlopen of `libLake_shared.dylib` fails on
      `@rpath/libleanshared.dylib`; the whole file then fails with a header error). The import gets them
      only when the process links `libleanshared.dylib` (`Embedded/Plugins.lean`, Mach-O check). A
      prototype worker linked against the shared runtime (`/tmp/en7-scratch/dyn/ideil-engine`, same
      objects) loads all 14 on a blueprint chapter: PartialSums chapter 6-8 s with, 22-29 s user without.
- [x] 3. System time: not the worker (idle worker 0.02 s CPU / 30 s; the QoS loop negligible). The spikes
      are kernel contention in file-metadata calls under other processes' file activity (reproduced
      with an APFS clone running beside: setup-file 22-37 s sys); Lake's lookup is the most exposed
      (`setup-file` up to 42 s sys at 24 threads). The lookup's Lake runs now use 4 threads.
- [x] 4. Tests `LeanTests/LakeServerSetup.lean` (`ideil-engine-test --lake-setup`, 18/0); on the parent
      (`IDEIL-wt-en7-base` at 378e6eaa, parent-compatible copy): options and threads checks FAIL.
- [x] 5. `scripts/elab-parity.sh`: leansrv (server options + project options) is the baseline and the
      gate's; plain lean the second column; RSS in the gate; `parity.py` reads `ratio-plain`.
- [ ] 6. Large-file gate run (wall, RSS) under the lock; memory decision file; docs; quick gate; merge.

Scratch: `/tmp/en7-scratch/` (helpers, prototype, logs), `/tmp/pnt7-en7`, `/tmp/rok5-en7`, worktree
`/Users/eric/Github/IDEIL-wt-en7-base` (parent commit; remove at the end).
