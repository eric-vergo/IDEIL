# Live-resize flicker

While the user drags IDEiL's window edge, AppKit asks the app for a frame of every new size (a
"live frame") and hands the window's new size to the window server in a Core Animation transaction.
If what the screen shows inside the window was drawn for another size, the user sees text that jumps,
text that stretches or blurs and then sharpens, and pane edges that jitter. IDEiL presents each live
frame as the contents of a layer set inside that same transaction, so the frame and the window's size
reach the screen together (the design: [`docs/design/live-resize.md`](../design/live-resize.md)).
This record gives the figures of that presentation, recorded on the display, and of the control,
`IDEIL_GUI_LIVE=swap`, which presents the frame at once, outside the transaction. The sections up to
"The Metal backend" were measured with the GUI drawn on an OpenGL surface (raylib), whose live frame
filled the same layer by an OpenGL blit; that section measures the native view and Metal.

## Set-up

- **Display**: 5120 × 2880 pixels shown as 2560 × 1440 points at 2×, 60 Hz. The record does not name
  the machine's model.
- **Build**: the product bundle, built by `scripts/bundle-app.sh`, its provenance checked.
- **Date**: November 2026; one-minute load average 5 to 12 during the series below.
- **Input**: real drags posted into the system's input stream (the path a hand's drag takes) by the
  guarded `scripts/mac-drive.sh edgedrag`, under the GUI lock; Window > Zoom and View > Enter / Exit
  Full Screen chosen in IDEiL's menu bar (`mac-drive.sh menu`).

## Method

`tests/gui/flicker_run.sh <binary> <out> <scenario> [<drag>...]` drags the window's edge and records
the screen around the window at every refresh with `tests/tools/wincap` (ScreenCaptureKit, only
IDEiL's windows drawn); it keeps the app's frame trace (`IDEIL_GUI_TRACE=1`,
`IDEIL_GUI_LIVE_LOG=1`: each live frame's window size, pane layout and timing on the recorder's
clock) beside each recording. `python3 -I tests/gui/flicker_measure.py --aggregate <rec>...` measures
the recordings; it refuses to put recordings from different display configurations together.

Every length is in points: a frame of a 2× display is reduced by its scale first. A frame is
**affected** when it shows any of:

| Symptom | What it is |
|---|---|
| jump | a patch of side-bar or editor text moves more than 1 point between frames, less what the layout itself moves |
| stretch | the text patches imply a scale that moves a field's ends apart by 1 point or more: content drawn for another size, scaled into this one |
| pane | a pane edge away from where the layout puts it for that size, or moving against the drag |
| corner | chrome pinned to the window's bottom-left (the status bar's start) or top-right (the title row's last controls) more than 1 point from its corner: a frame drawn for another size, cropped |
| lost | fewer than half of the text patches inside the window found: an empty or half-drawn frame |
| strip | a near-black band along an edge |
| weight | the frame at the final size shown before the layer goes differs in the weight of its text from the ordinary frame of that size |

Each symptom has a planted fault in the measure's self-test (`flicker_measure.py --self-test`).
Frames of a web page's own painting (the strip a growing web view newly shows, before the page paints
it) and the frames of full screen's own transition animation are counted apart; the web view's outer
frame still counts.

Scenarios: `lean` (one Lean file and the side bar), `split` (two editor groups), `panel` (the panel
open), `web` (a web tab: Help > Documentation), `full` (split, panel and side bar). Drag kinds: the
right edge, the bottom edge and the bottom-right corner, each at 300 and 1500 points a second, out
and back; with `FLICKER_EDGES=all` also the left and top edges and the other three corners. Motion
profiles: constant speed, linear ramps up and down, an abrupt step, stop-and-go, a sine speed,
direction reversals and seeded random walks of the speed.

## Figures

| Set | Drags affected | Frames affected | Page painting (apart) | System transition (apart) |
|---|---|---|---|---|
| `lean`, six kinds × 10 | 0/60 | 0/5,697 | 0 | 0 |
| `split`, `panel`, `web`, `full`, six kinds × 2 each | 0/48 | 0/4,557 | 10 (web) | 0 |
| eleven motion profiles × 3 | 0/33 | 0/3,555 | 0 | 0 |
| the left and top edges and the other three corners, slow and fast × 2 | 0/20 | 0/2,080 | 0 | 0 |
| a slow start ramp × 30 | 0/30 | 0/2,879 | 0 | 0 |
| Window > Zoom, out and back × 10 | 0/20 | 0/594 | 0 | 0 |
| View > Enter / Exit Full Screen × 3 | 0/6 | 0/60 | 0 | 189 |
| **all** | **0/217** | **0/19,422** | | |
| control `IDEIL_GUI_LIVE=swap`, six kinds | 6/6 | 535/571 | | |
| control `IDEIL_GUI_LIVE=swap`, zoom | 2/2 | 36/59 | | |

The control still flickers, so the instrument sees what it should. On a build that presented every
live frame by swapping (the control's design), over 155 recorded drags on the same display: 152
drags affected (98 %), 82 % of 15,213 frames; the largest text jump between two frames 72 points (a
fast bottom drag); content scaled by up to 30 %; the longest affected run 182 frames (3.1 s, a slow
corner drag). In those frames the window's frame on screen was two or three live frames older than
the content; every frame in which the two came from different live frames was affected.

`bash tests/gui/flicker_check.sh <binary>` on the same bundle: `flicker: PASS (25 drags, 2187
frames, 0 affected; control 2 of 2 drags affected)`.

### Pacing and cost

| Figure | Value |
|---|---|
| live frames a second during the recorded drags | 59.2–60.5 |
| live frames one refresh apart | 95–100 % |
| in-process check (`tests/gui/live_resize_check.sh`) | 59.9 a second, all one refresh apart |
| a live frame | 5–7 ms of the 16.7 ms refresh |
| of it, a new surface for the frame (copy, wait for the GPU, a new surface) | 1.1 ms (0.5 ms with reused surfaces) |
| a live frame in the theme designer | 18 ms (45–48 a second): composition of the stored drawing operations 11–12 ms, the Lean side 3–5 ms, the present 1–2 ms |
| a live frame of a window near the display's size | 15–16 ms (53–59 a second): composition 9–10 ms |

Refreshes in which the window's size on screen does not change come and go between sessions with
the same build and with the control alike: 2.0 % of the refreshes inside the drags of the series
above (control 3.1 %), 20 % in an earlier session of the same day. Lined up with the app's trace and
the driver's log, every refresh slot of every drag had a live frame begun and a pointer event
posted, and no live frame took longer than a refresh.

### Memory over 100 drags back to back

| Figure | Value |
|---|---|
| live frames presented as layer contents | 9,080 |
| layer drops (one after every drag) | 101 |
| resident memory | 253 MB at launch; 227 MB after drag 50, after drag 100 and 60 s later |
| the process's IOSurface regions | 51–64 MB (78 MB at launch) |
| open files | 58 throughout |
| CPU at rest | 0.07 s in 20 s |

While a drag runs the app holds up to three surfaces of the window's backing size (about 24 MB each
for a 1500 × 1000 point window at 2×, 59 MB for a window filling this display); all go 50 ms after the
drag's first ordinary frame, so the layer holds no image at rest.

### The Metal backend

`bash tests/gui/flicker_check.sh <the GUI on the native view and Metal>`, the same set on the native
view and the Metal backend (the live frame copied into the live layer's IOSurface from the Metal window
texture), 2 December 2026, the built-in display reported at 2560 × 1440 points, 2×: 25 drags, 2,191
frames, 0 affected; the control (`IDEIL_GUI_LIVE=swap`, live frames presented through the drawable)
2 of 2 drags affected (38 of 40 and 185 of 187 frames). PASS.

The same check on the GUI with raylib and GLFW gone (`ideil-gui`, the native view and Metal as its only
window and backend), 2 December 2026, the same display: 25 drags, 2,189 frames, 0 affected; the control
2 of 2 drags affected. PASS.

## Design alternatives measured

Test builds of the alternatives, the same display, six drags per alternative (the six kinds once;
twelve to twenty-four for the later ones), with the measure above:

| Alternative | Frames affected |
|---|---|
| the live frame drawn from GLFW's window-refresh callback instead of the size callback | 25–47 % per kind: no frame scaled, but every other frame empty (lost) |
| the GPU waited for before and after the swap | 71–96 %: no change |
| the GL layer's contents gravity set to top-left | 68–94 %: no frame scaled, the frame for the next size cropped (corner) |
| the live frame as layer contents in the transaction, the GL surface still swapped | 2–7 %: the first frame of each drag |
| no swap during the drag, three surfaces used in turn | 0–9 % per kind: a frame one size step ahead, cropped |
| six surfaces in turn | none in twelve drags at low load; three frames in eighteen drags at load 16 |
| a new surface for every live frame (the design) | none, at load 21 |
| with three surfaces: `glFlush` instead of `glFinish`; the transaction committed at once; `preservesContentDuringLiveResize` off; the GL view's redraw policy off during the drag | 142, 177, 67 and 92 affected frames in twelve drags each |

## What the figures do not show

- A physical mouse or trackpad: the drags are posted into the system's input stream, with the
  profile's timing (one event every 8 ms), not a device's.
- A 120 Hz display or a display at 1× with this presentation; moving the window to a display of
  another scale during a drag; moving between spaces.
- The web page's own painting: the strip a growing web view newly shows can show the view's
  background for a frame before the page paints it; those frames are counted apart, not judged.
- `tests/gui/live_present_check.sh` checks, on hidden instances and with no lock, that every live
  frame of an in-process drag and of a zoom is presented as the layer's contents and that the layer
  is dropped afterwards; what the screen shows is measured only by the recordings above.
