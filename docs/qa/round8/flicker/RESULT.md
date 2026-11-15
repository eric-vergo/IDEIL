# Resize flicker: the fix and its measurement

The flicker the owner sees while dragging IDEiL's window edge (`BASELINE.md`: text that jumps, text that
stretches or blurs and then sharpens, pane edges that jitter) is gone on the owner's display: over
141 recorded real drags of the product built from the fix (every drag kind ten times, every motion
profile three times, every scenario), **not one frame is affected**, against 81 % (3,239 of 3,988) of the frames
of the same drags on the product before the fix, recorded the same night on the same display. Live
resize keeps its pace (one live frame per refresh, 60 a second at 60 Hz), and an idle window costs
nothing more.

Display: the owner's, 5120 x 2880 pixels shown as 2560 x 1440 points at 2x, 60 Hz. The instrument:
`tests/gui/flicker_run.sh` (real drags through the guarded `mac-drive.sh edgedrag`, recorded with
`tests/tools/wincap` at every refresh) and `tests/gui/flicker_measure.py`. Bundles:
`/tmp/r8-i2-base.app` (main `b9e0db9d`, the product before the fix) and `/tmp/r8-i2-final.app` (the
batch's branch with main merged, the final fix), both built in the batch's worktree by
`scripts/bundle-app.sh`. Recorded 14 and 15 November 2026 between 22:45 and 03:00, the machine shared
with two other seats' work and the batch's own measuring (load average 4 to 22 during the recordings).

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

| scenario | kind | before: drags affected | before: frames affected | before: largest jump (pt) | before: largest scale off | after: drags affected | after: frames affected | after: largest jump (pt) | after: largest scale off |
|---|---|---|---|---|---|---|---|---|---|
| lean | r-slow | 3/3 | 478/486 (98 %) | 11.4 | 1.5 % | 0/10 | 0/1617 (0 %) | 0.0 | 0.0 % |
| lean | r-fast | 3/3 | 110/119 (92 %) | 38.0 | 4.2 % | 0/10 | 0/399 (0 %) | 0.0 | 0.0 % |
| lean | b-slow | 3/3 | 289/313 (92 %) | 9.0 | 2.2 % | 0/10 | 0/1015 (0 %) | 0.0 | 0.0 % |
| lean | b-fast | 3/3 | 60/83 (72 %) | 18.6 | 4.6 % | 0/10 | 0/284 (0 %) | 0.0 | 0.0 % |
| lean | br-slow | 3/3 | 560/568 (99 %) | 11.4 | 1.4 % | 0/10 | 0/1880 (0 %) | 0.0 | 0.0 % |
| lean | br-fast | 3/3 | 128/136 (94 %) | 33.5 | 3.6 % | 0/10 | 0/458 (0 %) | 0.0 | 0.0 % |
| split | r-slow | 1/1 | 159/162 (98 %) | 7.7 | 1.2 % | 0/2 | 0/324 (0 %) | 0.0 | 0.0 % |
| split | r-fast | 1/1 | 36/39 (92 %) | 32.0 | 5.1 % | 0/2 | 0/80 (0 %) | 0.0 | 0.0 % |
| split | b-slow | 1/1 | 96/105 (91 %) | 7.5 | 1.9 % | 0/2 | 0/208 (0 %) | 0.0 | 0.0 % |
| split | b-fast | 1/1 | 21/29 (72 %) | 23.4 | 4.6 % | 0/2 | 0/57 (0 %) | 0.0 | 0.0 % |
| split | br-slow | 1/1 | 186/189 (98 %) | 6.7 | 1.1 % | 0/2 | 0/378 (0 %) | 0.0 | 0.0 % |
| split | br-fast | 1/1 | 42/46 (91 %) | 11.1 | 2.6 % | 0/2 | 0/92 (0 %) | 0.0 | 0.0 % |
| panel | r-slow | 1/1 | 17/162 (10 %) | 3.9 | 0.6 % | 0/2 | 0/324 (0 %) | 0.0 | 0.0 % |
| panel | r-fast | 1/1 | 37/40 (92 %) | 36.4 | 4.0 % | 0/2 | 0/80 (0 %) | 0.0 | 0.0 % |
| panel | b-slow | 1/1 | 44/104 (42 %) | 7.4 | 1.8 % | 0/2 | 0/209 (0 %) | 0.0 | 0.0 % |
| panel | b-fast | 1/1 | 20/28 (71 %) | 18.6 | 4.6 % | 0/2 | 0/57 (0 %) | 0.0 | 0.0 % |
| panel | br-slow | 1/1 | 187/190 (98 %) | 9.8 | 1.1 % | 0/2 | 0/380 (0 %) | 0.0 | 0.0 % |
| panel | br-fast | 1/1 | 43/46 (93 %) | 22.1 | 2.4 % | 0/2 | 0/90 (0 %) | 0.0 | 0.0 % |
| web | r-slow | 1/1 | 87/163 (53 %) | 2.1 | 1.4 % | 0/2 | 0/326 (0 %) | 0.0 | 0.2 % |
| web | r-fast | 1/1 | 37/40 (92 %) | 4.2 | 3.2 % | 0/2 | 0/81 (0 %) | 0.0 | 0.2 % |
| web | b-slow | 1/1 | 6/104 (6 %) | 2.5 | 1.4 % | 0/2 | 0/209 (0 %) | 0.0 | 0.2 % |
| web | b-fast | 1/1 | 21/29 (72 %) | 4.8 | 4.1 % | 0/2 | 0/56 (0 %) | 0.0 | 0.2 % |
| web | br-slow | 1/1 | 101/190 (53 %) | 1.3 | 1.2 % | 0/2 | 0/380 (0 %) | 0.0 | 0.2 % |
| web | br-fast | 1/1 | 42/45 (93 %) | 4.4 | 2.7 % | 0/2 | 0/92 (0 %) | 0.0 | 0.2 % |
| full | r-slow | 1/1 | 160/163 (98 %) | 6.7 | 1.1 % | 0/2 | 0/325 (0 %) | 0.0 | 0.0 % |
| full | r-fast | 1/1 | 38/41 (93 %) | 16.6 | 2.7 % | 0/2 | 0/80 (0 %) | 0.0 | 0.0 % |
| full | b-slow | 1/1 | 2/105 (2 %) | 2.1 | 0.5 % | 0/2 | 0/209 (0 %) | 0.0 | 0.0 % |
| full | b-fast | 1/1 | 2/27 (7 %) | 18.6 | 4.6 % | 0/2 | 0/57 (0 %) | 0.0 | 0.0 % |
| full | br-slow | 1/1 | 188/191 (98 %) | 5.5 | 0.9 % | 0/2 | 0/379 (0 %) | 0.0 | 0.0 % |
| full | br-fast | 1/1 | 42/45 (93 %) | 17.0 | 2.7 % | 0/2 | 0/91 (0 %) | 0.0 | 0.0 % |

Motion profiles, after (three drags each, one Lean file):

| profile | drags affected | frames affected | largest jump (pt) | largest scale off |
|---|---|---|---|---|
| b-human3 | 0/3 | 0/222 (0 %) | 0.0 | 0.0 % |
| br-human1 | 0/3 | 0/304 (0 %) | 0.0 | 0.0 % |
| br-human2 | 0/3 | 0/293 (0 %) | 0.0 | 0.0 % |
| br-rampdown | 0/3 | 0/341 (0 %) | 0.0 | 0.0 % |
| br-rampup | 0/3 | 0/334 (0 %) | 0.0 | 0.0 % |
| br-reversals | 0/3 | 0/291 (0 %) | 0.0 | 0.0 % |
| br-sine | 0/3 | 0/221 (0 %) | 0.0 | 0.0 % |
| br-step | 0/3 | 0/485 (0 %) | 0.0 | 0.0 % |
| br-stopgo | 0/3 | 0/415 (0 %) | 0.0 | 0.0 % |
| r-rampup | 0/3 | 0/289 (0 %) | 0.0 | 0.0 % |
| r-stopgo | 0/3 | 0/351 (0 %) | 0.0 | 0.0 % |

`before`: three drags per kind with one Lean file, one per kind in the other scenarios; `after`: ten per
kind with one Lean file, two per kind in the other scenarios. In the after set the largest scale error
anywhere is 0.25 % (in the web scenario, where only the side bar's short text field is followed: 0.17
point across it, under the 1-point threshold), and two frames of the web page's own painting were counted
apart (below). Live frames came at 59.2-60.5 a second and 95-100 % of them one refresh apart, before and
after alike.


## Frame pacing at 60 Hz

The display now runs at 60 Hz; the pace (`c/ideil_gui_pace.c`) reads the window's display's rate and
paced every run here to 60. Live resize, from the app's own trace of the recorded drags: 59.2-60.5 live
frames a second, 95-100 % of them one refresh apart, before and after the fix; the in-process check
(`tests/gui/a4_live_check.sh`): 59.9 a second, all one refresh apart. Scrolling (the feel set's
`wheel-stream`, 240 notches through GLFW's input on a hidden instance): 60.2 frames a second while the
view moves, all one refresh apart. The checks that assumed 120 Hz now take the display's rate: the a4
check's floor (three quarters of the rate, 45 at 60 Hz), the parity rows M1 and M2 (their floors scale
with the paced rate), the VS Code harness's one-refresh share (the measured rate).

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
frame ended, against a median of 39 ms). Six surfaces in turn made it rarer but not impossible: when the
window server stalled for more than five frames under heavy load, a surface it still held was drawn
again (the frame shown was exactly six size steps ahead). So every live frame now gets a new surface of
its size that is never drawn again; ours is released two frames later, and the window server keeps its
own reference as long as it needs the surface. It costs 1.1 ms a frame (copy, wait for the GPU, a new
surface) against 0.5 ms with reused surfaces, inside a live frame of 5-7 ms.

## The ladder, rung by rung

Six drags per rung (the six kinds once; twelve or twenty-four for the later rungs), the test build of
the branch at each step, the same display. `e1` and `e2` were measured before the edge detector's last
fixes (their frames were not kept), the rest with the final measure.

| set | scenario | kind | drags affected | frames affected | largest jump (pt) | largest scale off | corners off | lost | live frames/s | one refresh apart |
|---|---|---|---|---|---|---|---|---|---|---|
| e1 | lean | b-fast | 1/1 | 7/21 (33 %) | 0.0 | 0.0 % | 7 | 7 | 59.9 | 100 % |
| e1 | lean | b-slow | 1/1 | 45/60 (75 %) | 0.0 | 0.0 % | 45 | 45 | 60.0 | 100 % |
| e1 | lean | br-fast | 1/1 | 16/30 (53 %) | 0.0 | 0.0 % | 16 | 16 | 59.9 | 100 % |
| e1 | lean | br-slow | 1/1 | 89/101 (88 %) | 0.0 | 0.0 % | 89 | 89 | 60.0 | 100 % |
| e1 | lean | r-fast | 1/1 | 13/29 (45 %) | 0.0 | 0.0 % | 13 | 13 | 57.7 | 94 % |
| e1 | lean | r-slow | 1/1 | 74/88 (84 %) | 0.0 | 0.0 % | 74 | 74 | 60.0 | 100 % |
| e2 | lean | b-fast | 1/1 | 20/28 (71 %) | 25.2 | 4.6 % | 0 | 0 | 60.1 | 100 % |
| e2 | lean | b-slow | 1/1 | 95/104 (91 %) | 7.4 | 1.8 % | 0 | 0 | 60.0 | 100 % |
| e2 | lean | br-fast | 1/1 | 37/45 (82 %) | 22.1 | 2.9 % | 36 | 0 | 60.1 | 100 % |
| e2 | lean | br-slow | 1/1 | 181/189 (96 %) | 8.2 | 1.0 % | 164 | 0 | 60.0 | 100 % |
| e2 | lean | r-fast | 1/1 | 32/40 (80 %) | 38.0 | 4.2 % | 31 | 0 | 59.8 | 100 % |
| e2 | lean | r-slow | 1/1 | 153/161 (95 %) | 11.4 | 1.7 % | 144 | 0 | 60.0 | 100 % |
| e3 | lean | b-fast | 1/1 | 7/21 (33 %) | 0.0 | 0.0 % | 7 | 7 | 57.9 | 94 % |
| e3 | lean | b-slow | 1/1 | 45/59 (76 %) | 0.0 | 0.0 % | 45 | 45 | 60.0 | 100 % |
| e3 | lean | br-fast | 1/1 | 16/29 (55 %) | 0.0 | 0.0 % | 16 | 16 | 60.0 | 100 % |
| e3 | lean | br-slow | 1/1 | 90/101 (89 %) | 0.0 | 0.0 % | 90 | 90 | 60.0 | 100 % |
| e3 | lean | r-fast | 1/1 | 15/26 (58 %) | 0.0 | 0.0 % | 15 | 15 | 60.1 | 100 % |
| e3 | lean | r-slow | 1/1 | 74/88 (84 %) | 0.0 | 0.0 % | 74 | 74 | 60.0 | 100 % |
| e4 | lean | b-fast | 1/1 | 19/28 (68 %) | 0.0 | 0.0 % | 19 | 0 | 60.1 | 100 % |
| e4 | lean | b-slow | 1/1 | 95/104 (91 %) | 0.0 | 0.0 % | 94 | 0 | 60.0 | 100 % |
| e4 | lean | br-fast | 1/1 | 37/46 (80 %) | 0.0 | 0.0 % | 37 | 0 | 60.0 | 100 % |
| e4 | lean | br-slow | 1/1 | 177/189 (94 %) | 0.0 | 0.0 % | 177 | 0 | 60.1 | 100 % |
| e4 | lean | r-fast | 1/1 | 31/39 (79 %) | 0.0 | 0.0 % | 31 | 0 | 60.0 | 100 % |
| e4 | lean | r-slow | 1/1 | 152/162 (94 %) | 0.0 | 0.0 % | 152 | 0 | 60.0 | 100 % |
| e16 | lean | b-fast | 1/1 | 2/27 (7 %) | 18.6 | 4.6 % | 0 | 0 | 59.9 | 100 % |
| e16 | lean | b-slow | 1/1 | 2/103 (2 %) | 6.4 | 1.6 % | 0 | 0 | 60.1 | 100 % |
| e16 | lean | br-fast | 1/1 | 2/45 (4 %) | 24.9 | 2.7 % | 1 | 0 | 60.1 | 100 % |
| e16 | lean | br-slow | 1/1 | 4/189 (2 %) | 8.2 | 0.9 % | 3 | 0 | 60.0 | 100 % |
| e16 | lean | r-fast | 1/1 | 2/38 (5 %) | 28.8 | 3.2 % | 1 | 0 | 60.1 | 100 % |
| e16 | lean | r-slow | 1/1 | 3/159 (2 %) | 9.8 | 1.1 % | 2 | 0 | 59.2 | 99 % |
| f1 | lean | b-fast | 0/2 | 0/57 (0 %) | 0.0 | 0.0 % | 0 | 0 | 60.0 | 97 % |
| f1 | lean | b-slow | 1/2 | 1/205 (0 %) | 0.0 | 0.0 % | 1 | 0 | 60.0 | 100 % |
| f1 | lean | br-fast | 2/2 | 3/91 (3 %) | 0.0 | 0.0 % | 3 | 0 | 60.0 | 100 % |
| f1 | lean | br-slow | 2/2 | 25/375 (7 %) | 0.0 | 0.0 % | 25 | 0 | 60.0 | 100 % |
| f1 | lean | r-fast | 2/2 | 7/79 (9 %) | 0.0 | 0.0 % | 7 | 0 | 60.3 | 100 % |
| f1 | lean | r-slow | 1/2 | 4/321 (1 %) | 0.0 | 0.0 % | 4 | 0 | 60.1 | 100 % |
| n6 | lean | b-fast | 0/2 | 0/55 (0 %) | 0.0 | 0.0 % | 0 | 0 | 60.0 | 100 % |
| n6 | lean | b-slow | 0/2 | 0/209 (0 %) | 0.0 | 0.0 % | 0 | 0 | 60.0 | 100 % |
| n6 | lean | br-fast | 0/2 | 0/92 (0 %) | 0.0 | 0.0 % | 0 | 0 | 59.9 | 100 % |
| n6 | lean | br-slow | 0/2 | 0/380 (0 %) | 0.0 | 0.0 % | 0 | 0 | 60.0 | 100 % |
| n6 | lean | r-fast | 0/2 | 0/80 (0 %) | 0.0 | 0.0 % | 0 | 0 | 60.4 | 100 % |
| n6 | lean | r-slow | 0/2 | 0/324 (0 %) | 0.0 | 0.0 % | 0 | 0 | 60.0 | 100 % |
| fr | full | b-fast | 0/2 | 0/56 (0 %) | 0.0 | 0.0 % | 0 | 0 | 59.9 | 100 % |
| fr | full | b-slow | 0/2 | 0/206 (0 %) | 0.0 | 0.0 % | 0 | 0 | 59.7 | 99 % |
| fr | full | br-fast | 0/2 | 0/93 (0 %) | 0.0 | 0.0 % | 0 | 0 | 60.1 | 100 % |
| fr | full | br-slow | 0/2 | 0/375 (0 %) | 0.0 | 0.0 % | 0 | 0 | 59.8 | 100 % |
| fr | full | r-fast | 0/2 | 0/80 (0 %) | 0.0 | 0.0 % | 0 | 0 | 60.1 | 100 % |
| fr | full | r-slow | 0/2 | 0/323 (0 %) | 0.0 | 0.0 % | 0 | 0 | 59.8 | 100 % |
| fr | lean | b-fast | 0/2 | 0/55 (0 %) | 0.0 | 0.0 % | 0 | 0 | 59.9 | 100 % |
| fr | lean | b-slow | 0/2 | 0/206 (0 %) | 0.0 | 0.0 % | 0 | 0 | 60.0 | 100 % |
| fr | lean | br-fast | 0/2 | 0/88 (0 %) | 0.0 | 0.0 % | 0 | 0 | 60.1 | 100 % |
| fr | lean | br-slow | 0/2 | 0/376 (0 %) | 0.0 | 0.0 % | 0 | 0 | 59.7 | 99 % |
| fr | lean | r-fast | 0/2 | 0/78 (0 %) | 0.0 | 0.0 % | 0 | 0 | 60.1 | 100 % |
| fr | lean | r-slow | 0/2 | 0/320 (0 %) | 0.0 | 0.0 % | 0 | 0 | 60.0 | 100 % |

- **Rung a, without Objective-C.** `e1`: the live frame drawn from GLFW's window-refresh callback (called
  from AppKit's display pass inside the transaction, which is what the library intends) instead of the
  size callback: no frame is scaled any more, but every other frame is the empty window (lost). `e2`:
  the GPU waited for before and after the swap (the swap interval was already 1): no change. `e3`: both:
  as `e1`. None reaches the pass bar; the swap cannot be put inside the transaction from C.
- **Rung b, the stretch.** `e4`: the GL layer's gravity set to top-left (one property): no frame scaled,
  but the frame drawn for the next size cropped into the old window in 68-94 % of frames (corner).
- **Rungs b and c, the transaction.** `e16`: the live frame as layer contents in the transaction, the GL
  surface still swapped: 2-7 % of frames (the first frame of each drag, where the swap showed through).
  `f1`: no swap during the drag, three surfaces in turn: 0-9 % per kind (one step ahead, cropped). `n6`:
  six surfaces in turn: none in twelve quiet drags, but three frames in eighteen drags at load 16 (a
  stall of the window server longer than five frames). `fr`: a new surface for every frame, at load 21:
  none. That is the fix.
- **Rung d** (render-texture slack, a cheaper live frame) was not needed: live frames take 5-7 ms of a
  16.7 ms refresh and come one per refresh, and nothing affected pointed at them.

Also tried with three surfaces and rejected (twelve drags each): `glFlush` instead of `glFinish` (142
affected frames), committing the transaction at once with `[CATransaction flush]` (177), the window's
`preservesContentDuringLiveResize` off (67), the GL view's redraw policy off during the drag (92).
Decision and alternatives: `docs/decisions/WP8-R8-I2-live-present.md`.

## Drawn size against window size, frame by frame

In every frame of the 141 after-drags the size the content was drawn for (from its scale, and from where
its corner chrome sits) is the window's size in that frame: no scale error that moves a field's ends 1
point apart (the largest 0.17 point) and every corner patch within 1 point of its corner. The layer probe
inside a live resize shows the new layer in place: a `CALayer` with `gravity=topLeft` and IOSurface
contents under the GL view's layer, with the window's new bounds, while the GL view's own `NSCGLSurface`
keeps the frame from before the drag. The window-only recording (wincap's window mode, ScreenCaptureKit
composing the window by itself rather than the screen) shows no scaled frame and no corner off its place
either, but in two of six vertical drags a few frames where the content below the title row sits one size
step (3 points) higher than in the frames around it: that capture path composes the window apart from the
screen's composition, and the screen's own recording of the same kind of drags shows none.

## What remains

- **The web page's own painting** (counted apart, `web_paint`): in a web tab, while the window grows
  downwards, the strip of the page that the larger view newly shows can show the web view's background
  for a frame before WebKit's own process paints it (the page is drawn by WebKit, not by IDEiL; the
  same happens in Safari). In the after set: 2 frames in 12 web-tab drags. The measure counts these frames apart, not as affected: the
  status bar beside them is still judged by the corner patches, and the side bar's text by the anchors.
  This is not claimed invisible; it is outside what IDEiL draws.
- **Not measured**: a physical mouse or trackpad (the drags are posted into the system's input stream,
  the path a hand's drag takes); the earlier 120 Hz display at 1x (not connected); moving the window to a
  display of another scale during a drag; moving between spaces (it needs a system key, which agents do
  not send). These are in the owner's hand check.
- **Memory**: while a drag runs the app holds up to three surfaces of the window's backing size (about 24
  MB each for a 1500 x 1000 point window at 2x, 59 MB for a window filling this display) and the window
  server those it is still showing; all go 50 ms after the drag's first ordinary frame.
- **The goldens on this display**: on this 2x display `scripts/gui-regress.sh`'s golden images fail when
  their instances run hidden and pass when they run visible (the owner's watch mode) or with
  `IDEIL_GUI_LIVE=off`; its `v2_dark2026` check fails either way. Main's own build behaves the same (run
  in a scratch worktree), so neither comes from this batch; the goldens were recorded on the earlier 1x
  display. Not re-baselined here; listed for the owner.
