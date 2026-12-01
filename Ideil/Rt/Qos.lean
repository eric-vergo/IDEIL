/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.IO

/-!
# Scheduling classes of the threads and processes of IDEiL

macOS schedules by quality-of-service class. The classes are user-interactive (the thread that
draws), then user-initiated, default, utility and background. Under load, the higher classes keep
the performance cores. The system moves a utility or background process to the efficiency cores
first. IDEiL gives each of its threads and processes the class of what it does:

* the Lean thread that runs the loop of the editor (terminal and GUI): user-interactive, through
  `setSelf` at start-up;
* the engine worker of the active file: the priority of user-initiated, through `keepWorkerClass` in
  the worker;
* a worker whose file is not active (parked): the priority of utility, through `park` from the
  parent. Its reader thread has the priority of the default class;
* the builds that IDEiL starts by itself (a blueprint build on save), and the builds of the Library
  and of the code site. These get a utility clamp, through `SpawnArgs.qos`. A build that the user
  starts (F7, the Build and Blueprint commands) runs at the normal priority
  (`Ideil.Project.buildQos`);
* all other processes (git, the Lake queries that the editor waits for): inherited.

Three rules of the system shape the part of the worker:

1. Only the thread itself can set its class (`pthread_set_qos_class_self_np`). The threads that the
   Lean runtime starts for tasks (where the work of the elaborator runs) start without a class.
2. A process that is not an application in front has its classes capped at the default. Examples are
   a child of the editor and a command in a terminal. A request for user-initiated there changes
   nothing.
3. The class of a spawned child can only lower it (`posix_spawnattr_set_qos_class_np` accepts
   utility and background).

Thus, the parent clamps builds at spawn. The worker sets each of its threads to a priority relative
to the default class (`threads`, the precedence policy of Mach). In this policy, 37 is the priority
of user-initiated, and 20 is that of utility. It does this again every `periodMs`, so that it
includes the threads that the runtime starts later. The worker must not give those threads a class
of their own. A thread with a class cannot go below the priority of its class.

The worker does not include the main thread of the process. In a Lean program, the main thread only
waits for the thread that runs `main` (the reader of the worker). A thread that waits lends its
priority to the thread that it waits for. If the main thread was raised one time, it holds the
reader up when the worker is parked. At its start-up class (capped at the default), it still lends
the priority of the default. Thus, the reader thread of a parked worker stays at 31 when its other
threads go to 20. The reader does nothing when its document is not the active one, so this costs
nothing.

The parent parks a worker with SIGUSR1, and makes it active again with SIGUSR2 (`park`). A signal
gets to the worker at once, also when its reader thread is busy with a mutation. It needs no answer,
and the same loop that applies the priority again reads it.

## Main definitions

* `Class`, `setSelf`, `current`: the class of the calling thread.
* `Level`, `threads`: each thread of the process at the priority of a level.
* `keepWorkerClass`: the loop of the worker (it installs the park signals and applies the level
  again).
* `park`: the side of the parent.

## References

* `docs/design/frame-pacing.md`: the choices and the measurements.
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

/-- The C binding that sets each thread of the process to the base priority of the task plus
`importance` (`c/ideil_qos.c`). Returns the number of threads set. -/
@[extern "ideil_qos_threads"] opaque sysThreads (importance : Int32) : IO UInt32

/-- The C binding that installs the park signals: SIGUSR1 parks, SIGUSR2 unparks. -/
@[extern "ideil_qos_install_park"] opaque installPark : IO Unit

/-- True if the last park signal received was SIGUSR1 (`false` before any signal). -/
@[extern "ideil_qos_parked"] opaque parked : IO Bool

/-- The C binding of `qos_class_self` (`c/ideil_qos.c`). It returns the class of the calling thread,
numbered as `Class.code` (5 means a different class). -/
@[extern "ideil_qos_current"] opaque sysCurrent : IO UInt32

/-- Gives the calling thread the class `c`. Returns true if the system accepted it. -/
def setSelf (c : Class) : IO Bool := return (← sysSelf c.code) == 0

/-- The class that the calling thread asked for (`none` means unspecified or a different class).
Under a cap (in a process that is not an application in front), the thread runs at most at the
priority of the default class. -/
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

/-- Sets each thread of the process to the priority of `l`. Returns the number of threads set. -/
def threads (l : Level) : IO Nat := return (← sysThreads l.importance).toNat

/-- How often `keepWorkerClass` re-applies the level, in milliseconds. -/
def periodMs : Nat := 100

/-- The priorities of the engine worker, for the rest of the life of the process. The function
installs the park signals. A dedicated task applies the current level to each thread now and every
`periodMs`, so that the later threads of the runtime follow. -/
def keepWorkerClass : IO Unit := do
  installPark
  let level := fun (p : Bool) => if p then Level.parked else Level.active
  discard <| threads (level (← parked))
  let _ ← IO.asTask (prio := .dedicated) do
    repeat
      IO.sleep periodMs.toUInt32
      discard <| threads (level (← parked))

/-- The signal that parks a worker (`true`: SIGUSR1) or makes it active again (`false`: SIGUSR2).
The numbers are those of macOS. -/
def parkSignal (parked : Bool) : UInt32 := if parked then 30 else 31

/-- Parks the worker `c` (`true`: its threads go to the priority of utility) or makes it active
again (`false`). Send it only after the worker said `hello`. Before `keepWorkerClass` runs, these
signals end the worker. The function does nothing when the worker was reaped. -/
def park (c : IO.Child) (parked : Bool) : IO Unit :=
  c.kill (parkSignal parked)

end Ideil.Rt.Qos
