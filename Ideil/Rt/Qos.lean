/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.IO

/-!
# Scheduling classes of IDEiL's threads and processes

macOS schedules by quality-of-service class: user-interactive (the thread that draws), then
user-initiated, default, utility and background. Under load the higher classes keep the
performance cores; a utility or background process is moved to the efficiency cores first. IDEiL
gives each of its threads and processes the class of what it does:

* the Lean thread that runs the editor's loop (terminal and GUI): user-interactive, `setSelf`
  at start-up;
* the engine worker of the active file: user-initiated's priority, `keepWorkerClass` in the
  worker;
* a worker whose file is not active (parked): utility's priority (its reader thread: the default
  class's), `park` from the parent;
* the builds IDEiL starts by itself (a blueprint rebuild on save), the Library's and the code
  site's builds: a utility clamp, `SpawnArgs.qos`; a build the user starts (F7, the Build and
  Blueprint commands) runs at the normal priority (`Ideil.Project.buildQos`);
* everything else (git, the Lake queries the editor waits for): inherited.

Three system rules shape the worker's part. A thread's class can be set only by the thread
itself (`pthread_set_qos_class_self_np`), and the threads the Lean runtime starts for tasks (where
the elaborator's work runs) begin without one. A process that is not an application in front
(a child of the editor, a command in a terminal) has its classes capped at the default: asking
for user-initiated there changes nothing. And the class a child is spawned with can only lower it
(`posix_spawnattr_set_qos_class_np` accepts utility and background). So the parent clamps builds
at spawn, and the worker sets every one of its threads to a priority relative to the default
class (`threads`, Mach's precedence policy: 37 is user-initiated's priority, 20 utility's), again
every `periodMs` so that the threads the runtime starts later are included. Those threads must
not be given a class of their own: a thread with one cannot be put below its class's priority.
The process's main thread is left out: in a Lean program it only waits for the thread that runs
`main` (the worker's reader), and a waiting thread lends its priority to the one it waits for;
raised once, it would hold the reader up when the worker is parked. Left at its start-up class
(capped at the default), it still lends the default's priority, so a parked worker's reader
thread stays at 31 while its other threads go to 20. The reader is idle while its document is not
the active one, so that costs nothing.

The parent parks a worker with SIGUSR1 and makes it active again with SIGUSR2 (`park`): a
signal reaches the worker at once even while its reader thread is busy with a mutation, needs no
answer, and is read by the same loop that re-applies the priority.

## Main definitions

* `Class`, `setSelf`, `current`: the calling thread's class.
* `Level`, `threads`: every thread of the process at the priority of a level.
* `keepWorkerClass`: the worker's loop (installs the park signals; re-applies the level).
* `park`: the parent's side.

## References

* `docs/decisions/WP7-FE7-qos.md`: the choices and the measurements.
* `docs/research/round7/SCALE-TESTING.md` section 2: the scheduling study behind the classes.
-/

namespace Ideil.Rt.Qos

/-- A thread's quality-of-service class. -/
inductive Class where
  /-- The default class (what a thread the runtime starts gets). -/
  | default
  /-- The thread that draws and answers input. -/
  | userInteractive
  /-- Work the user asked for and waits on. -/
  | userInitiated
  /-- Long work the user knows about but does not wait on. -/
  | utility
  /-- Work the user does not see: efficiency cores only, throttled I/O. -/
  | background
  deriving BEq, Inhabited, Repr

/-- The number `c/ideil_qos.c` reads for `c`. -/
def Class.code : Class → UInt32
  | .default => 0
  | .userInteractive => 1
  | .userInitiated => 2
  | .utility => 3
  | .background => 4

/-- The C binding of `pthread_set_qos_class_self_np` (`c/ideil_qos.c`): 0 on success, else the
error number. -/
@[extern "ideil_qos_self"] opaque sysSelf (cls : UInt32) : IO UInt32

/-- The C binding that sets every thread of the process to the task's base priority plus
`importance` (`c/ideil_qos.c`); the number of threads set. -/
@[extern "ideil_qos_threads"] opaque sysThreads (importance : Int32) : IO UInt32

/-- The C binding that installs the park signals: SIGUSR1 parks, SIGUSR2 unparks. -/
@[extern "ideil_qos_install_park"] opaque installPark : IO Unit

/-- Whether the last park signal received was SIGUSR1 (`false` before any). -/
@[extern "ideil_qos_parked"] opaque parked : IO Bool

/-- The C binding of `qos_class_self` (`c/ideil_qos.c`): the calling thread's class, numbered as
`Class.code` (5: another). -/
@[extern "ideil_qos_current"] opaque sysCurrent : IO UInt32

/-- Give the calling thread the class `c`; whether the system accepted it. -/
def setSelf (c : Class) : IO Bool := return (← sysSelf c.code) == 0

/-- The class the calling thread asked for (`none`: unspecified or another). Under a cap (a
process that is not an application in front) it runs at most at the default class's priority. -/
def current : IO (Option Class) := do
  return [Class.default, .userInteractive, .userInitiated, .utility, .background].find?
    (·.code == (← sysCurrent))

/-- The state of an engine worker. -/
inductive Level where
  /-- Its file is the active one: user-initiated's priority. -/
  | active
  /-- Kept for a file that is not active: utility's priority. -/
  | parked
  deriving BEq, Inhabited, Repr

/-- The offset from the default class's priority (31) that puts a thread at `l`'s class's
priority: user-initiated 37, utility 20. -/
def Level.importance : Level → Int32
  | .active => 6
  | .parked => -11

/-- Every thread of the process at `l`'s priority; the number of threads set. -/
def threads (l : Level) : IO Nat := return (← sysThreads l.importance).toNat

/-- How often `keepWorkerClass` re-applies the level, in milliseconds. -/
def periodMs : Nat := 100

/-- The engine worker's priorities, for the rest of the process's life: the park signals are
installed, and a dedicated task applies the current level to every thread now and every
`periodMs`, so that the runtime's later threads follow. -/
def keepWorkerClass : IO Unit := do
  installPark
  let level := fun (p : Bool) => if p then Level.parked else Level.active
  discard <| threads (level (← parked))
  let _ ← IO.asTask (prio := .dedicated) do
    repeat
      IO.sleep periodMs.toUInt32
      discard <| threads (level (← parked))

/-- The signal that parks a worker (`true`: SIGUSR1) or makes it active again (`false`:
SIGUSR2); macOS numbers. -/
def parkSignal (parked : Bool) : UInt32 := if parked then 30 else 31

/-- Park the worker `c` (`true`: its threads at utility's priority) or make it active again
(`false`). Send it only once the worker has said `hello`: before `keepWorkerClass` has run, these
signals would end it. Nothing when it was reaped. -/
def park (c : IO.Child) (parked : Bool) : IO Unit :=
  c.kill (parkSignal parked)

end Ideil.Rt.Qos
