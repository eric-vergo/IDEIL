# Resize flicker: the fix and its measurement

The flicker the owner sees while dragging IDEiL's window edge (`BASELINE.md`: text that jumps, text that
stretches or blurs and then sharpens, pane edges that jitter) is gone on the owner's display: over
@PASS_DRAGS@ recorded real drags of the product built from the fix (every drag kind ten times, every motion
profile three times, every scenario), **not one frame is affected**, against @BASE_SHARE@ of the frames
of the same drags on the product before the fix, recorded the same night on the same display. Live
resize keeps its pace (one live frame per refresh, 60 a second at 60 Hz), and an idle window costs
nothing more.

Display: the owner's, 5120 x 2880 pixels shown as 2560 x 1440 points at 2x, 60 Hz. The instrument:
`tests/gui/flicker_run.sh` (real drags through the guarded `mac-drive.sh edgedrag`, recorded with
`tests/tools/wincap` at every refresh) and `tests/gui/flicker_measure.py`. Bundles:
`/tmp/r8-i2-base.app` (main `b9e0db9d`, the product before the fix) and `/tmp/r8-i2-fix.app` (branch
`44fa41a8`, the product with the fix), both built in the batch's worktree by `scripts/bundle-app.sh`.
Recorded 14 and 15 November 2026 between 22:45 and 00:30, the machine shared with two other seats' work
(load average 4 to 16 during the recordings).

## What the measure counts

A frame is affected when it shows any of five things, each in points on any display:

- **jump**: a patch of side-bar or editor text moves more than 1 point between frames (less what the
  layout itself moves);
- **stretch**: the text patches imply a scale that moves a field's ends apart by 1 point or more (the
  content drawn for another size, scaled into this one);
- **pane**: a pane edge away from where the layout puts it, or moving against the drag;
- **corner** (new in this batch): chrome pinned to the window's bottom-left (the status bar's start) or
  top-right (the title row's last controls) more than 1 point away from its corner: a frame drawn for
  another size shown cropped, or with a strip;
- **lost** (new): fewer than half of the text patches inside the window found: an empty or half-drawn
  frame.

The two new symptoms were needed because a fix can turn a scale into a crop or an empty frame, which the
first three do not see; the refresh-callback rung below reported zero affected frames before they were
added, while half of its frames were empty. Both are in the measure's self-test with a planted fault.
Two artefacts of the edge detector were fixed (a one-point line's two equal edges named differently from
frame to frame, and an edge's movement taken across a frame where it was not found); no threshold
changed. The baseline recordings were measured again with this measure for the tables below.

## Before and after, per drag kind and scenario

@TABLE@

The largest text jump and the largest scale error are over the drags of the row; `corners off` and
`lost` count frames. `live frames/s` and `one refresh apart` are the app's own trace of the drag's live
frames: the pace of live resize, unchanged by the fix.

## The mechanism, in plain words

While the edge is dragged, AppKit runs its own loop: for every pointer movement it sets the window's new
size and asks the app for a frame of that size (IDEiL draws a "live frame"), then it hands the window's
new size to the window server as part of a Core Animation transaction, which takes one to three
refreshes to reach the screen. Before the fix, IDEiL's live frame went to the screen by swapping the GL
view's surface, which takes effect at once, outside that transaction. So for one to three refreshes the
screen showed the frame for the new size inside the window frame of an older size, and the GL view's
layer, whose contents gravity is "resize", scaled it to fit: text squeezed or stretched and blurred,
displaced the more the further from the window's top-left corner, then sharp again when the window
caught up.

![Before: frame 48 shows content drawn for a window 719 points tall squeezed into one 750 points tall](before-stretch.png)

The fix hands the frame to the window server inside the same transaction as the window's size. The live
frame is composed as before, copied into an IOSurface (a buffer the window server can show directly), and
that surface becomes the contents of a layer placed over the GL view's own contents and under the web
views; setting it joins the transaction AppKit is about to commit with the window's new size, so the
window server shows the two together. The GL surface itself is not swapped while the drag runs; after the
drag, once the app's ordinary frame is on screen, the layer goes away. The web views, which AppKit moves
in that same transaction, now agree with the content around them too.

![After: consecutive frames of a fast drag, each drawn for exactly its window size](after-fast.png)

One more thing had to be right: the window server shows a surface's pixels as they are when it composes
the screen, also pixels written after the transaction that set it, and a transaction takes two to four
refreshes to get there. With three surfaces used in turn, a surface still on its way was sometimes drawn
again, and the next frame appeared one refresh early, cropped into the old window: 41 to 177 affected
frames in twelve drags (3 % or less), always the status bar or the right-hand controls one size step off
for one frame.

![Three surfaces: frame 59 shows the next size's frame, its status bar cut off](three-surfaces-crop.png)

The frames shown early were exactly those that reached the screen sooner than usual (24 ms after the live
frame ended, against a median of 39 ms). With six surfaces a surface is drawn again only after five later
frames, and no frame has been affected since.

## The ladder, rung by rung

Six drags per rung (the six kinds once), the test build of the branch at each step, the same display;
`base` is the product before the fix (three drags per kind).

@RUNGS@

- **Rung a, without Objective-C.** `e1`: the live frame drawn from GLFW's window-refresh callback (called
  from AppKit's display pass inside the transaction, which is what the library intends) instead of the
  size callback: no frame is scaled any more, but every other frame is the empty window (lost). `e2`:
  the GPU waited for before and after the swap (the swap interval was already 1): no change. `e3`: both:
  as `e1`. None reaches the pass bar; the swap cannot be put inside the transaction from C.
- **Rung b, the stretch.** `e4`: the GL layer's gravity set to top-left (one property): no frame scaled,
  but the frame drawn for the next size cropped into the old window in 68-94 % of frames (corner).
- **Rungs b and c, the transaction.** `e16`: the live frame as layer contents in the transaction, the GL
  surface still swapped: 2-7 % of frames (the first frame of each drag, where the swap showed through).
  `f1`: no swap during the drag, three surfaces: 0-10 % per kind (one step ahead, cropped). `n6`: six
  surfaces: none.
- **Rung d** (render-texture slack, a cheaper live frame) was not needed: live frames take 5-7 ms of a
  16.7 ms refresh and come one per refresh, and nothing affected pointed at them.

Also tried with three surfaces and rejected (twelve drags each): `glFlush` instead of `glFinish` (142
affected frames), committing the transaction at once with `[CATransaction flush]` (177), the window's
`preservesContentDuringLiveResize` off (67), the GL view's redraw policy off during the drag (92).
Decision and alternatives: `docs/decisions/WP8-R8-I2-live-present.md`.

## Drawn size against window size, frame by frame

In every recorded frame of the pass-bar drags the size the content was drawn for (from its scale, and from
where its corner chrome sits) is the window's size in that frame: scale 1 to within 0.0001 and corner
patches within 1 point of their corners. The window-surface recording (wincap's window mode) was not
repeated: the baseline showed the scaling in the window's own composition, and the display-region
recording used here is what the user sees.

## What remains

@REMAINS@
