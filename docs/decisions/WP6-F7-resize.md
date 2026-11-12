# WP6-F7: resizing from every edge, and live resize at the display's refresh (QA9-801, QA9-802)

The owner's hand test of the installed build (`7238ebda`, 2560 × 1440 at 1×, 120 Hz): "Live resize works, but
shows a lot of high frequency stuttering … resizing only works from the bottom right corner; it click drags
otherwise even though the mouse changes to indicate it is going to resize the window". Status and numbers:
`docs/status/WP6-F7.md`; evidence `docs/qa/round7/f7/`.

## QA9-801: presses in the resize margin were taken as window drags

**Cause.** The unified title bar (`c/ideil_gui_titlebar.m`) has a local monitor for left presses: any press in
the top 32 points of the window that was not on one of IDEiL's controls or a traffic light was handed to
`performWindowDragWithEvent:` and swallowed. AppKit's resize margin overlaps that row: its frame view
(`NSThemeFrame`) claims, in its own hit test, about 3 points outside and 2 points inside the top edge, and a
larger diagonal zone at the corners (the top-left up to 8 points in). The monitor runs before AppKit's
dispatch, so a press there never reached AppKit's resize tracking: the top edge, both top corners and the
top 32 points of the side edges moved the window. Nothing else in the app moves the window (no other
`performWindowDrag`, `movableByWindowBackground` is off, `mouseDownCanMoveWindow` of the GL view is NO, and
the window's drag region registered with the window server is empty: `_lastDragRegionDataDescription`
"has empty drag region"), so a press on the left, right or bottom edge below the title row could not have
moved the window; those resized in every in-process test before the fix too.

**Evidence.** In-process drags (posted into the app's own queue, `c/ideil_gui_inject3.m`) at insets −3 … +3
points of each zone on `7238ebda` (`zones_pre_7238ebda.txt`): left, right, bottom and the bottom corners resize;
the top edge resizes only from outside the frame (−1, −3), and the top edge at +1 and the top corners at +1 /
+3 do nothing — the monitor took them, and a posted drag cannot show the move (the window server follows the
real pointer after `performWindowDragWithEvent:`), but the physical press moves the window. A hit-test probe
(an injected dylib in a test instance) gave the margin: `NSThemeFrame` for −3 … +2 at the edges, +3 at the
right and bottom, up to +8 at the top-left corner, the GL view beyond.

**Fix.** The monitor first asks AppKit: when the window's frame view returns itself from `hitTest:` at the
press, the press is in AppKit's resize margin and goes on unchanged (`return ev`), so AppKit resizes with all
its own behaviour (minimum size, the opposite edge fixed, Option for a symmetric resize, a double click on an
edge). The margin is AppKit's, not a constant of ours, so it follows the system's (and full screen is
untouched: the monitor does nothing there). Then the controls and the traffic lights as before, then the window
drag and the double-click zoom / minimise. `IDEIL_GUI_LIVE_LOG=1` logs each decision (`title press <x> <y>
margin|control|double|drag`), which is how the check sees a window drag.

## QA9-802: the stutter

**What the recording shows** (`rec_edges.txt`; QuickTime records at most 60 frames a second, so it cannot
resolve 120 Hz): during the bottom-right drag the window's size changed 33.8 times a second, the intervals
alternating between 16.7 and 33 ms (2 and 4 display refreshes), in steps of 10 points (p90 29); the content
was laid out at the window's size in every frame looked at (`rec_corner_166_185.png`), and the pointer ran
20–40 points ahead of the corner. So the stutter is the update rate and its unevenness, not a stretched,
stale or lagging frame.

**Mechanism.** AppKit's live-resize loop sets the next size only after the previous size's live frame returns
(the frame is drawn synchronously inside GLFW's size callback, `docs/decisions/WP6-A4-resize.md`). A frame that
takes longer than a refresh (8.3 ms at 120 Hz) makes the window step every second or third refresh.

**Measured per part** (`IDEIL_GUI_LIVE_LOG=1`, which now splits the Lean side, the composition and the swap):

| Candidate (from the brief) | Measured | Verdict |
|---|---|---|
| live frames paced at 60 Hz by a timer | `SetTargetFPS(60)` waits in `EndDrawing` only; a live frame ends in `ideil_gui_present_only` (no wait) | ruled out |
| waiting for vsync twice | swap 0.8–1.2 ms; swap interval 0 (an injected `CGLSetParameter`) changed nothing (13.6 vs 13.4 ms) | ruled out |
| the 2× offscreen path at 1× | only with `IDEIL_GUI_SCALE=2`, which the bundle does not set | ruled out |
| layout for an older size than presented | the recording and the probe: content at the window's size; drags 40 / 40 captures exact or one step (≤ 8 px) apart | not the stutter (A4's residual, below) |
| **compose: the GPU waited at every rounded shape** | compose + flush **9.0–9.4 ms** of a 13–15 ms frame at 1000 × 800 points (23 ms at 1680 × 890); 14 rounded shapes took 6 ms, 9 clips 1 ms, text and icons nothing | **cause 1** |
| **layout: every cell write copied its row** | `screenOf` **14.5–14.9 ms** with two groups, a web tab and the panel at 2240 × 1115; `sample`: `Screen.fill` → `Screen.set` → `lean_copy_expand_array` / frees | **cause 2** |
| **hand-offs** | about 440 main-thread jobs a live frame (≈ 280 text runs, 150 chrome ops), ~10 µs each | **cause 3** |
| math bitmaps, web-view moves | `webSync` 0.06–0.15 ms; a live frame asks for no formula | small |

1. **raylib's batch has one vertex buffer** (`RL_DEFAULT_BATCH_BUFFERS 1` in the Homebrew build). Each rounded
   shape (`c/ideil_gui_shape.c`) and each clip flushes the batch; the next flush refills the same buffer while
   the GPU may still read it, so the driver waits for the GPU each time. Fix: at start-up rlgl gets a batch of 16
   buffers × 4096 quads used in turn (`rlLoadRenderBatch` / `rlSetRenderBatchActive`, public rlgl API; freed
   before `CloseWindow`); `IDEIL_GUI_BATCH=<n>` sets the count (`1`: raylib's own, for comparison). Compose +
   flush 9.4 → 1.6 ms. (16 rather than 4: 4 buffers gave 4.2 ms, 16 1.6–1.8 ms; 16 × 4096 quads × 168 bytes ≈ 11 MB of memory and
   as much on the GPU, against raylib's 1.4 MB.)
2. **`Screen.set` copied its row on every write.** It read the row out of the grid and then `set!` it while the
   grid still held it, so the row was shared and copied: a row filled cell by cell cost O(width²). Every frame's
   layout writes cells this way (`Screen.fill` of a pane's background, a web tab's whole area). Fix: take the
   row out of the grid (and the grid out of the screen) first, so both writes are in place; same results.
   400 × 150 filled cell by cell: 40 ms → under 10 ms of CPU; the live frame's layout 14.9 → 1.4 ms; and every
   ordinary frame gains too (keystroke frames below).
3. **Hand-offs.** `ideil_gui_run` (a text run) is now queued on the Lean thread (`c/ideil_gui_runq.c`, the text
   copied) and drawn by the main thread before the next job it runs for any thread (`c/ideil_gui_main.c`): the
   Lean thread waits during every job, so the runs are drawn in the order sent and before any later call; a full
   queue is drawn at once with one hand-off; the queue has a lock for a job of another thread (the inject
   follower, web helpers), which may draw the runs earlier, still in order within the same frame. The chrome-op
   store (`c/ideil_gui_px.c`) is now written without a hand-off: only `ideil_gui_compose` reads it, inside the
   end / present job that the Lean thread waits for. About 440 → 10 hand-offs a live frame.

Rejected: lowering the work during a drag (skipping panes or the web tab until the pointer rests): with the three
fixes a full live frame fits the refresh at the full display size, so nothing needed to degrade. Spinning
instead of condition-variable hand-offs: not needed after the queue. Drawing on the Lean thread with the GL
context made current there: AppKit calls (web views) must stay on the main thread.

## What is left to the window server (A4's residual, unchanged)

The new frame's swap and the window's new size can reach the screen separately, so a capture can show a frame
one resize step before its window size: 0–2 of 20 captures per drag (≤ 8 px). With faster live frames AppKit's
zoom now shows more of its intermediate sizes, in steps of tens of points, so the probe's `--animated` mode
(zoom only) allows one such step (6 % of the size); a stale or stretched frame still fails (the
`IDEIL_GUI_LIVE=off` baseline: 15 of 16 drag captures stretched; its zoom captures matched in that run, so zoom
is the weaker signal). The full-screen transition is AppKit's own animation of a scaled snapshot of the window
(a capture during it showed the 700 × 480 frame, traffic lights in the title row, stretched to 928 × 583; the
content is resized once, at the end), so `--transition` counts mismatches during it apart and requires the last
capture, after it, to match. Seen on the fixed build only because capture timing decides which captures land in
the animation.

## The check

`tests/gui/a4_live_check.sh` (in mac-smoke's locked part, so in `accept.sh`'s locked tail): the eight zones by
in-process drags 1–2 points inside the frame (resize by the drag, opposite edges fixed, back again, inside
AppKit's live resize, no title-row drag logged), the minimum size from the top-left, a title-row press as a
window drag, the pacing of a bottom-right drag with events 4 ms apart (bounds: 90 live frames a second and 70 %
of the intervals one refresh long), then A4's captures. The hook's drag converts screen points with the frame
of the moment it posts and AppKit back with the frame of the moment it dispatches; while the left or top edge
moves a late dispatch adds the difference (the first live frames of a process are slow), so the check drags
once to warm up and spaces the zone drags 30 ms apart. A physical event carries screen coordinates and cannot
do this.

## Not verified here (needs a physical drag)

The window server's own handling of a physical press: where exactly the resize cursor shows, and that a
physical press there reaches AppKit as the posted one does. The posted presses go through AppKit's real
dispatch and live-resize loop, and the margin is AppKit's own hit test, so only the window server's routing of
the real pointer differs. A physical title-row drag (posted drags cannot move the window: the window server
follows the real pointer). Option-drag (symmetric) and a double click on an edge (the monitor leaves both to
AppKit). The recipe for the owner is in the status file.
