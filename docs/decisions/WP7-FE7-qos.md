# WP7-FE7: scheduling classes and spawn attributes

Status: accepted (round 7, package FE7). Inputs: `docs/research/round7/SCALE-TESTING.md` §2 (the
scheduling study), `docs/decisions/WP6-X1-crash-dumps.md` (the crash reporter inherited from a
terminal), `docs/PLAN-7.md` §3.1 (FE7, metric M10).

## What was built

- `c/ideil_spawn.c` (the spawn moved out of `c/ideil_sys.c`, which was at 99 of its 100 lines):
  every `Ideil.Rt.IO.spawn` sets the child's spawn attributes. `SpawnArgs.qos` clamps a child at
  `utility` or `background` (`posix_spawnattr_set_qos_class_np`; everything it starts inherits the
  clamp). When this process has a task-level `EXC_CRASH` handler — a terminal's crash reporter,
  as VS Code's Crashpad sets for every process in its terminal — the child's crash, resource and
  guard exception ports are reset (`posix_spawnattr_setexceptionports_np`, the mask of
  `scripts/crashpad_off.py`), so an aborting child gets the system's small report instead of a
  dump of up to 2 GiB.
- `c/ideil_qos.c` and `Ideil/Rt/Qos.lean`: the editor's loop thread asks for user-interactive at
  start-up (`Main.lean`, `IdeilGui/Main.lean`); builds (`lake build`, blueprint builds, the
  resident blueprint session) are clamped at utility (`Ideil.Project.buildQos`); the supervised
  worker runs every thread at user-initiated's priority and, once parked, at utility's
  (`Engine.setParked`, supervised only; SIGUSR1 / SIGUSR2).

## Choices between real alternatives

### How the worker gets above the default class: thread precedence, not QoS classes

Measured on this Mac (macOS 26, `c/` probes in the package's scratch, priorities read with
`proc_pidinfo` and `ps -M`):

1. `posix_spawnattr_set_qos_class_np` accepts only utility and background: a spawn can lower a
   child, never raise it.
2. A thread's class can be set only by the thread itself (`pthread_set_qos_class_self_np`), and
   the Lean runtime's task threads, where elaboration runs (all of it with asynchronous
   elaboration, EN5), are started by the runtime without a class; there is no hook to run code
   on them when they start.
3. A process that is not an application in front — a child of the editor, a command in a
   terminal — is capped at the default class: user-interactive and user-initiated threads there
   have base priority 31, the same as default. (A task role of foreground lifts the cap, but that
   is the window server's call, not a child's.)
4. Mach's precedence policy (`thread_policy_set(THREAD_PRECEDENCE_POLICY)`) can set any thread of
   the process, from any thread, to the default's priority plus an offset: +6 gives 37
   (user-initiated's priority), −11 gives 20 (utility's), for threads that have no class of their
   own. A thread that set a class itself cannot be put below that class's priority, so the worker
   never gives its threads a class.

So the worker sets every thread's priority with the precedence policy, and re-applies it every
100 ms (`Ideil.Rt.Qos.periodMs`) so that threads the runtime starts later follow; that costs a
`task_threads` call and one `thread_policy_set` per thread (about ten), far below a millisecond.
The alternatives: per-thread QoS classes (impossible for the runtime's threads, and capped
anyway); a foreground task role (not ours to take); `setpriority(PRIO_DARWIN_PROCESS, …,
PRIO_DARWIN_BG)` (background only: the study measured a background engine 4.8 × slower even on an
idle machine, so it is wrong for an active worker and harsher than the plan's utility for a
parked one).

### The process's main thread is left alone

A Lean program's `main` runs on a second thread with a large stack; the process's main thread
waits for it (`pthread_join`) all its life, and a waiting thread lends its priority to the one it
waits for. Raised once by the precedence policy, the main thread kept the worker's reader thread
at 37 after the others were lowered to 20; left at its start-up class it lends the default's 31.
So `threads` skips the main thread (its port is noted by a constructor before `main`), and a parked
worker's reader thread stays at 31 while its other threads are at 20. The reader is idle while its
document is not the active one (EN6 sends a parked worker no edits), so that costs nothing.
Starting the worker's main thread at utility would remove the floor, but the main thread is also
where the runtime initialises every module before `main` (the engine's start-up), and a child's
main thread does not inherit the spawning thread's class (it starts user-interactive), so it would
need a constructor that lowers itself before that initialisation — slower start-up on every
worker spawn for an idle thread's priority.

### Parking by signal, not by a protocol request

The plan says "told to lower its own class over its protocol". The worker's request loop is in
`Ideil/Engine/Worker.lean`, which EN5 owned while FE7 ran; and a request there waits behind a
mutation (`openDoc` and `update` run inline on the reader thread), while a tab switch should
change the worker's level without waiting for the file's work. SIGUSR1 / SIGUSR2 are handled by
`c/ideil_qos.c` (a flag), read by the same 100 ms loop that re-applies the priority, need no answer
and arrive while the reader is busy. The flag is set at once; the level follows on that loop's next
turn. Measured by the independent QA pass of the Feel track (from the press to every thread of the
newly shown worker at the active priority): 86 to 241 ms beside 32 default-class burners, 79 to 180
ms without them, so the loop thread, which runs at the parked priority itself, is not starved by
the load; the old worker is parked 185 to 418 ms after the press.
The parent sends them only after the worker's `hello` (before its handler is installed a SIGUSR1
would end it) and keeps the level, so a worker replaced while parked is parked from its `hello`.
EN6, which parks kept workers, calls `Engine.setParked`.

### Crash ports: reset only under a foreign handler

A launchd job (Finder, the Dock) has no task-level `EXC_CRASH` handler; a process in VS Code's
terminal has Crashpad's. The spawn resets the child's ports only when such a handler is present,
so a normal launch keeps the system's defaults for its children (including launchd's resource
handler), and the reset matches what the suites already do for themselves.

## Measured

M10 (goal latency next to 24 CPU-bound default-class processes ≤ 1.2 × idle): see the table
below. Probe: the research study's (`docs/research/round7/c/sched/sched.sh`): `ideil-engine
--engine supervised --goals 13:4 Check/Sched.lean` in an APFS copy of `/tmp/ideil-preflight-mathlib`
(the file imports `Mathlib.Analysis.SpecialFunctions.Pow.Real`; three small proofs, the goal in an
induction step), wall time of the whole command, five runs per condition, median; the parent
commit's binary (`e5c2be6d`) and this branch's interleaved, under the machine-wide timing lock.
Three runs per condition instead of five, to keep the locked stretch short.

Taken 2026-11-12 21:41–21:54 while 15–20 other agents built and tested on the machine: the
one-minute load average was 61–117 on 24 cores throughout (printed per run), so "idle" was not
idle, and in the idle runs `lake setup-file` timed out after 30 s before the engine started.

| Condition | `e5c2be6d` runs (s) | median | branch runs (s) | median | branch / parent |
|---|---|---|---|---|---|
| "idle" (load 61–78) | 162.8 (cold), 89.8, 86.9 | 89.8 | 61.3, 75.1, 76.6 | 75.1 | 0.84 |
| 24 burners (load 86–117) | 35.8, 55.1, 37.3 | 37.3 | 29.2, 29.6, 19.8 | 29.2 | 0.78 |

Reading: in the same conditions, interleaved, the branch's worker finished 16–22 % sooner than
the parent's, the effect expected from running above other programs' default-class work. M10's
ratio (burners / idle) cannot be read from these runs: the idle column includes Lake's 30 s
timeout and the machine was oversubscribed fourfold, so the burners column came out faster than
the idle one for both binaries. The research's quiet-machine figures (idle 3.5 s, 24 burners 4.9 s,
24 burners at background class 3.8 s) are the reference; the end-of-round batch re-measures M10 on
a quiet machine with this probe (or FE2's goal-latency probe once it lands).

## Defaults taken, pending the owner's review

1. A parked worker's reader thread stays at the default class's priority (31) while its other
   threads go to utility's (20); see "The process's main thread is left alone".
2. Parking uses SIGUSR1 / SIGUSR2 rather than a request of the worker protocol.
3. Builds run at utility always, including a build the user started and waits for (the plan's
   choice); the study's "background while the user types" is not done.
4. The editor's loop thread asks for user-interactive in the terminal UI too, where the default
   cap makes it equal to default; it matters in the GUI launched from Finder.
