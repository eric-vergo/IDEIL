# Resize flicker: the baseline

What the owner sees while dragging IDEiL's window edge, measured on round 7's product build (commit
`e6564ca2`, built in the batch's worktree by `scripts/bundle-app.sh`; the Reference from
`/tmp/lb2-books`, the generator from `/tmp/rok5`), on 14 November 2026. The instrument, how to run it and
what each figure means: `docs/QA-GUI.md` "Recording a real resize", the GUI testing chapter of the manual,
`docs/decisions/WP8-R8-I1-real-edge-drag.md`. Every figure below is in points (a frame of a 2x display is
reduced by its backing scale before it is measured). All the figures per drag kind and set are in
[`aggregates.txt`](aggregates.txt).

## Verdict

All three symptoms are reproduced, on both displays, for all three drag kinds (right edge, bottom edge,
bottom-right corner), slow and fast, in every scenario (a Lean file, a split, the panel, a web tab, all
together), in the product and in the test build, and under every motion profile tried.

| | the owner's display now | the earlier display |
|---|---|---|
| display | 5120 x 2880 px, 2560 x 1440 pt at 2x, 60 Hz | 2560 x 1440 px and pt at 1x, 120 Hz |
| drags recorded and measured | 155 | 36 |
| drags with at least one affected frame | **152 (98 %)** | **36 (100 %)** |
| frames affected | 82 % of 15,213 | 79 % of 6,301 |
| largest text jump between two frames | 72 pt (vertical, a fast bottom drag) | 29 pt |
| content scale off by up to | 30 % (frames squeezed into a frame 180 pt smaller) | 7 % |
| longest affected burst | 182 frames, 3.1 s (a slow corner drag) | 193 frames, 1.7 s |

The owner watched the scripted drags on his display between about 21:05 and 21:13 and saw the flicker "on
most of" them. The measure finds it on 98 % of the drags on that display and on all 16 of the
owner-witnessed drags it could measure (below): the measure counts at least what the eye sees.

## The three symptoms

**Text jumps sideways and up and down.** Patches of side-bar and editor text should not move at all: the
app's own layout trace keeps the editor's text x and the side bar's width fixed during these drags. On
screen they move by up to 72 pt between consecutive frames and back again (the "reversals"), in 66 % of a
slow corner drag's frames on the 5K display.

**Text stretches or blurs, then sharpens.** In the affected frames the whole content is a scaled copy:
the frame drawn for one window size is shown in a window frame of another, so the text is squeezed or
stretched (by 1-30 %) and resampled (its sharpness drops to 0.73-0.95 of the frame at rest), then the next
frame that matches is sharp again. The contact sheets (kept with the recordings, not in the repository: images under `docs/qa` stay out of it) show it:
the contact sheet of sheet-b-fast (frames 57-58: the frame drawn for a window 988 pt tall shown in
one 810 pt tall, the text lines 16 % closer; frame 59 back), the contact sheet of sheet-br-slow,
the contact sheet of sheet-r-fast. Each sheet is a timeline (text movement at the far end of the
anchor field, scale deviation x 1000, sharpness) and the worst frames between their neighbours, the
anchor's place at rest marked in red.

**Panes and the side bar jitter.** The side bar's edge, a split's divider and the panel's top move away
from where the layout puts them for that size, and back, hundreds of times a drag; they move with the
scaled content. On the owner's display, of the edge positions the layout trace names: 9,324 within 5 pt,
1,155 off by 5-10 pt, 169 by 10-15 pt, 29 by more (the largest, 36 pt, a fast right drag).

## Per drag kind, the owner's display

The product, one Lean file, the side bar, ten repetitions of each kind, recorded 21:10-21:20 (`any` is a
frame with at least one of the three symptoms; time share weights each frame by how long it was on
screen; the longest burst is the longest run of consecutive affected frames).

| kind | drags affected | frames: jump / stretch / pane / any | longest burst |
|---|---|---|---|
| right, 300 pt/s | 9/9 | 66 / 61 / 71 / 80 % | 155 frames, 2.7 s |
| right, 1500 pt/s | 9/9 | 63 / 50 / 66 / 70 % | 33 frames, 0.6 s |
| bottom, 300 pt/s | 10/10 | 68 / 72 / 84 / 91 % | 97 frames, 1.7 s |
| bottom, 1500 pt/s | 10/10 | 56 / 62 / 66 / 71 % | 21 frames, 0.4 s |
| corner, 300 pt/s | 10/10 | 69 / 75 / 90 / 95 % | 182 frames, 3.2 s |
| corner, 1500 pt/s | 9/9 | 60 / 70 / 77 / 80 % | 38 frames, 0.7 s |

Three of the sixty drags were not recorded (the owner used the Mac, `edgedrag` refused and retried after
the recording had ended; the runner now records afresh for every attempt).

**The owner-witnessed set**: `/tmp/r8-i1-5k/product/lean/` `r-slow-01`, `b-slow-01`, `b-fast-01`,
`br-slow-01`, `r-fast-02`, `b-slow-02`, `b-fast-02`, `br-slow-02`, `br-fast-02`, `r-slow-03`, `r-fast-03`,
`b-slow-03`, `b-fast-03`, `br-slow-03`, `br-fast-03`, `r-slow-04` (recorded 21:11-21:14; `r-fast-01`,
`br-fast-01` and `r-slow-02` of that stretch were not recorded): 16 of 16 affected, 71-95 % of their
frames. Kept in `/tmp/r8-i1-5k` (outside the repository, wiped by a restart).

Other scenarios on the same display, two repetitions of each kind (12 drags each): split 10/12 drags
affected (both fast bottom drags were clean: every frame showed content drawn for exactly its window
size), panel 12/12, all together 12/12, a web tab 12/12 (measured on the side bar, since a page reflows
with its width); the test build 11/12. A recording of the window's own surface (ScreenCaptureKit's
single-window capture) shows the same (2/2 drags, 79-89 % of frames): the scaling is in the window's own
layer composition, not something the display adds.

The earlier display (one drag of each kind and scenario, 36 drags): 36/36 affected, 62-89 % of frames
per kind.

## Motion profiles

`edgedrag` followed thirteen profiles on the corner and on the edges (`aggregates.txt`, set `aggC`, 38
drags): constant 300 and 1500 pt/s, linear ramps up (100 to 1500) and down, an abrupt step (200 to 1500),
stop-and-go (800 pt/s for 150 ms, still for 150 ms), a sine speed (800 +/- 700 at 2 Hz), three direction
reversals, and three seeded random walks of the speed ("human"). Every profile gave affected drags
(38/38); the share of affected frames was 83-94 % on the corner, 72-89 % on the bottom edge and 47-58 %
on the right edge, the lowest for stop-and-go and the ramp on the right edge, where the window catches up
while the pointer is still or slow.

## What the affected frames go with

Over every frame of the 57 owner's-display Lean drags (permutation tests, 2000 relabellings; the same
pattern holds in the profiles, the other scenarios and the earlier display):

| factor | frames | affected with / without | p |
|---|---|---|---|
| **the content on screen and the window's frame come from different live frames** | 3526 | **100 % / 61 %** | < 0.001 |
| the window's size is not the size the app last drew for | 4913 | 94 % / 15 % | < 0.001 |
| the drag turns within two frames | 177 | 98 % / 86 % | < 0.001 |
| the window's size changes fast (top quarter) | 1315 | 96 % / 83 % | < 0.001 |
| the window's size accelerates (top quarter) | 1263 | 96 % / 83 % | < 0.001 |
| the drag's first ten moving frames | 570 | 95 % / 85 % | < 0.001 |
| the pointer accelerates (top quarter; profiles set) | 1023 | 89 % / 85 % | 0.003 |
| the live frame took longer than a refresh | 30 | 90 % / 86 % | 0.62 |
| the live frame came over 1.5 refreshes after the one before | 33 | 73 % / 86 % | 0.04 (fewer) |

The pipeline, per frame, in live frames behind the app's newest (the content's size from its scale, the
window's size from the frame): the content on screen is almost always the app's newest or the one before
(ordinary double buffering), but the window's frame is two or three live frames older:

| content / window frame, live frames behind the newest | frames |
|---|---|
| 1 / 2 | 1986 |
| 1 / 1 (content right) | 1152 |
| 1 / 3 | 1063 |
| 0 / 0 (content right) | 412 |
| 1 / 4 | 222 |
| 0 / 2 | 123 |

At the start of every drag the app has drawn two or three live frames for larger sizes before the window
on screen has changed size at all (the first affected frames come before the first visible size change).

The owner's hunch (acceleration rather than speed) is one of the factors above: affected frames are a
little more frequent when the pointer or the window's size accelerates, but as much when the size merely
changes fast, and the effect of either is small beside the one that decides: whether the window's frame
and the content on screen are from the same live frame. How fast and how unevenly the size changes sets
how far apart the two sizes are, so it sets how bad an affected frame looks (the scale is the size step
over the size), not whether it is affected. Nothing points at the app's frame cost: live frames take 4-8
ms (the Lean side 1.5-2 ms, compose 1.5-3.6 ms, the swap 0.7-3 ms), one per refresh, and the few slow ones
are not more often affected.

## Causes, ranked, for the fix ladder

1. **The swap reaches the screen before the window's new frame does.** The live frame is drawn and
   swapped inside GLFW's size callback (`c/ideil_gui_live.m` `ideil_gui_present_only`, from
   `windowDidResize:`), so the GL surface takes the new size's image at once, while the window server
   applies the window's new geometry with AppKit's transaction, one to three refreshes later. Evidence:
   every frame in which the two differ is affected, 100 % against 61 % (the rest are the frames that jump
   back); the lag table above; the first affected frames come before the window has visibly changed size;
   the window-surface capture shows it too. Rung (a), the present synchronised with the resize step, is
   aimed at exactly this.
2. **The GL surface's layer scales whatever does not fit.** The layer dump (`FLICKER_LAYERDUMP=1`, the
   product, both displays): the content view `GLFWContentView` is backed by an `_NSOpenGLViewBackingLayer`
   with `contentsGravity=resize` (contents an `NSCGLSurface`), view placement 0 (scale axes
   independently), redraw policy 2 (during view resize), the window `preservesContentDuringLiveResize`.
   So each mismatch of cause 1 becomes a scaled, resampled image (the blur, and the text displacement
   that grows with the distance from the window's left and top edges) instead of a crop. A top-left
   gravity would keep the text in place and sharp in those frames, leaving a strip at the far edges; a
   cheap rung to try beside (a) (it needs a few lines that set a layer property, not a constant change).
3. **How much the size moves per frame** scales how bad an affected frame looks (the scale is step over
   size): a fast drag or a large AppKit step shows more. Not a cause to fix on its own; the measure of
   whether (1) is fixed.
4. **The web view follows the window, not the GL content.** `IdeilWebHost` and its `WKWebView` are
   subviews of the GL view with `autoresizingMask` width and height sizable (layer dump; set in
   `c/ideil_gui_webview.m`, `c/ideil_gui_webview2.m`), so AppKit resizes them in the window's own
   transaction while the GL content around them is the frame of another size: the page and the GL panes
   around it disagree in the affected frames. Rung (d) (the web-view order) once (1) is fixed.
5. **The canvas texture reload and the live frame's cost** (rungs b, c): no evidence that they matter
   for the flicker. Live frames fit one refresh at 60 and 120 Hz and frame cost does not go with affected
   frames. They may matter for smoothness on a larger window; measure them after (1).

## A pass bar for the fix

Baseline: 98 % of drags and 82 % of frames affected on the owner's display. The fix batch should show
**zero affected frames over at least 10 drags of each of the six kinds** (right, bottom, corner; 300 and
1500 pt/s), 60 drags, on the owner's display, plus three each of the motion profiles: if a fix only
lowered the per-drag rate, a residual rate of 7.4 % or more would show in 60 clean-looking drags with 99 %
probability ((1 - 0.074)^60 < 0.01); a fix that only cut the rate to a third of today's (33 % of drags)
would show in the 10 drags of any one kind with 98 % probability. The aggregate's own "pass bar N" (4 per
kind here, from the lower 95 % bound of the per-drag share) is the minimum that the baseline's rate alone
would have shown; 10 is chosen to also catch a partial fix. Run the same profiles and scenarios as here:

    FLICKER_REPEAT=10 bash tests/gui/flicker_run.sh dist/IDEiL.app/Contents/MacOS/IDEiL /tmp/<pkg>-flicker lean
    python3 -I tests/gui/flicker_measure.py --aggregate /tmp/<pkg>-flicker/lean/*/

and compare only with this baseline's owner's-display figures (the measure refuses to put recordings from
different display configurations together).

## What was not reproduced or not measured

- Nothing of the three symptoms failed to reproduce. The per-drag rate is not 100 %: a drag in which the
  window's frame and the content stay in step from the first frame is clean (two split drags, one test
  build drag): the owner's "intermittent".
- A physical mouse or trackpad: the drags are posted into the system's input stream through the window
  server, the path a hand's drag takes, but the pointer's own timing (a mouse's report rate) is the
  profile's, one event every 8 ms.
- Moving the window between displays mid-drag, full screen and zoom: not part of this baseline.
- The engine was off in these runs (no elaboration during the drags); the frame-cost factor shows the
  app's work does not decide, and the layer and present mechanism does not depend on it.
