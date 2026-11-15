# WP8-R8-I2: live frames presented in the window's resize transaction

The resize flicker (`docs/qa/round8/flicker/BASELINE.md`: 152 of 155 drags and 82 % of frames affected on
the owner's display) is fixed by presenting each live frame as the contents of a Core Animation layer set
inside AppKit's resize transaction, a new IOSurface for every live frame, instead of swapping the GL view's
surface. New Objective-C: `c/ideil_gui_livelayer.m` (90 lines); `c/ideil_gui_live.m` calls it and logs how
each live frame was presented; `c/ideil_gui_trace.c` tells it when the loop has swapped. The measurements
behind every step are in `docs/qa/round8/flicker/RESULT.md`; the brief's ladder was climbed in order and
each rung measured with the same instrument on the same display on the same day.

## Why not without Objective-C (rung a)

The windowing library (GLFW 3.4 inside the installed raylib 6.2, read from its disassembly: there is no
source on this machine) creates a layer-backed `GLFWContentView` that wants `updateLayer`; its
`windowDidResize:` calls `[NSOpenGLContext update]` and then the framebuffer-size and window-size callbacks,
and its `updateLayer` and `drawRect:` call `update` again and then the window-refresh callback. So the
library's own idea is that an application draws in the refresh callback, from AppKit's display pass.

- **Draw from the refresh callback** (no live frame in the size callback while AppKit's live resize runs):
  no more stretched frames, but every other frame on screen is the empty window (only the title bar's
  own controls on the window's background): 45 % of frames with the content lost.
- **Block on the GPU around the swap** (`glFinish` before and after; the swap interval is already 1): no
  change (stretched frames 68-95 %).
- **Both**: as the refresh callback alone.
- **Layer gravity top-left on the GL view** (one property, so Objective-C after all, tried as rung b alone):
  no frame scaled any more, but the mismatch stays: the frame drawn for the next size cropped into the old
  window, the status bar and the right-hand chrome off their corners in most frames (the measure had to
  learn to see crops for this; below).

The cause is that the GL surface's swap reaches the window server outside the transaction that carries the
window's new size. Nothing reachable from C puts it inside; Metal's `presentsWithTransaction` does exactly
this for a Metal layer, and the OpenGL equivalent is to hand the window server a surface as layer contents.

## The fix (rungs b and c together)

The live frame is composed as before into the default framebuffer, copied (one blit, rows flipped) into an
IOSurface-backed texture, the GPU waited for (`glFinish`), and the surface set as the contents of a layer
inserted at the bottom of the GL view's layer (so above the GL surface and below the web views' layers),
with implicit animations off, `contentsGravity` top-left and `masksToBounds`. The property changes join the
implicit transaction AppKit commits with the window's new geometry, so the window server shows both
together, and the web views, which AppKit resizes in that same transaction, agree with the content around
them (rung c falls out of this). The GL surface is not swapped during live resize (a swap would show the
new size's frame stretched into the old window at the drag's start). After the resize, the loop's first
swapped frame is followed 50 ms later by the layer's removal, unless a live frame came since.

**A new surface for every frame.** With three surfaces in turn 3 % of frames were still affected: the
frame for the next size appeared one refresh before its window size, cropped. The window server composes a
surface's pixels as they are at composition time, including pixels drawn after the commit that set it,
and a commit takes two to four refreshes to reach the screen (the trace's live-frame ends against the
recorder's display times: median 39 ms); `IOSurfaceIsInUse` does not report the window server's pending
use. Redrawing a surface still on its way showed its new pixels early; the affected frames were exactly
those shown sooner than usual (median 24 ms against 39). Six surfaces in turn took twelve quiet drags to
zero, but at load 16 the window server stalled for more than five frames and a surface it still held was
drawn again (three frames, the content exactly six size steps ahead). So each live frame gets a new
surface of its size that is never drawn again; ours is released two frames later and the window server
keeps its own reference while it needs it. Cost: 1.1 ms a frame for the copy, the wait for the GPU and the
new surface (0.5 ms with reused surfaces), inside a 5-7 ms live frame. No surface is kept between drags.

## Alternatives tried and rejected

| Tried | Affected frames, 12 drags (same day, same display) | Why rejected |
|---|---|---|
| three surfaces in turn | 41 (quiet) to 105 (under load) | a surface still on its way was redrawn |
| six surfaces in turn | 0 (quiet); 3 in 18 drags at load 16 | the same, during a long stall of the window server |
| the GL view's own layer gravity top-left (no live layer) | 68-94 % of frames | crops instead of scaling, still mismatched |
| the docked web view's autoresizing off | no change in the web scenario | its pale strip is WebKit's own painting, not AppKit's resize |
| the live layer's autoresizing mask pinned top-left | no change (display and window modes) | not needed |
| `glFlush` instead of `glFinish` | 142 | an unfinished surface may be shown, and no gain |
| `[CATransaction flush]` after setting the contents | 177 | commits ahead of AppKit's geometry |
| `preservesContentDuringLiveResize = NO` | 67 | no effect on the residue |
| GL view redraw policy Never during the drag | 92 | no effect on the residue |

Not tried: rendering with Metal (raylib renders with OpenGL); patching or vendoring GLFW (excluded by the
brief); method replacement (not needed: everything is done from the application's side on the view and
layer GLFW creates); a cheaper live frame or render-texture slack (rung d: the live frames already come one
per refresh at 60 Hz, 7 ms each, and nothing left to fix pointed at them).

## The measure learned two symptoms

The baseline's measure looked at text anchors near the top-left, the content's scale and pane edges. A
crop instead of a scale, and an empty frame, passed it unseen (the refresh-callback rung reported zero
affected frames while half its frames were empty). `tests/gui/flicker_measure.py` now also follows chrome
pinned to the window's bottom-left and top-right corners (the corner symptom) and counts frames whose
anchors are mostly lost (content lost); both are in its self-test with a planted fault. Detector artefacts
were fixed, each shown with frames whose pixels did not move: a one-point line's two edges of equal
strength named differently from frame to frame (now named by their run); a pane edge's movement taken
across a frame in which it was not found; the tracker jumping to a page's text lines or to a second
strong line 5 points away (now the nearest strong edge); an edge pinned to the window's bottom moving
more than the 40-point search in one fast step (now searched where the resize moves it). In the `web`
scenario the horizontal edges inside the page are WebKit's to paint and are counted apart. No threshold
changed.

## The proof that stays

`tests/gui/flicker_check.sh` (the acceptance's locked tail, row `flicker`): eighteen real drags of the
product's window edge, zero affected frames required, plus two drags with `IDEIL_GUI_LIVE=swap` (the old
present) of which at least one must be affected, so a blind instrument fails; `SKIPPED (<why>)` without a
display or the Screen Recording permission. `tests/gui/live_present_check.sh` (gui-smoke's `live_present`,
hidden): every live frame of an in-process live resize logs `p=layer`, the layer is dropped after the drag,
and the control logs `p=swap`.

## The residue the independent check found (R8-I2b)

**Text bolder while the layer is shown (R8-QAI2-01).** The cause was alpha, not colour: raylib blends
with the alpha channel too, so the composed frame's alpha is below 1 at every anti-aliased edge, and the
window server composites a layer's IOSurface contents as premultiplied over what lies below it (the GL
surface's last frame), which brightened exactly the edge pixels; the GL surface itself is opaque, so its
alpha is ignored. Measured with the flicker measure's weight-shift symptom (each frame at the final
size before the layer is dropped against the ordinary frame after it): before, 10 of 12 drags with 4-6
such frames, mean difference over edge pixels 6.3 levels of 255 and over flat pixels 0.02; with the
surface's alpha set to 1 after the copy (a colour-masked clear, four lines of GL in
`c/ideil_gui_livelayer.m`), 12 of 12 drags with none, edge and flat differences 0.0. Tagging the surface
or the layer with a colour space, the QA pass's first suspect, was not needed (flat colours were already
equal) and was not added. Alternatives not taken: an IOSurface format without alpha (Core Animation's
handling of it is not documented for layer contents), drawing with a separate alpha blend function in
raylib (touches every draw call).

**Zoom and full screen stretched (R8-QAI2-02).** The zoom animation already ran through the live-frame
path when its click came through the event poll (the in-process hook showed live frames inside it). A
menu item chosen through Accessibility, as the instrument chooses Window > Zoom, is performed where the
main run loop next runs, which is mostly the loop's idle wait, and there a size change only woke the
loop: about 20 frames of the old frame stretched, and five after entering full screen. The idle wait now
serves live frames as the poll does (`c/ideil_gui_idle.m` marks it, `IdeilGui.Loop.present` lays out
the state last drawn there, and asks the next step to poll and repaint): ten zooms each way and full
screen in and out, none stretched. Full screen's own animation (the system's crossfade of a snapshot
before and one after) is the system's, as in every app; its "after" snapshot is now the frame drawn for
the full-screen size. Alternatives not taken: observing the window's frame during the animation from a
notification (the size callback already fires at every step), disabling the animation (unlike any macOS
app).
