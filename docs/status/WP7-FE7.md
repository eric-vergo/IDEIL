# WP7-FE7 status: QoS classes and worker spawn attributes

Branch `wt-fe7` in `../IDEIL-wt-fe7`, from `e5c2be6d`. Model: Opus. Parent binaries for the
"fails on the parent" runs: `/tmp/fe7-parent/{ideil,ideil-engine}` (built at `e5c2be6d`).

## Plan

1. Spawn attributes in a new `c/ideil_spawn.c` (spawn moved out of `c/ideil_sys.c`): a utility /
   background clamp per child (`SpawnArgs.qos`), and crash / resource / guard exception ports
   reset when a foreign task-level `EXC_CRASH` handler is inherited (VS Code's Crashpad).
2. Thread classes (`c/ideil_qos.c`, `Ideil/Rt/Qos.lean`): the UI thread user-interactive; the
   worker's threads at user-initiated's priority (precedence offset, re-applied every 100 ms so
   the runtime's later threads follow); parked at utility's priority by SIGUSR1, active again by
   SIGUSR2 (`Engine.setParked`, supervised only); builds clamped at utility (`Build.buildQos`).
3. Tests failing on the parent: crash ports (a stand-in crash handler), classes by `ps -M`.
4. M10 before / after with the research's probe (supervised `--goals` on a Mathlib-importing file,
   24 default-QoS burners, five runs, median), under the timing lock.
5. Docs: decision file, architecture, PURITY, FEATURES, BUGS, API pages; `qa.sh --quick`; main
   merged.

## Steps

- [x] 1–2. Implementation (`c3ea502e`, `42c622c0`, `8b433e49`, `c19a14de`); the worker's main
      thread is left out of the sweep (a joining thread lends its priority), the parked reader
      stays at 31
- [x] 3. Tests: `LeanTests/SpawnClass.lean` (engine suite) passes on the branch; on `e5c2be6d`
      (throw-away worktree, parent-compatible copy) "a blueprint build runs at utility" (`[31]`) and
      "an active worker runs above the default class" (all 31) fail. `tests/pty/test_spawn_attrs.py`
      passes on the branch and fails with the parent's `ideil-engine` (two dumps: control and worker)
- [x] 4. M10 under the timing lock, 21:41–21:54, load 61–117 (decision file): branch 0.78–0.84 ×
      the parent's time in the same conditions; the ratio itself not readable on this machine
- [x] 5a. Docs (`42d30233`): decision file, PURITY rows + chapter, FEATURES, BUGS, architecture,
      API pages, docs coverage rows
- [x] 5b. `qa.sh --quick` (1982 s, load 60–100): FAIL on load-sensitive stages only — unit (the
      50k first-frame timing), gui-test-home, engine-unit (120 s timeout), pty (900 s timeout) —
      and docs (two coverage rows, fixed); each re-run alone passed: unit 1073/0, gui-test-home
      clean, engine-unit 363/0 (275 s), pty 246 OK (2056 s), docs-coverage PASS
- [x] 6. Main (`9bc7c18c`) merged in `e44cb11e` (only ledgers overlapped); `lake build --wfail` and
      every test executable built; engine-unit 363/0, `test_spawn_attrs.py` OK, purity, style PASS

Not run (end-of-round batch): `accept.sh`, the golden suite, GUI flows, M10 on a quiet machine.
