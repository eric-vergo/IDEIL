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

- [x] 1–2. Implementation (`c3ea502e`); `lake build --wfail ideil ideil-engine ideil-gui` OK
- [ ] 3. Tests
- [ ] 4. M10
- [ ] 5. Docs, gates, merge
