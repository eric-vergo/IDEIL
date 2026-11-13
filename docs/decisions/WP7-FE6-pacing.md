# WP7-FE6: frames at the display's rate, input polled at the start of the frame

Round 7's Feel track (`docs/PLAN-7.md` §3.1 FE6; decisions 5, 23, 29). Before this package the GUI drew at most 60
frames a second on a 120 Hz display (`SetTargetFPS(60)`, the wait in the frame's end), and the event poll sat at
the very end of a frame, after the swap and the wait: an event that woke the idle loop was only peeked, a whole
frame was drawn without it, and the event was read and drawn one frame later (FE1's baseline: 82 of 107 frames of
an idling run drawn with no input; every woken frame drawn without its input). Events for a native view, a web
page's scroll among them, were dispatched only by that poll, so they reached the page late and in pairs
(QA10-FE504). Status and numbers: `docs/status/WP7-FE6.md`, `docs/qa/round8/pacing/README.md`.

## 1. Where the pace comes from

**Alternatives.**

1. **The swap's own vsync** (`FLAG_VSYNC_HINT` is set, swap interval 1). Rejected as the only pace: the trace
   shows the swap returning in 0.4–0.6 ms in a hidden instance (it does not block there), GLFW replaces the
   swap interval by a 60 Hz sleep for an occluded window, and how strictly an `NSOpenGLContext` blocks on a
   visible window is the window server's business. The flag stays: on screen the swap may still align frames
   to the display, and the pace below then waits next to nothing.
2. **A display link** (`CADisplayLink`: Objective-C, decision 23 rules it out; `CVDisplayLink`: C, but
   deprecated since macOS 15 in favour of `CADisplayLink`, and it calls back on its own thread, which would
   have to hand each tick to the Lean thread). Rejected.
3. **Chosen**: a timed wait after the swap, at the refresh rate GLFW reports for the display the window is on
   (raylib's `GetMonitorRefreshRate(GetCurrentMonitor())`), in `c/ideil_gui_pace.c` (new plain C). The rate is
   asked again on the first frame half a second after the last query, so a window moved to a display with
   another rate takes it within half a second of drawing (a window move is AppKit's own modal loop, during
   which no frame is drawn anyway); an unknown rate (0, or outside 24–480 Hz) falls back to 60.
   `IDEIL_GUI_REFRESH=<hz>` fixes the rate (the 60 Hz scenarios on this 120 Hz Mac). A ProMotion display
   reports its top rate (120), so a moving view draws at 120 and the display's own variable rate does the
   rest; a still view draws nothing, so the display can drop as low as it likes.

A fixed wait is not phase-locked to the display (the plan says so), so an occasional frame can land a refresh
late; the gates measure whether that matters (M2's frames per second while scrolling, the one-refresh share).

## 2. The wait itself

**Measured** in a hidden instance (an app that is not frontmost), frames back to back: `mach_wait_until` to the
deadline woke **1.3 ms late** on average (frame intervals 9.2–9.7 ms against 8.33: 105 frames a second, almost
none one refresh apart), which is the kernel's timer coalescing for a process that is not in front. Spinning the
last stretch would cost a core's worth of CPU while anything moves. **Chosen**: a one-shot kqueue timer with
`NOTE_CRITICAL` (the kernel does not coalesce it), `mach_wait_until` only if the kqueue cannot be made: intervals
8.334 ms median, 8.323–8.345 between the 5th and 95th percentile; 117.6 frames a second, 98.9 % one refresh apart
(`type`, the first probe).

**The grid.** Frames that follow each other end on a grid one interval apart (the next slot is the last slot
plus one interval), not one interval after the last frame's end: a late wake-up then does not push every later
frame back. A frame that overran its slot waits for the next one; after a pause longer than one interval (the
loop idled) the grid starts again at that frame, which therefore does not wait at all — the first frame after
input is drawn at once.

## 3. Where the poll goes

**Alternatives.**

1. Keep the poll at the frame's end and add one after an idle wake only. Rejected: two places to reason about,
   and the resize-inside-the-poll case (below) stays split between the end of one frame and the next.
2. A poll at both ends. Rejected: raylib's per-poll state (the pointer's previous position, from which
   `GetMouseDelta` comes) would advance twice between two reads, and a delta would be lost.
3. **Chosen**: one poll per loop step, its first call (`Backend.gatherInput`, raylib's `PollInputEvents` with
   the trace's stamp, `ideil_gui_poll_events`); the frame's end is flush, swap and the pace's wait only. A
   step polls after a drawn frame, a held background frame or an idle wait that an event ended; after an idle
   wait that timed out it skips the poll (`Loop.pollDue`): the wait saw an empty queue, and an event that comes
   later ends the next wait at once. So an idle editor makes the trips to the main thread it made before (a
   first version polled at every idle step, five a second, and read about one point of a core higher in the
   idle runs, within their scatter). The idle wait (`c/ideil_gui_idle.m`) is unchanged: it
   still only peeks, and the next step's poll takes the event.

**Consequences.**

- The input that woke the idle wait is read in that step and drawn in that frame (the FE1 baseline's extra
  frame is gone).
- An idle wake no longer forces a frame (`present` returned `needFrame := true` after a wake only because the
  event had not been read yet). A wake whose event changes nothing — a web page's scroll, which AppKit routes
  to the page's own view, a wake-up event, a pointer move inside the same cell — now draws nothing; anything
  that does change the state (keys, presses, a new cell under the pointer, web events, the math renderer's
  answers, a new window size) goes through `readInput` and asks for its frame as before.
- **QA10-FE504**: an event for a web page waits only for the trip from the idle wake to the next step's poll
  (`wake_to_poll` in the trace), not for a whole frame plus the 60 Hz wait; while frames are drawn back to back
  it waits at most one refresh interval (8.3 ms at 120 Hz) for the next step's poll.
- **Live resize.** AppKit's resize loop runs inside the poll, now at the step's start, so `liveShown` (the
  state a live frame lays out) is set around `gatherInput` instead of around the frame's drawing. The same
  step then reads the new size and draws its own frame at it. Before, the frame whose end-of-frame poll ran the
  resize was traced after the live frames, with its pre-resize size (FE4's note): it had been swapped before
  the resize began, but its `ft` line (and its `ftc.b`, overwritten by the live frames' begins) came after
  them. The trace now follows the order of the swaps.

## 4. The pure part

`IdeilGui.tickPlan` (`Loop.lean`) is the decision `present` used to make inline: draw now, wait for input
(16 ms while input is recent, else `bgIdleMs`), or hold a frame only background work wants until `bgFrameMs`
after the last one. It is unchanged in substance; the stub tests (`LeanTests/FramePace.lean`) pin its table and
the loop's order (poll first, what the poll delivers drawn in the same step, no frame from a bare wake, a resize
in the poll drawn live and then at the new size). The rate decision stays in C (it reads the display), so the
stub backend has nothing to fake.

## 5. The trace: `ftc v=2`

The meaning of `ftc.q` changed (the poll at the start of this frame's step, not at its end), so the C line is
version 2 and adds `qp` (the poll before it, from which the input-to-swap upper bound is measured) and `r` (the
pace's interval in ns). `p` is the frame call's end after the pace's wait. `scripts/trace-stats.py` reads both
versions (the baselines of FE1, FE4 and FE5 are version 1), takes the refresh for the one-refresh shares from
`r` unless `--refresh` is given, and adds `wake_to_poll` (an idle wake to the poll that dispatches the event:
QA10-FE504's delay) and `woken_without_input`. The Lean `ft` line is unchanged (version 1).

## 6. Not decided here (product-visible)

- **A frame-rate cap on battery.** VS Code has no setting for one: Chromium draws at the display's rate on
  battery too (read from its settings and documentation, not measured on battery here). Default taken: no cap,
  as VS Code. The question is in the status file.
