# WP7-FE1: the frame trace — where the stamps come from

Round 7's Feel gates (`docs/PLAN-7.md` §3.1, M1–M3; decision 29: "gates use the app's own traces") need, for
every frame, when its input arrived, when its work ended and when it was swapped, next to the layout it drew.
Status, format and baseline: `docs/status/WP7-FE1.md`, `docs/qa/round8/feel-baseline/`.

## 1. The swap: raylib's `EndDrawing` taken apart

**Problem.** The frame ended in raylib's `EndDrawing`, which flushes the GL batch, swaps, waits to the
`SetTargetFPS(60)` pace and polls the events, all in one call. From outside it, the swap's time cannot be told
from the wait's: a stamp after `EndDrawing` is up to 16.7 ms late.

**Alternatives.**

1. Stamp before and after `EndDrawing` and estimate the swap (F-7 measured 0.6–1.2 ms). Rejected: the gate
   M3 (≤ 12 ms at 120 Hz) would rest on an estimate of the part it gates.
2. Swap a second time ourselves, or hook GLFW's swap: a second swap shows a stale buffer; GLFW is linked
   statically from Homebrew's `libraylib.a` (no interposing), and a hook on `NSOpenGLContext` would be new
   Objective-C (decision 23: none).
3. **Chosen**: call `EndDrawing`'s steps ourselves (`ideil_gui_end_frame`, `c/ideil_gui_trace.c`) with raylib's
   public frame-control API: `rlDrawRenderBatchActive`, `SwapScreenBuffer`, the wait to the 60 Hz pace from the
   previous frame's end with `GetTime` / `WaitTime`, `PollInputEvents`. The disassembly of raylib 6.2's
   `EndDrawing` (`objdump -d -r` of `rcore.c.o` in `libraylib.a`) has exactly these calls in this order,
   besides the automation-event recording (off), F12's screenshot (IDEiL never passes F12 to raylib,
   `c/ideil_gui_keys.c`) and the frame counter (unused by IDEiL). Stamps go between the steps.

**What differs.** raylib also moved its "previous" time in `BeginDrawing`, which live frames call too
(`ideil_gui_present_only`); the main frame after a run of live frames therefore measured its 60 Hz wait from a
live frame's start, and now measures it from the last main frame's end. The first main frame after a live resize
can wait less than before; no other frame is affected. Measured A/B on scenario `type` and the live shrink,
alternating the two builds (load average 13–17, other agents running): the Lean-side `frame` time median
17.2 / 17.5 ms before against 17.3 / 17.7 ms after; live frames 111.1 / 111.1 per second against 103.7 / 111.5.
FE6 replaces the 60 Hz wait anyway; with the steps in IDEiL's own C, it changes the pace in one place.

## 2. The clock

Lean's `IO.monoNanosNow` is libc++'s `steady_clock`, which on macOS reads `CLOCK_MONOTONIC_RAW` (as read from
libc++'s source, not from Lean's binary); the C stamps read `clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)`, so C
and Lean stamps subtract directly with no extern between them (the Lean side stays free of a new FFI call, and
the stub backend has nothing to fake). Checked on this machine: a Lean stamp taken between two C calls falls
between them (`ft.tl` 12 µs before the next `ftc.b`), and a Lean process's stamp lies between two of a C
program run around it. On a machine that never slept `CLOCK_UPTIME_RAW` gives the same numbers, so that check
cannot tell the two apart; each run therefore also prints `ft-clock` (C while the window opens, Lean right
after) and the reader reports the difference (30–50 ms in the runs here, Lean after C, the launch steps between
them); after a sleep a wrong clock would show as a difference of the sleep's length.

## 3. The input's arrival

GLFW's callbacks run only inside the event poll, at the end of a frame, so the callback time is when IDEiL
*polled* the event, not when it arrived. The trace keeps both bounds the code allows (`scripts/trace-stats.py`):
an event drained in frame N came from frame N−1's poll and arrived after N−1's step began (before that, the idle
wait would have woken on it: the wake is then the arrival, exact) and before N−1's poll began (`ftc.q`). The
gates read the upper bound. An event's own timestamp (`NSEvent.timestamp`) would be exact, but needs
Objective-C. Scripted input (`IDEIL_GUI_SCRIPT`) enters at the step's start without GLFW; for it the trace
gives the step start to the swap (work and swap only).

## 4. Two lines per main frame

The C side prints `ftc` from `ideil_gui_end` and the Lean side `ft` right after it returns; both write stderr
from threads that hand over synchronously (`ideil_gui_on_main`), so the order is fixed and the reader pairs a
`ft` with the `ftc` before it. Passing the C stamps into Lean instead would need a new extern in the backend
interface (`IdeilGui/Backend.lean`, which FE11 owns this round) and a stub implementation.
