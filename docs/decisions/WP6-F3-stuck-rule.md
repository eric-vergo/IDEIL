# WP6-F3: the stuck-worker rule on a saturated machine (QA9-302)

2026-11-11, F-3. The supervised engine's watchdog replaces a worker whose old elaboration did not
stop (a deleted `#eval` loop: the interpreter never checks for cancellation). X3 found that the rule
never fired while three acceptance runs shared the machine (`docs/status/WP6-X3.md`, "Flakes").

## Before

`Supervised.stuckDecide`: the worker reports the current version idle, nothing is in flight, it
used at least **80 % of a core** in each of two consecutive polls (`(cpu - c0) * 10 ≥ (now - t0) * 8`),
and the last update went out `IDEIL_WORKER_STUCK_MS` (5000) or more ago. A share of wall time: on a
loaded machine the runaway thread is scheduled for part of a core only, so every poll falls below
80 % and the rule never fires.

## After

CPU **time**, not a share of a core (`Supervised.StuckRun`, `stuckStep`, `stuckDecide`):

* every poll of an idle worker with nothing in flight that used at least 5 % of the poll's wall time
  (`WatchCfg.stuckFloorPct`) extends a run, adding the CPU time it used; any other poll (busy, a
  request in flight, below the floor, a new worker) ends the run;
* the worker is stuck when the run has two or more polls, at least 2000 ms of CPU
  (`WatchCfg.stuckCpuMs`), and the update went out `IDEIL_WORKER_STUCK_MS` ago.

Why this has no false positives when the machine is merely busy: a busy machine does not make an
idle worker use CPU. Its CPU time stays flat (measured below: 0–20 ms over 30 s), so every poll is
under the floor and the run never starts; the floor also stops slow idle overheads (a push, a GC)
from adding up over minutes. "Busy" comes from `Embedded.startRun`'s reporter, which waits for the
whole snapshot tree (asynchronous proofs included) and the interpreter hook before it reports
`done`, so legitimate elaboration is never counted. Requests (goals, the kernel checks, audits)
are in flight and end the run.

A progress-based rule (no new messages for N seconds while a request is pending) was considered:
it does not fit this case, because the stuck worker has nothing pending — it reports the new
version idle while the old elaboration's thread spins. Waiting requests already have their own
timeouts (`queryTimeout`).

No new environment variable: `stuckCpuMs` and `stuckFloorPct` are fields of `WatchCfg` with their
defaults (the pure tests set them); `IDEIL_WORKER_STUCK_MS` keeps its meaning.

## Measured (M2 Ultra, 24 cores; other agents' work running; `ideil-engine --watch`)

The lane of `tests/engine/watchdog.sh` part 2 (`infinite_loop.lean` with the `#eval`, then the file
without it, poll 1000 ms). "Saturated": 72 busy `yes` processes (3 per core), load 21.8.

| run | rule | worker CPU while stuck | replaced after the update |
|---|---|---|---|
| quiet (load 14) | before | ~260 ms per 267 ms (≈ 100 % of a core) | 5.3 s |
| saturated | before | ~300 ms per 1 s (≈ 30 %) | **never** (watched 20 s) |
| quiet (load 14) | after | ≈ 100 % | 5.7 s |
| saturated | after | ≈ 30 % | **7.0 s** |

False positives (after), worker idle after real work, watched 30–40 s:

| run | file | restarts | worker CPU while idle |
|---|---|---|---|
| quiet | `ok.lean`, then three `#eval`s over 3 M-element lists and a `decide` | 0 | 760 → 770 ms in 32 s |
| saturated | the same | 0 | 1040 → 1060 ms in 31 s |
| saturated | `/tmp/ideil-preflight-mathlib` (Mathlib import), then one more `norm_num` example | 0 | 700 → 720 ms in 41 s |

Tests: `LeanTests/Engine.lean` (`stuck: idle, 2 s of CPU over two polls …`, `QA9-302 stuck: a loop
starved to 30 % of a core is still found`, `QA9-302 stuck: an idle worker on a busy machine never
adds up`); the live lanes `tests/engine/watchdog.sh` part 2 and
`test_crash.py::test_supervised_deleted_runaway_eval_respawns` run unchanged against the new rule.
