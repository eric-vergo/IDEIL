# Frame pacing and the frame loop

How the GUI decides when to draw a frame, how frames that follow each other are spaced at the display's
refresh rate, where the window system's events are polled, what an idle window does, how background
work wakes the loop, how IDEiL's threads and child processes are scheduled, how a frame is traced,
and how the GUI's single Lean loop reaches raylib on the process's main thread. The GUI shares its
loop with the terminal UI; the events that loop feeds the reducer are described at the end.

Where it lives: `IdeilGui/Loop.lean` (`step`, `readInput`, `present`, `tickPlan`, `sameShown`,
`liveResize`), `Ideil/UI/App/Loop.lean` and `Ideil/UI/App/Shell.lean` (the shared loop: `applyEvents`,
`afterTick`, `tickOnce`, `runWith`, `Shell`), `c/ideil_gui_pace.c` (the pace), `c/ideil_gui.c` (the event
poll and the refresh rate on raylib; `c/ideil_gui_nwin.m` on the native view),
`c/ideil_gui_trace.c` (the frame's end, taken apart, and its stamps), `c/ideil_gui_idle.m` (the idle
wait), `c/ideil_gui_main.c` (the process entry and the main-thread job queue), `c/ideil_gui_runq.c`
(the queue of cell runs), `c/ideil_gui.c` (the canvas), `IdeilGui/FrameTrace.lean` (the trace format),
`scripts/trace-stats.py` (its reader), `Ideil/Rt/Qos.lean` and `c/ideil_qos.c` (scheduling classes),
`c/ideil_spawn.c` (spawn attributes), `Ideil/UI/Event.lean` and `Ideil/UI/AppMsg.lean` (events).

## The problem

1. A moving view (a scroll, a smooth-scroll ease, a drag) must be drawn at the display's refresh rate,
   120 frames a second on a 120 Hz display, 60 on a 60 Hz one.
2. Input that arrives while the loop idles must be read and drawn in the frame it wakes, not one frame
   later; an event for a native view (a web page's scroll) must reach that view at once.
3. A window in which nothing changes must draw nothing and use next to no CPU.
4. An answer the user waits for (new goals after a cursor move) must be drawn when it arrives, even
   while the loop idles.
5. Under load the thread that draws and the engine worker of the file the user looks at must keep
   running ahead of builds and parked workers.
6. The parity gates (`vscode-parity.md`) need, for every frame, when its input arrived, when its work
   ended and when it was swapped, next to the layout it drew.
7. Cocoa, and so GLFW and raylib, run only on the process's main thread, while the Lean runtime runs
   a program's `main` on a thread of its own.

## The design

### One step, one frame

`IdeilGui.step` is one loop iteration. It polls the window system's events first
(`Backend.gatherInput`: raylib's `PollInputEvents`, or the native view's `ideil_native_pump` in
`ideil-gui-metal`, through `ideil_gui_poll_events`), then
`readInput` gathers the frame's events (keys, mouse, menu choices, documents, web events, the close
button) and turns pixel positions into cells through the frame's hit map; the shared loop updates the
state, runs the commands and polls the engine hooks every `pollMs` (100 ms, the terminal's tick);
`present` draws the frame, holds it, or waits in `Backend.idle` when nothing changed. The frame's end
(`ideil_gui_end_frame`) is the batch flush, the swap and the pace's wait, and nothing more.

**Why the poll is at the step's start.** A poll at the frame's end would leave an event that wakes the idle
wait only peeked by the wait: a whole frame would be drawn without it and the event read and drawn one
frame later, and an event for a native view would be dispatched by AppKit only at that poll. With one poll at
the start of every step, the input that woke the wait is read in that step and drawn in that frame,
and an event for a web view is dispatched by the first thing the step does. Two polls per step were
rejected because raylib's per-poll state (the pointer's previous position, from which its mouse delta
comes) would advance twice between two reads. A step polls after a drawn frame, a held frame, or an
idle wait that an event ended; after an idle wait that timed out it skips the poll (`IdeilGui.pollDue`),
because the wait saw an empty queue and a later event ends the next wait at once. An idle editor thus
makes no extra trip to the main thread.

**A wake that changes nothing draws nothing.** An idle wake does not by itself ask for a frame. A
wake whose event changes nothing (a web page's scroll, which AppKit routes to the page's own view; a
wake-up event; a pointer move inside the same cell) draws nothing; an event that changes the state
goes through `readInput` and asks for its frame.

**Live resize.** AppKit's live-resize loop runs inside the poll. While it runs, the loop's thread draws
live frames from inside it (`liveResize`, installed with `Backend.setLiveHook`) of the state last drawn
(`liveShown`, set around `gatherInput`), and the same step then reads the new size and draws its own
frame at it. The trace therefore follows the order of the swaps. See `live-resize.md`.

### The decision: draw, wait or hold

`IdeilGui.tickPlan` is the pure decision of each tick, from `TickIn` (whether something drawn changed,
whether a timed change is due, whether a frame was drawn before, whether the backend wants a frame,
whether a slider fades or a smooth scroll eases, whether an engine answer changed the infoview,
whether work only a drawn frame finishes is pending, and the times of the last input and frame):

- **idle**: nothing changed, nothing is due, the backend wants nothing: no frame; wait for input up to
  16 ms while input is recent (in the last second, with a frame in the last 500 ms), else `bgIdleMs`
  (200 ms).
- **hold**: a frame only background work wants (no input for `bgQuietMs`, 300 ms; nothing fading or
  due; no engine answer that changed the goals) is held until `bgFrameMs` (500 ms) after the last
  drawn frame, so background progress is drawn at most twice a second.
- **draw**: otherwise.

**A background frame that would show what is shown is not drawn** (`IdeilGui.sameShown`,
`IdeilGui.sameScreen`). For a frame that background work alone asked for, the composed screen is
compared with the one drawn last: its cells, chrome and pixel ops, images, tiles, cursor, web views and
formula count. If they are equal, nothing is swapped. With the status bar hidden (the default) an
engine update of the worker's memory is not on screen, so it draws nothing. A per-field rule ("a memory
update needs no frame while the status bar is hidden") was rejected because every new place that shows
engine data would have to keep it in step; the comparison costs one pass over the cells, and only in
such frames. Every other producer of a frame either changes the state the screen is made from or
forgets the shown frame (`Shell.prev`: a resize, a zoom, a native dialog, a web view's change), which is
always drawn.

**The 200 ms idle wait stays.** Each idle timeout runs the tick (the engine poll, the disk check every
2 s, the lexing of the visible rows, which is cached) and draws nothing. Background jobs' answers, the
terminal panel's output and the engine's progress are polled, not pushed, so a longer wait would delay
what they show by up to that wait. The engine watchdog reads its worker's memory and CPU time in process
(`Ideil.Rt.Proc.sample`, `c/ideil_procinfo.c`, with `ps` as the fallback), so sampling starts no
process.

**The loop's wake on an engine answer.** An answer whose goals differ from the last answer's wakes a
running idle wait from the answer's task (`ideil_gui_wake_loop` in `c/ideil_gui_pace.c`, which ends the
wait through `ideil_gui_wake`) and sets `Shell.answerFrame`, which `tickPlan` never holds back. So new
goals are drawn when they arrive, not at the end of the idle wait or of the background-frame spacing.
No answers come while the window is idle, so idle CPU is unchanged. An open web tab does not shorten the
wait either: the wait runs the main run loop, where WebKit's work happens, and every event a page sends
to Lean ends it (`ideil_gui_wake`).

### The pace

Frames that follow each other are spaced by one refresh interval of the display the window is on
(`c/ideil_gui_pace.c`, `ideil_gui_pace_wait`, after the swap). The rate is the window's display's
(`ideil_gui_display_hz`: raylib's `GetMonitorRefreshRate(GetCurrentMonitor())`, or `NSScreen`'s
`maximumFramesPerSecond` on the native view), asked on the first frame and again on the first
frame half a second after the last query, so a window moved to another display takes its rate within
half a second of drawing. An unknown rate (0, or outside 24 to 480 Hz) falls back to 60;
`IDEIL_GUI_REFRESH=<hz>` fixes it (the tests' 60 Hz display). A variable-rate display reports its top
rate, so a moving view draws at that rate and a still view draws nothing.

**The wait** is a one-shot kqueue timer with `NOTE_CRITICAL`, which the kernel does not coalesce, with
`mach_wait_until` as the fallback when the kqueue cannot be made. A plain `mach_wait_until` in a process
that is not frontmost woke about 1.3 ms late on average (frame intervals 9.2 to 9.7 ms against 8.33);
spinning the last stretch would cost a core while anything moves.

**The grid.** Consecutive frames end on a grid one interval apart (the next slot is the last slot plus
one interval), not one interval after the last frame's end, so a late wake does not push every later
frame back. A frame that overran its slot waits for the next one; after a pause longer than one interval
(the loop idled) the grid starts again at that frame, which therefore does not wait: the first frame
after input is drawn at once. The wait is not phase-locked to the display, so an occasional frame can
land a refresh late; the parity gates measure the share of frames one refresh apart.

Alternatives: the swap's own vsync alone (the swap interval is 1 and `FLAG_VSYNC_HINT` is set, and on
screen the swap may still align frames, in which case the pace's wait is next to nothing; but in a
hidden instance the swap returned in 0.4 to 0.6 ms, and an occluded window's swap interval is replaced
by a fixed sleep, so it cannot be the only pace); a display link (`CADisplayLink` is Objective-C, which
IDEiL keeps out of this path; `CVDisplayLink` is deprecated in favour of it and calls back on its own
thread, which would have to hand each tick to the Lean thread). No frame-rate cap on battery: IDEiL
follows VS Code, which has no setting for one.

### The frame trace

With `IDEIL_GUI_TRACE=1` every drawn frame logs one `ft` line on stderr from the Lean side and one `ftc`
line from C, and each idle wait one `fi` line (format in `IdeilGui/FrameTrace.lean`; live frames also
with `IDEIL_GUI_LIVE_LOG=1`). `ft` holds the step's start (taken right after the step's poll, so the
live frames of a resize inside it are not counted as the frame's work), the idle wake, the hand-over to
the backend and its return, the layout as drawn (cell, text x, side bar and infoview widths, editor card,
scroll positions, caret), the wheel events, and `why`: what asked for the frame (the pacing flags and the
causes the loop noted with `Ideil.UI.noteCause`, such as `key`, `mouse`, `resize`, `job`,
`engine:<fields>`). `ftc` holds the work's end, the swap, the poll's start and the one before it (`qp`),
the frame call's end and the pace's interval (`r`); `fwh` one GLFW scroll event; `ft-clock` the C and
Lean clocks once at start-up.

**The frame's end taken apart.** raylib's `EndDrawing` flushes the batch, swaps, waits and polls in one
call, so a stamp after it cannot tell the swap's time from the wait's. IDEiL calls the same steps itself
through the drawing interface's flush and present (`ideil_r_flush`, `ideil_r_present` of `c/ideil_r.h`:
raylib's `rlDrawRenderBatchActive` and `SwapScreenBuffer`), then the pace, the poll at the next step's
start, and stamps between them (`c/ideil_gui_trace.c`). Estimating the swap
from stamps around `EndDrawing`, a second swap, or a hook on GLFW's swap were rejected: the first would
rest a gate on an estimate of what it gates, a second swap shows a stale buffer, and GLFW is linked
statically from raylib's library, so it cannot be interposed.

**One clock.** The C stamps read `clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)`, the clock Lean's
`IO.monoNanosNow` reads on macOS through libc++'s `steady_clock`, so C and Lean stamps subtract
directly with no new foreign call. Each run prints `ft-clock` (C while the window opens, Lean right
after), so a wrong clock would show as a difference of a sleep's length.

**The input's arrival.** GLFW's callbacks run only inside the poll, so the callback time is when IDEiL
polled the event, not when it arrived. The trace keeps the bounds the loop allows: an event drained
in frame N arrived after frame N−1's step began (before that, the idle wait would have woken on it; when
it did, the wake is the arrival, exact) and before the poll that took it. The gates read the upper
bound. The event's own timestamp (`NSEvent.timestamp`) would be exact but needs Objective-C. Scripted
input (`IDEIL_GUI_SCRIPT`) enters at the step's start without GLFW; for it the trace gives the step
start to the swap. `scripts/trace-stats.py` turns a trace into the parity figures: frame rates, the
share one refresh apart, input to swap, `wake_to_poll` (an idle wake to the poll that dispatches the
event), `woken_without_input`, scroll distances and the layout's stability during a resize.

### Scheduling classes and spawn attributes

macOS schedules by quality-of-service class (user-interactive, user-initiated, default, utility,
background); under load the higher classes keep the performance cores. IDEiL gives each thread and
child the class of what it does (`Ideil.Rt.Qos`):

- the Lean thread that runs the editor's loop, in both front ends: user-interactive
  (`Qos.setSelf` at start-up, `Ideil/Cli.lean`, `IdeilGui/Entry.lean`);
- the engine worker of the active file: user-initiated's priority (`Qos.keepWorkerClass` in the worker);
- a worker whose file is not shown in an editor group (parked): utility's priority, its reader thread the
  default's (`Engine.setParked` from the parent, `Qos.park`);
- builds IDEiL starts by itself (a blueprint rebuild on save, the Library's and the code site's builds):
  clamped at utility at spawn (`SpawnArgs.qos`, `posix_spawnattr_set_qos_class_np`; everything they
  start inherits the clamp); a build the user starts runs at the normal priority
  (`Ideil.Project.buildQos`);
- everything else (git, the Lake queries the editor waits for): inherited.

Three documented system rules shape the worker's part. A thread's class can be set only by the thread
itself (`pthread_set_qos_class_self_np`), and the threads the Lean runtime starts for tasks, where
elaboration runs, begin without one and offer no hook at their start. A process that is not an
application in front (a child of the editor) has its classes capped at the default's priority. And a
spawn attribute can only lower a child's class. So the worker sets every one of its threads with Mach's
precedence policy (`thread_policy_set(THREAD_PRECEDENCE_POLICY)`) to the default's priority plus an
offset: +6 gives 37 (user-initiated's), −11 gives 20 (utility's) (`Level.importance`, `Qos.threads`), and
re-applies it every `periodMs` (100 ms) so that threads the runtime starts later follow; that is one
`task_threads` call and one `thread_policy_set` per thread. The worker's threads are never given a class
of their own, since a thread with one cannot be put below that class's priority. The process's main
thread is left out (its port is noted by a constructor before `main`): in a Lean program it only waits
for the thread that runs `main`, and a waiting thread lends its priority to the one it waits for, so
raising it once would hold the reader up when the worker is parked. Left alone it lends the default's
31, so a parked worker's reader thread stays at 31 while its other threads go to 20; the reader is idle
while its document is not active. Rejected: per-thread classes (impossible for the runtime's threads,
and capped anyway), a foreground task role (the window server's to give), and the process-wide
background policy (`setpriority(PRIO_DARWIN_PROCESS, …, PRIO_DARWIN_BG)`, wrong for an active worker and
harsher than utility for a parked one).

**Parking by signal.** SIGUSR1 parks a worker and SIGUSR2 makes it active again; `c/ideil_qos.c`'s
handlers set a flag that the same 100 ms loop reads. A signal reaches the worker while its reader thread
is busy with a mutation and needs no answer, where a protocol request would wait behind that mutation.
The parent sends them only after the worker's `hello` (before its handler is installed, SIGUSR1 would end
it) and keeps the level, so a worker replaced while parked is parked from its `hello`.

**Spawn attributes** (`c/ideil_spawn.c`, every `Ideil.Rt.IO.spawn`): only descriptors 0 to 2 reach the
child, every signal at its default action and none blocked, optionally a process group, the class clamp
above, and, when this process has a task-level `EXC_CRASH` handler (as a process started from a
terminal whose host installs a crash reporter does), the child's crash, resource and guard exception
ports reset, so a child that aborts is reported by the system's own crash reporting. A process launched
by launchd (Finder, the Dock) has no such handler, and its children keep the system's defaults.

### raylib on the main thread

The Lean runtime runs a program's `main` on a new large-stack thread, with no option to stay on the
caller's thread, while Cocoa (and so GLFW and raylib) must run on the process's main thread. `ideil-gui`
is therefore linked with its own entry point (`-Wl,-e,_ideil_gui_entry`, `lakefile.lean`): after the
loader's initializers, `ideil_gui_entry` (`c/ideil_gui_main.c`) starts the normal C `main` (Lean's,
unchanged) on a second thread and serves that thread's jobs on the main thread with one mutex, one
condition variable and one job slot. `ideil_gui_on_main(block)` runs the block inline on the main
thread and otherwise hands it over and waits for it. The Lean thread ends the process with `exit`.
Engine tasks run on Lean's task threads as everywhere else; the main thread does nothing but the window
system and drawing. Only `ideil-gui` links this entry point. Overriding the runtime's `lean_run_main`
is not possible (it sits in the runtime's static library next to symbols IDEiL needs), and
`dispatch_main` with jobs sent to the main queue runs those jobs on a worker thread.

Each hand-off costs about 10 µs, so the cell runs a frame draws (a few hundred) are not one job
each: a run from the Lean thread is copied into a queue (`c/ideil_gui_runq.c`), and the main thread
draws the queue before each job it runs for that thread, so the runs are drawn in the order sent and
before any later call; a full queue is drawn at once.

**The canvas.** raylib's back buffer is not kept between frames, while the renderer sends only the
cells that changed (`IdeilGui.Render` on `Ideil.Term.Screen.diff`, the terminal's diff). So the cells
are drawn into an off-screen render texture the size of the window (`c/ideil_gui.c`), which is composed
onto the window each frame; when the window's pixel size changes the texture is recreated and every
cell is repainted.

### Events and the shared loop

`Event` (`Ideil/UI/Event.lean`) is what the reducer is fed (`State.update : State → Event → State ×
Array Cmd`): keys with modifiers, mouse reports, focus, a resize, the window's close button, the clock
tick, and the answer of an asynchronous job (`Event.app`, carrying an `AppMsg`). `AppMsg` lives in its
own dependency-free module (`Ideil/UI/AppMsg.lean`), below both `Event` and `State`, so that neither
import makes a cycle. GUI character events carry no Alt: on macOS Option composes characters
(Option-x is `≈`), which are text; Alt reaches the reducer on key events only.

Both front ends run one loop (`Ideil/UI/App/Loop.lean`): `applyEvents` (a tick with the shell's clock,
then the events, presses before the batch's earlier wheel events, `pointerFirst`, through `update` and
`runCmds`, then `State.afterEvents`; an exception from one event's commands is reported and the next
event goes on), `afterTick` (the engine told of an edit, the recovery copy refreshed, the hooks polled
at most every `pollMs`: 0 in the terminal, 100 ms in the GUI), `tickOnce` (one iteration) and `runWith`,
which iterates it for the terminal. `IdeilGui.step` is `tickOnce` with the backend's input and present,
so the stub tests drive the GUI one frame at a time. `stampClicks` counts double and triple clicks.

**The close button and the quit key.** The close button becomes `Event.closeRequest`, which the reducer
treats like the quit key: with recovery copies kept the app quits at once, otherwise an unsaved buffer
asks, and the loop ends only on `Cmd.quit` (`recovery-and-hot-exit.md`). The quit key with a dialog
open (Cmd-Q, which the macOS menu bar hands on as Ctrl-Q with Cmd held) closes a dialog that has no
answer for that key, unanswered, and runs the quit command (`State.closeRequestDialog`); the quit
question keeps its own answer for the key (Discard). This follows what VS Code does with the native
dialogs a macOS user meets by default. Keeping the dialog modal for the quit key, or quitting at once
whatever the dialog, were rejected: the latter would skip the quit question where no copies can be
written. The scripted harness (`IdeilGui.Script.wrap`) presses its quit confirmation again while the app
still runs, so a question that comes after the first press is answered too.

## Alternatives considered

- **The swap's vsync as the only pace**, and **a display link** (see The pace).
- **A poll at the frame's end with an extra poll after an idle wake**, or **a poll at both ends**: two
  places to reason about, and raylib's per-poll pointer delta would be lost.
- **A per-field rule for background frames** instead of the screen comparison.
- **A shorter idle wait** for engine answers: costs idle CPU; the wake from the answer's task does not.
- **A longer idle wait when nothing is pending**: background answers are polled, so they would be
  delayed.
- **Sampling the worker less often** instead of reading its memory in process: it would slow the
  watchdog's restart of a runaway worker.
- **Raising the worker with QoS classes, a task role or the background policy** (see Scheduling).
- **A protocol request for parking**: it waits behind the worker's current mutation.
- **Lowering the worker's main thread at start-up** to remove the reader's floor: a child's main thread
  starts at its own class, and lowering it before the runtime initialises every module would slow every
  worker's start-up for an idle thread's priority.

## Measurements

Where a figure below names no machine or no date, it was not recorded.

The full tables are in `docs/measurements/smooth-scrolling.md` and `docs/measurements/vscode-parity.md`.
All IDEiL figures are from hidden background instances (never frontmost, off screen, so the window
server's compositor is not in them) on a 120 Hz display, through the frame trace and
`scripts/trace-stats.py`, November 2026; the machine was shared with other builds and suites, and the
rates and latencies move with its load.

- **The pace**, scripted typing with frames back to back, load average 3 to 11: 117.6 frames a second,
  98.9 % one 120 Hz refresh apart, frame interval 8.37 ms median, the waits ending 8.334 ms apart
  (8.323 to 8.345 ms between the 5th and 95th percentile). At load 14 to 18: 110.8 frames a second, 94.1 %
  one refresh apart; taps 112.1 and 89.5 %. With `IDEIL_GUI_REFRESH=60` the trace records a 60 Hz pace.
- **An idle wake to the event's dispatch** (`wake_to_poll`), load 14 to 18: 0.03 ms median, 8.75 ms p95
  for taps; 0.03 ms median, 0.13 ms p95 for a stream of precise scroll deltas (n 85). This does not
  depend on load.
- **Input to swap**, exact (the input woke the idle loop), taps posted into the app's own event queue so
  they take GLFW's input path: 7.2 ms median, 25.9 ms p95 (n 16) at load 14 to 18; 6.0 ms median,
  12.0 ms p95 (n 16) at load 44 to 60 with the loop thread at user-interactive. Of 12 taps, one woken frame
  was drawn without its input (a wake whose event was not an input).
- **Idle CPU** of the GUI process on `ok.lean`, 10 s: 1.3 to 2.7 % of a core at load 30 to 57; 0.60 %
  after five eased smooth-scroll notches, with no frame drawn after the last moving one; the parity run's
  idle row 0.8 % inside an idle step. `tests/gui/idle_cpu.sh` gates it below 3 %.
- **Worker scheduling** (`ideil-engine --engine supervised --goals` on a file importing Mathlib, wall time,
  interleaved with a build without the classes, three runs per condition, November 2026): the machine's
  one-minute load average was 61 to 117 on 24 cores, so the burners' ratio cannot be read from these runs;
  in the same conditions the worker with its classes finished 16 to 22 % sooner. The time from a tab
  switch to every thread of the newly shown worker at the active priority was 86 to 241 ms beside 32
  default-class burners and 79 to 180 ms without them; the old worker was parked 185 to 418 ms after the
  press.

VS Code, for comparison (the pinned copy on an Apple M2 Ultra, 120 Hz, November 2026): key to swap
5.3 ms median, 10.9 ms p95; idle CPU of the whole tree 1.7 % with an elaborated Lean file.

## What is tested and what is proved

Nothing in this note is proved; the pace and the scheduling are properties of the running system.

- `LeanTests/FramePace.lean`: `tickPlan`'s table (when a tick draws, waits and how long, holds; never
  holding a frame that shows new goals), the poll before any input is read, input the poll delivers drawn
  in that step, no frame from a bare wake, the poll skipped after a timed-out wait, a resize inside the
  poll drawn live and then at the new size.
- `LeanTests/IdleFrames.lean`: a background frame whose screen is the one shown is not drawn; one with
  recent input or a changed screen is.
- `LeanTests/FrameTrace.lean`: the trace's lines and fields.
- `LeanTests/SpawnClass.lean`: a build IDEiL starts runs at utility's priority (every thread at most 22)
  and a build the user starts at the normal priority; a parked worker's threads at utility's priority except
  the main and reader threads, an active worker above the default class's priority (a thread at 33 or more), a worker started while parked parked from its `hello`;
  `SpawnArgs.qos`, `Qos.setSelf` and `Qos.current`.
- `LeanTests/QuitFromDialog.lean`: the quit key from a dialog with and without recovery copies, and on the
  quit question.
- `tests/gui/idle_cpu.sh`: the GUI's own CPU over 10 s of idle, with an editor and with a web tab in
  front.
- `scripts/parity.sh` with `tests/parity/ideil/parity.py` (`vscode-parity.md`): the rate, the share one
  refresh apart, input to swap and idle CPU, gated or reported per row.

## Known limits

- The pace is a timed wait, not locked to the display's refresh; an occasional frame lands a refresh
  late. Whether the swap itself blocks on a visible window is the window server's behaviour and is not
  relied on.
- Input arrival is known only within the bounds the poll allows, except when the input woke the idle
  wait; the OS input path before GLFW's callback is in no figure.
- Background work is polled: what it shows can wait up to the 200 ms idle wait (engine answers that
  change the goals excepted).
- A parked worker's reader thread stays at the default class's priority.
- Every measured figure comes from hidden instances; a frontmost window and the compositor are judged by
  hand and by the live-resize checks (`live-resize.md`).
- No frame-rate cap on battery.
