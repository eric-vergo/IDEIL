# Live resize

What the GUI draws while the user drags a window edge, zooms the window or enters full screen, and how
that is measured on the display. A resize starts from any edge or corner, as AppKit's resize margin
decides. During the drag each new size gets a live frame of the state last drawn, laid out at that size,
and the frame is presented in the same Core Animation transaction as the window's new size, so the
content shown always matches the window. A recorder of the display and a measure of the recorded frames
check this on real drags.

Where it lives: `c/ideil_gui_live.m` (the hook and the hand-off to the Lean thread),
`c/ideil_gui_nwin.m` (the hook on the native view's resize), `c/ideil_gui_livelayer.m` (the live layer),
`c/ideil_gui_main.c` (the main-thread job slots), `c/ideil_gui_idle.m` (the idle wait, which serves live
frames too), `c/ideil_gui_titlebar.m` (the title row's press monitor), `c/ideil_r_metal_read.m` (the
live frame's copy into a surface), `c/ideil_gui_runq.c` (the queue of cell runs), `IdeilGui/Loop.lean` (`liveResize`, `liveShown`, `liveAfter`), `IdeilGui/Native.lean` (the
backend's live hook), `Ideil/Term/Screen.lean` (`Screen.set`), and the instrument:
`scripts/mac-drive.sh` (`edgedrag`), `tests/tools/wincap/` (the recorder), `tests/gui/flicker_run.sh`,
`tests/gui/flicker_measure.py`, `tests/gui/flicker_check.sh`.

## The problem

1. A press on any edge or corner, where the pointer shows the resize cursor, must resize the window;
   only a press on the title row away from its controls moves it.
2. While the edge is dragged, AppKit runs its live-resize loop inside the event poll, and no ordinary
   frame of IDEiL's loop runs. Without a frame drawn for each new size, the window shows an old frame
   scaled to the new size.
3. The frame shown must match the window's size on screen in every composed frame: no text that jumps,
   no content stretched or cropped, no pane edge out of place, no empty frame.
4. A live frame must fit inside one display refresh, so the window follows the pointer at the display's
   rate.
5. The checks must see what a person sees on the display, not only what the app believes it drew.

## The design

### Where a press resizes

The unified title bar has a local monitor for left presses in the top 32 points of the window: a press
on one of IDEiL's controls or a traffic light goes to it, and any other press there moves the window
(`performWindowDragWithEvent:`) or, on a double click, zooms or minimises it. AppKit's resize margin
overlaps that row (its frame view claims a few points around each edge and a larger diagonal zone at the
corners), and the monitor runs before AppKit's dispatch. So the monitor first asks AppKit: when the
window's frame view returns itself from `hitTest:` at the press, the press is in AppKit's resize margin
and is passed on unchanged, and AppKit resizes with all its own behaviour (the minimum size, 640 × 420
points; the opposite edge fixed; Option for a symmetric resize; a double click on an edge). The margin is
AppKit's, not a constant of IDEiL's, so it follows the system's; in full screen the monitor does nothing.
Nothing else in the app moves the window: the native view's `mouseDownCanMoveWindow` is NO and
`movableByWindowBackground` is off. The title row's controls are the Lean side's `PxTitle.noDrag`
rectangles. `IDEIL_GUI_LIVE_LOG=1` logs each decision (`title press <x> <y> margin|control|double|drag`).

### A live frame for every size

The native view calls one hook after each size AppKit sets during its live-resize loop
(`setFrameSize:`) and after each change of backing scale (a display with another scale): the view's
resized hook (`ideil_native_set_resized`), which `ideil_gui_live_attach` in `c/ideil_gui_nwin.m` sets
to the live frame (`c/ideil_gui_live.m`). The view has its new size when the hook runs; the Metal
backend's window texture follows the view's new pixel size at the frame's start, and the live layer's
copy reads that texture (`docs/design/native-view.md`).

**The Lean thread draws it.** The callback runs on the main thread inside the event poll, a job the Lean
thread is waiting for in `ideil_gui_on_main`. Calling Lean from the main thread would put the Lean
thread's objects on another thread. Instead the main thread sets a request and waits
(`ideil_gui_live_serve`); the Lean thread, waiting in `ideil_gui_on_main`, takes it and runs the closure
the backend stored (`Backend.setLiveHook` → `IdeilGui.liveResize`). Its drawing calls come back to the
main thread through a second job slot, which the main thread runs from inside the hook, and the closure
returns. Lean objects stay on the Lean thread and drawing calls on the main thread, as everywhere else.
The poll's own frame has already been presented, so the backend's state is between frames. A nested resize during
a live frame is ignored, and the request times out after 100 ms as a guard.

**What a live frame does.** It polls nothing, reads no input (a queued key stays queued), and runs no
reducer step, command, engine poll or formula request. It lays the state last drawn (`liveShown`, which
the loop publishes only around the poll) out at the new size exactly as the resize event will (the
geometry sync, the reducer's pure `resize`, `prepareFrame`, `syncTabScroll`, the same `screenOf` as
`present`), draws it whole and moves the web views. It keeps nothing but the web views' positions
(`liveAfter`); the loop's next frame repaints everything and handles the real resize event once, so a
live frame and the frame after the drag agree (the editor's scroll on a resize: `scrolling.md`).

**Resizes outside the poll.** A menu item chosen through Accessibility (Window ▸ Zoom from the menu bar,
as the instrument chooses it) is performed where the main run loop next runs, which is mostly the loop's
idle wait. The idle wait therefore serves live frames as the poll does (`c/ideil_gui_idle.m` marks it;
`present` publishes the state last drawn there and asks the next step to poll and repaint). A size set
from a script or an Accessibility size change only wakes the loop, whose next frame draws it. AppKit's
animated zoom runs through the live-frame path; `toggleFullScreen:` resizes once, at the end of the
system's own animation, whose last snapshot is then the frame drawn for the full-screen size.

### Presenting a live frame in the resize transaction

A present of the view's Metal layer is shown by the window server on its own, while the window's new
frame is shown with AppKit's Core Animation transaction for the resize, one or more refreshes later. A
live frame is therefore not presented. It is composed as every frame is into the window's texture,
drawn (one quad, alpha 1) into a texture backed by an IOSurface, the GPU is waited for (the drawing
interface's `ideil_r_readback_surface`, `c/ideil_r_metal_read.m`), and the surface is set as the
contents of a layer inserted at the bottom of the view's layer: above the view's own contents, below the
web views' layers, with implicit animations off, `contentsGravity` top-left and
`masksToBounds` (`c/ideil_gui_livelayer.m`). The property change joins the implicit transaction AppKit
commits with the window's new geometry, so the window server shows the frame and the size together, and
the web views, which AppKit resizes in the same transaction, agree with the content around them. If a
mismatch ever happened it would be a crop pinned to the top-left, never a scale.

**A new surface for every live frame.** The window server composes a surface's pixels as they are when
it composes, including pixels drawn after the commit that set it, and a commit can take several
refreshes to reach the screen. A surface drawn again could therefore show a later frame ahead of its
window size. So each live frame gets a new surface of its size that is never drawn again; IDEiL releases
its reference two frames later, and the window server keeps its own while it needs it. No surface is kept
between drags.

**Alpha.** The drawing interface blends the alpha channel too, so the composed frame's alpha is below 1
at anti-aliased edges, and layer contents are composited as premultiplied over what lies below them. The
copy into the surface writes alpha 1 (the opaque pipeline), so text is drawn with the same weight in the
layer as in an ordinary frame.

**After the drag.** The loop's first presented frame after the resize is followed 50 ms later by the
layer's removal, unless a live frame came since (`ideil_gui_livelayer_swapped`, called after the loop's
present in `c/ideil_gui_trace.c`; logged as `live layer dropped`). At rest the layer holds no image.
`IDEIL_GUI_LIVE=swap` presents live frames through the drawable instead (the measure's control), and
`IDEIL_GUI_LIVE=off` installs no hook.

### A live frame inside one refresh

A live frame does not wait for the pace: AppKit's live-resize loop, which calls the live hook after each
size change, sets the rate of live frames. The display link and the timer of `frame-pacing.md` pace only
the loop's own frames, the frame after the resize among them.

Three parts of the frame's cost are designed for this:

- **One vertex buffer a flush** (`c/ideil_r_metal_enc.m`): every primitive of the frame, rounded
  shapes and clips among them, is recorded into one array, which the flush copies into one new vertex
  buffer and encodes as one command buffer, so a clip or a box never flushes on its own.
- **Cell writes in place** (`Screen.set`): the row is taken out of the grid, and the grid out of the
  screen, before each write, so a row filled cell by cell is written in place in linear time rather than
  copied on every write.
- **Queued cell runs** (`c/ideil_gui_runq.c`): text runs are copied into a queue on the Lean thread and
  drawn by the main thread before the next job it runs, and the chrome ops are kept in Lean and handed
  over as the frame's primitive bytes without a hand-off (only the composition reads them, inside the
  job the Lean thread waits for), so a live frame makes about ten main-thread hand-offs.

### The flicker instrument

The parity rows read the app's own layout on hidden windows, and the in-process checks take sparse
captures of the window's surface; neither sees what the window server composes on the display. The
instrument drags the window edge the way a hand does and records the display.

**The drag** (`scripts/mac-drive.sh edgedrag`) posts mouse events at the HID event tap (`CGEventPost`),
so the window server routes the press as it routes a hand's and the pointer moves on screen. A press
posted to the process (`CGEventPostToPid`) does not start AppKit's live resize, and the in-process drag
(`IDEIL_GUI_INJECT` `drag` lines, `c/ideil_gui_inject3.m`) is a test hook the window server never sees.
Because this is real input on the user's display, `edgedrag` has stronger guards than the other verbs:
only inside `scripts/gui-lock.sh run`; only after 2 s without mouse or keyboard use; the pinned process
frontmost before every event; the topmost window of any layer at the press the process's own (banners,
menus and other apps' windows refuse it); at most 10 s and 1,500 points from the press; mouse events
only; the release posted on every exit path (the helper's `finally`, the script's EXIT trap after a kill
or an interrupt, the helper stopped after 15 s); the pointer put back; and a target guard that refuses
the user's product bundle. `mac-drive.sh selftest` checks the dry run, the refusals and the release after
an interrupted drag; `docs/QA-GUI.md` ("Safety", item 7) records the exception.

**The recording** (`tests/tools/wincap`, Swift, since ScreenCaptureKit has no C interface; test-only,
never linked into the product): by default the display's region around the window, with only IDEiL's
windows drawn and every other pixel magenta (so the window's rectangle is found in each frame), at the
display's refresh rate. That is what the window server composed, where a surface drawn for one size can
be shown in a frame of another. `--mode window` records the window's own surface, for comparison.

**The measure** (`tests/gui/flicker_measure.py`, with numpy for the cross-correlation over millions of
pixel products a frame). Every length is in points on any display (a frame of a display with a backing
scale above 1 is reduced by it first), measured relative to the window's top-left corner found in each
frame. A frame is affected when it shows any of these:

- **jump**: a patch of side-bar or editor text moves more than 1 point between frames, less what the
  layout trace says the layout moved;
- **stretch**: the text patches imply a scale that moves a field's ends apart by 1 point or more;
- **pane**: a pane edge away from where the layout trace puts it, or moving against the drag;
- **corner**: chrome pinned to the window's bottom-left or top-right more than 1 point from its corner
  (a frame drawn for another size shown cropped, or with a strip);
- **lost**: fewer than half of the text patches inside the window found (an empty or half-drawn frame);
- **strip**: a near-black band along an edge;
- **weight shift**: a frame at the final size shown before the layer is dropped that differs from the
  ordinary frame of that size after it.

Text patches are chosen in the last frame before the drag and found again in every frame by normalised
cross-correlation to a tenth of a pixel. The page's own edges in a web tab, and the system's full-screen
transition, are counted apart. Each symptom has a planted fault in the measure's self-test. The runner
records; the measure reports; the pass bar (no affected frame) is applied by `flicker_check.sh`.

### The permanent checks

- `tests/gui/flicker_check.sh`, in the acceptance's locked tail: real drags of the product's window edge
  on the display (the six drag kinds, right edge, bottom edge and corner at 300 and 1,500 points a
  second, with one Lean file and with a split, the panel and the side bar; the left and top edges and the
  other three corners; Window ▸ Zoom out and back), recorded and measured, not one affected frame
  allowed; then the control, two drags with `IDEIL_GUI_LIVE=swap`, of which at least one must be
  affected, so a blind instrument fails. Without a display or the Screen Recording permission it prints
  `flicker: SKIPPED (<why>)`. It refuses the user's product bundle and an installed app as its binary.
- `tests/gui/live_present_check.sh`, on hidden instances (no lock): every live frame of an in-process
  live resize logs `p=layer`, the window takes the drag's size, the layer is dropped after the drag, the
  control logs `p=swap`, and a zoom performed from the main run loop draws layered live frames. Each
  case needs one live frame at least: an animation of a fixed length presents fewer frames on a loaded
  machine, so their number is no check.
- `tests/gui/live_resize_check.sh`, in-process drags under the GUI lock: the eight zones (a press 1 to 2
  points inside each edge and corner, dragged 40 points out and back, the opposite edges fixed, inside
  AppKit's live resize, not taken as a title-row drag), the minimum size from the top-left, a title-row
  press as a window drag, the pacing of a bottom-right drag with events 4 ms apart (at least three
  quarters of the display's rate and 70 % of intervals one refresh long), and size-probe captures
  (`IDEIL_GUI_LIVE_MARK=1`, `tests/gui/resize_probe.py`).

## Alternatives considered

- **Calling the Lean closure on the main thread**: Lean objects across threads; the hand-off makes it
  unnecessary. **`NSWindowDidResizeNotification` as the hook**: it comes after the view's own size
  change, whose hook is ordered with the resize.
- **Redrawing the last frame unscaled** as a fallback: not needed.
- **Drawing from the window-refresh callback, from AppKit's display pass**: no stretched frames, but
  about every other frame on screen showed the window without its content (45 % of frames lost).
- **Waiting for the GPU around the swap** (OpenGL's `glFinish` before and after, measured on an OpenGL
  surface): no change.
- **Top-left gravity on the view's own layer** (measured on the OpenGL surface): no frame scaled, but
  frames drawn for the next size were shown cropped into the old window.
- **Three or six surfaces in turn** instead of a new one per frame: a surface still on its way to the
  screen was drawn again (41 to 105 affected frames in 12 drags with three; with six, none on a quiet
  machine and 3 in 18 drags at load 16).
- **`glFlush` instead of `glFinish`** (OpenGL), **`[CATransaction flush]` after setting the contents**
  (commits ahead of AppKit's geometry), **`preservesContentDuringLiveResize = NO`**, **a redraw policy of Never
  during the drag**, **pinning the live layer's autoresizing mask**: no gain or worse.
- **An IOSurface format without alpha**, or a separate alpha blend function (touches every draw call),
  instead of writing alpha 1 in the copy.
- **Presenting the drawable in the resize transaction** (`presentsWithTransaction` on the Metal layer
  during a live resize, with the drawable sized on `viewWillStartLiveResize`): it would drop the copy
  into a surface (about 1 ms a live frame) and the live layer. Not taken: the live layer is what the
  flicker instrument measured with no affected frame on Metal (below), and the live frames are within
  the refresh without it (M1, below).
- **Lowering the work during a drag** (skipping panes or the web tab): with the batch, the in-place cell
  writes and the run queue a full live frame fits the refresh, so nothing degrades.
- **Recording the window's surface** (the single-window filter, `screencapture -l` in a loop): it shows
  what the app drew, not what the screen shows, and the loop is too slow for every refresh.
- **Posting the drag to the process, or in-process**: the first does not start a live resize; the second
  is not the drag a hand makes.

## Measurements

Where a figure below names no machine or no date, it was not recorded.

The full tables are in `docs/measurements/live-resize-flicker.md`.

**The display, real drags, on an OpenGL surface** (the same live layer, filled by an OpenGL blit; a
5120 × 2880-pixel display shown as 2560 × 1440 points at 2×, 60 Hz; the product bundle built by
`scripts/bundle-app.sh`; real drags through `edgedrag`, recorded with `wincap` at
every refresh and measured by `flicker_measure.py`; 15 November 2026, load average 5 to 12):

| Set | Drags affected | Frames affected |
|---|---|---|
| one Lean file, six drag kinds × 10 | 0/60 | 0/5,697 |
| split, panel, web, full, six kinds × 2 each | 0/48 | 0/4,557 |
| eleven motion profiles × 3 | 0/33 | 0/3,555 |
| left and top edges and three corners, slow and fast × 2 | 0/20 | 0/2,080 |
| a slow-start ramp × 30 | 0/30 | 0/2,879 |
| Window ▸ Zoom, out and back × 10 | 0/20 | 0/594 |
| View ▸ Enter / Exit Full Screen × 3 | 0/6 | 0/60 |
| **all** | **0/217** | **0/19,422** |
| control `IDEIL_GUI_LIVE=swap`, six kinds | 6/6 | 535/571 |
| control `IDEIL_GUI_LIVE=swap`, zoom | 2/2 | 36/59 |

The web tab's own page painting (10 frames) and the system's full-screen transition (189 frames) are
counted apart. `flicker_check.sh` on the same bundle: 25 drags, 2,187 frames, 0 affected; control 2 of 2
drags affected. Without the alpha set to 1, 10 of 12 drags had 4 to 6 weight-shift frames (mean
difference over edge pixels 6.3 levels of 255); with it, none in 12 (0.0).

**Resources** (on the OpenGL surface). Over 100 drags back to back (9,080 live frames as layer contents, 101 layer drops): resident
memory 253 MB at launch and 227 MB after drag 50, after drag 100 and 60 s later; the process's IOSurface
regions 51 to 64 MB (78 MB at launch); open files 58 throughout; at rest 0.07 s of CPU in 20 s. The copy,
the wait for the GPU and the new surface cost 1.1 ms a live frame (0.5 ms with reused surfaces), inside a
live frame of 5 to 7 ms; live frames come one per refresh, 60 a second at 60 Hz. Where a live frame is
itself costly the resize slows: in the theme designer (18 ms frames, 45 to 48 a second) and in a window
near the display's size (15 to 16 ms, 53 to 59 a second), of which the composition of the stored drawing
operations takes 11 to 12 and 9 to 10 ms.

**The native view and Metal, real drags** (`flicker_check.sh` on the GUI, 2 December 2026, the built-in
display at 2560 × 1440 points, 2×): 25 drags, 2,191 frames, 0 affected; the control 2 of 2 drags
affected (`live-resize-flicker.md`, "The Metal backend").

**The live frames' rate (M1)** (`scripts/parity.sh`, the resize scenarios of
`tests/parity/ideil/feel.sh`: a hidden window shrunk by `anim` steps 8 ms apart, at 1 pixel a point;
M2 Ultra, 2 December 2026, load averages 4 to 9). The hook's steps are on a grid of absolute times
(`c/ideil_gui_inject3.m`), so a live frame's own time is not added to the next gap; then each step
gives one live frame, and the rate is the steps' rate: 125.4 to 126.0 live frames a second on the
native view and Metal, with the caret at column 5 and at column 200, every interval within one
refresh. The live frame takes 4.3 to 6.4 ms (median; `IDEIL_GUI_LIVE_LOG=1`), of which 0.1 to 0.2 ms
are the composition and flush and 0.9 to 1.1 ms the copy into the surface. With steps 2 ms apart (as
fast as frames can come) Metal gives 134 to 154 live frames a second, the same app on the OpenGL
surface 109 to 127.

**The frame's parts on the OpenGL surface** (`IDEIL_GUI_LIVE_LOG=1`, a 1000 × 800-point window, the
number of rlgl's batch buffers varied): compose and
flush 1.6 to 1.8 ms with 16 batch buffers, 4.2 ms with 4, 9.0 to 9.4 ms with one; the live frame's layout
with two groups, a web tab and the panel at 2240 × 1115 points 1.4 ms with the in-place cell writes
(14.5 to 14.9 ms when each write copied its row); about ten hand-offs a live frame with the run queue
(about 440 without). Filling a 400 × 150 grid cell by cell: under 10 ms of CPU (40 ms when each write
copied its row).

## What is tested and what is proved

Nothing here is proved; the presentation is a property of the window server's composition, checked on
the display.

- `tests/gui/flicker_check.sh` (with `flicker_run.sh`, `flicker_measure.py --self-test`): real drags on
  the display, zero affected frames, a control that must be affected.
- `tests/gui/live_present_check.sh`: how each live frame is presented, on hidden instances.
- `tests/gui/live_resize_check.sh`: the eight resize zones, the minimum size, the title-row drag, the pacing,
  the size-probe captures.
- `LeanTests/LiveResize.lean`: a live frame lays the shown state out at the new size and only draws (no
  input read, no update), successive live frames draw what a normal frame at the last size draws, the next
  frame repaints everything, a web view follows the live frame, the cell GUI resizes its grid.
- `LeanTests/WindowResizeDrag.lean`: the title row's no-drag rectangles at three window sizes including
  the minimum, and `Screen.set` writing in place in linear time.
- `LeanTests/ResizeMonotonic.lean`: every pane edge stays or follows the window's bottom edge by points
  during a vertical resize.
- `LeanTests/FramePace.lean`: a resize inside the poll draws a live frame and then the step's frame at the
  new size.

## Known limits

- **The instrument needs a display and the Screen Recording permission**; without them
  `flicker_check.sh` is skipped, not passed. It uses real input and runs only under the GUI lock with the
  user away from the mouse and keyboard.
- The in-process checks do not exercise the window server's routing of a physical press at the edge or a
  physical title-row drag (the window server follows the real pointer); the `edgedrag` recordings do the
  former, and Option-drag and a double click on an edge are left to AppKit and not measured.
- Moving the window to a display with another backing scale goes through the view's backing-scale
  change, the same hook; it is not exercised by a test.
- Where a live frame takes longer than a refresh (the theme designer, a window near the display's size)
  the window follows the pointer at a lower rate; the composition of the stored drawing operations is
  most of that frame.
- The full-screen transition is the system's animation of snapshots, counted apart by the measure.
