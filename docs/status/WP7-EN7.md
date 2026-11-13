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
