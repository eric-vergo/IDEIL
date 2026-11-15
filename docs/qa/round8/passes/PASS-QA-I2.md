# QA pass QA-I2 of round 8: independent check of the window-resize flicker fix

Build: the product bundle built from main `2b533d39` in the QA worktree `IDEIL-wt-r8-qa` by `scripts/bundle-app.sh`
(the Reference from `/tmp/lb2-books`, the generator from `/tmp/rok5`, the manual cloned from the main checkout's
`manual/_out`, no network; `provenance: PASS`, clean tree, identity `IDEiL 0.0.1 (commit 2b533d392731, source
efa03a3bed9e, inputs b89c5778ac25)`), frozen at `/tmp/r8-qa-i2/dist`. Controls: the same bundle with
`IDEIL_GUI_LIVE=swap`, and the author's pre-fix product `/tmp/r8-i2-base.app` (`b9e0db9d`). The test build of the
same tree for the hidden suites. Date: 2026-11-15, 02:58-05:50; the display was used for real input 03:07-04:42 and 04:52-04:58. Display: the owner's, 5120 x 2880 px shown as
2560 x 1440 pt at 2x, 60 Hz (`mac-drive.sh display`: `0 0 2560 1440 2 60`), no second display.

Method: real drags only through `scripts/mac-drive.sh edgedrag` under the GUI lock (the runner
`tests/gui/flicker_run.sh`, run from scratch copies `tools/frun.sh` / `tools/frun2.sh` that add scenarios, files,
set-up menus and the real window frame for the dry run), recorded by `tests/tools/wincap` at every refresh,
scored by main's `tests/gui/flicker_measure.py` and, beside it, by scratch detectors that look for what the measure
cannot see (`tools/strip.py`: near-black pixels and the bands at the window's edges; `tools/gamma.py`: the picture at
the hand-over; `tools/steps.py`: the window's size on screen per refresh; `tools/colour.py`; `tools/handover.py`;
`tools/latency.py`). Every launch under a scratch home. The machine was shared: 1-minute load average 11-46 during
every recorded series (`load.log`), about 8-10 only for the last A/B pair. Evidence: `QA-I2/`
(small text and three downscaled PNGs); tools in `/tmp/r8-qa-i2/tools/`; the frames of the clean, scored recordings
were deleted after scoring (their `flicker.json`, `trace.txt`, `frames.json` kept).

## Verdict

**Yes, with residue.** The flicker the owner described (text jumping, stretched or blurred frames, pane edges
jittering) is gone from live resizes on this display. Over 307 recorded and scored real drags of the fix (every kind
and profile, every scenario of the author's set, and left/top edges and corners, engine checking, a build running,
a large file, a Markdown preview, the theme designer, everything open at once, small and near-full windows, stop-and-go
and chained drags), plus 100 unrecorded drags of the long run: no stretched or scaled frame, no text jump, no crop
and no black or empty frame that comes from the presentation; every drag the measure flags is explained below and
looked at. The controls in the same hours flicker as before (66 of 66 control drags affected: the swap control and the pre-fix product). The acceptance row
`tests/gui/flicker_check.sh` passes on this bundle (18 drags, 1,698 frames, 0 affected; control 2 of 2). What remains:

1. **A visible brightness/weight change of all text and icons at the start and end of every drag** (new, from the fix):
   while the live layer is shown, anti-aliased text and icon pixels are 12 levels (of 255) brighter on average in
   the mid-tones, so text looks bolder during a resize and snaps back thinner about 90 ms after the drag ends (and
   the reverse at its start). 52 of 54 measured Lean drags; 0 of 18 control drags.
2. The window's **zoom animation** (Window ▸ Zoom, the green button's zoom) still shows the old frame stretched for
   about 20 frames: it has no live frames, so the fix does not reach it.
3. **One drag in 307** (a slow-start ramp profile) where the window jumped to its minimum width at the press and the
   content and the window frame disagreed for 11 frames (corner chrome 2-36 pt off); the cause looks like the
   injected press, but it was seen once and is listed.
4. In the web tab, the measure counts 2-3 frames in 5 of 12 drags (vertical edges inside the page that WebKit reflows),
   and 9 more frames apart as page painting; by eye these are the page's own reflow, not IDEiL's frame.
5. The side bar's Outline header moves in a sawtooth during vertical resizes (follows the bottom, jumps back a row
   every ~45 pt), the same before and after the fix: app layout, not presentation (R8-QAI2-11). It is what the measure
   flags in the chained, near-full-window and hide-width drags (6 + 1 + 3 drags).

The owner's eye is still needed for item 1 (how noticeable it is on his panel) and for the physical-mouse feel.

## Findings

| Id | Sev | Title | Evidence |
|---|---|---|---|
| R8-QAI2-01 | P2 | While the live layer is shown (every live resize and ~90 ms after it), anti-aliased text and icons are drawn brighter (mid-tones +12.4 of 255 on average; 2.8 % of the window's pixels change, flat colours do not), so text visibly thickens during a drag and thins again at the hand-over | `/tmp/r8-qa-i2/evidence/layer-gamma-sidebar.png`, `QA-I2/gamma-fix.txt`, `gamma-ctl.txt` |
| R8-QAI2-02 | P2 | The zoom animation (Window ▸ Zoom) shows the previous frame scaled up for ~20 frames: no live frame is drawn during AppKit's zoom animation, so the old stretched-content flicker remains there | `reg/zoom/` (frames 37-56), `/tmp/r8-qa-i2/zoom46.png` |
| R8-QAI2-03 | P3 | One slow-start drag of 244: the window snapped to its minimum width (640 pt) at the press and the window frame then moved against the content for 11 frames (corner chrome off by 2-36 pt); not reproduced in the other two repetitions | `rec/fix-prof/lean/r-rampup-02` (frames kept) |
| R8-QAI2-04 | P3 | The measure's `--aggregate` (the source of RESULT.md's tables) silently drops frames with no anchor fit, so a fully empty or black frame is never counted there, although the per-recording summary (and `flicker_check.sh`) counts it | `QA-I2/planted-aggregate.txt` (3 planted empty/black frames: `lost` 0/1 in the aggregate, 3 in the summary) |
| R8-QAI2-05 | P3 | The measure does not see a black or missing strip at the growing right edge below the title row (planted: the right 30 % of the content black in one frame: not affected) | `QA-I2/planted-strip.txt` (frame 148) |
| R8-QAI2-06 | P3 | In the `web` scenario the measure excludes the page's horizontal edges but not its vertical ones, so WebKit's reflow of the page counts as `pane` (5 of 12 fix web drags, 2-3 frames each) | `rec/fix/web/*/flicker.json`, `/tmp/r8-qa-i2/evidence/web-paint-rslow02.png` |
| R8-QAI2-07 | P3 | `flicker_run.sh` plans each drag with a dry run against a fixed fake frame (`100 100 800 600`), so every left, top or top-left drag of more than ~100 pt is refused before any input ("the drag is refused"); the runner cannot record those kinds as written | `run-s2.log` (`fix edges 1`, 30 refusals); fixed in the scratch copy `tools/frun2.sh` by passing `IDEIL_DRIVE_DRYFRAME` from `mac-drive.sh window` |
| R8-QAI2-08 | P3 | `mac-drive.sh edgedrag` with no on-screen window (minimised) prints a shell arithmetic error (`line 256: + / 2: syntax error`) before refusing the zone | `reg/steps.txt` |
| R8-QAI2-09 | P2 | `qa.sh --quick` on main fails `doc-check` (4 undocumented public defs in `LeanTests/Scaffold.lean`) and `feature-coverage` (FEATURES rows name `tests/gui/live_present.txt|.sh`, `tests/gui/147_search_on_type.txt|.sh`, a `B9 verdict stale` check, a `fold:` check, and `LeanTests/SearchOnType.lean` not under stub) | `/tmp/r8-qa-i2/qa/qa-quick.log`, `rerun-doc-check.log`, `rerun-feature-coverage.log` |
| R8-QAI2-11 | P3 | The side bar's Outline section header follows the window's bottom and jumps back by about 17 pt (one row) every ~45 pt of height: a sawtooth of a pane edge during every vertical resize, the same with the fix and the control (app layout, not presentation); it is what the measure flags in the chained and large-window drags | `steps`-style trace in this pass (separator y against window height: 750->402, 815->445, 820->428, ... in fix and swap alike) |
| R8-QAI2-10 | P2 | Golden capture on this 2x display: hidden instances that grow their window after it settled read back a framebuffer of the initial size (980 x 724 pt), the rest black; `golden` and `v2_dark2026` fail hidden on main, `452b38a3` and `b9e0db9d` alike, pass with `IDEIL_GUI_LIVE=off` (only because the flows resize before the window settles) and pass visible | below, "Golden images" |

BUGS.md rows in the existing form, for the overseer to add (ids are this pass's):

```
| R8-QAI2-01 | P2 | The live layer draws anti-aliased text and icons brighter than the GL surface: text thickens during every live resize and thins again ~90 ms after it | Record a drag (`tests/gui/flicker_run.sh <product> <out> lean r-slow:r:300:400,0,0,0`), compare the frame after the last size change (layer still shown, same size and content) with the frame after `live layer dropped`; or `python3 tools/gamma.py <rec>` (QA-I2 pass) | the live frame on screen looks exactly like the ordinary frame of that size (as with `IDEIL_GUI_LIVE=swap`: 0.03 % differing, +0.0) | 2.8 % of the window's pixels differ, mid-tones +12.4 of 255 (e.g. grey 126 -> 157, cyan icon 49,129,154 -> 57,153,182), flat backgrounds equal; 52 of 54 drags. Suspected: the IOSurface is created without a colour space (c/ideil_gui_livelayer.m make_one) while the GL surface carries the window's; a fix to try is tagging the surface (kIOSurfaceColorSpace) or the layer with the window's colour space | QA-I2 `/tmp/r8-qa-i2/evidence/layer-gamma-sidebar.png` |
| R8-QAI2-02 | P2 | Window ▸ Zoom still shows the old frame stretched while AppKit animates the zoom (no live frames in that animation) | Product, a Lean file, Window ▸ Zoom; record with wincap | each frame of the animation drawn for its size, as in a live resize | ~20 frames of the 1100 pt frame scaled up to 2560 pt (`p=layer` count unchanged: no live frame) | QA-I2 `reg/zoom` |
```

(R8-QAI2-03 to -10 in the same form are in the table above with their evidence.)

## Audit of the measure

`git diff b9e0db9d 2b533d39 -- tests/gui/flicker_measure.py`: jump and stretch code unchanged; the pane detector
changed (edges named by the first position of their run; the nearest strong edge preferred; edges pinned to the
bottom or right searched where the resize moves them; no movement taken across a frame where the edge was lost);
two symptoms added (corner, lost); the web page's horizontal edges counted apart (`web_paint`).

- **Not loosened on the baseline.** Both versions re-scored the kept baseline recordings (APFS clones; the other
  seats' folders untouched): the round-7 product (`/tmp/r8-i1-5k/product`, 107 drags) 81 % of frames with the old
  measure, 84 % with the new; the author's pre-fix set (`/tmp/r8-i2-rec/base`, 42 drags) 3196/3988 (80 %) old,
  3239/3988 (81 %) new, exactly the figure RESULT.md publishes. `QA-I2/rescore-table.md`.
- **The old measure would have failed the fix, and it was wrong to.** On the author's own fix recordings
  (`/tmp/r8-i2-rec/final`, the 58 it could measure) the old measure flags 40 drags, 53 % of frames, every one of
  them `pane` only, the side bar's one-point line read at 243 instead of 244. The pixel columns at
  that line are identical before and during the drag (`26 ... 44 44 ... 26` in every frame): a naming artefact, so
  the run-start change is justified. The same artefact made the old measure flag pane-only frames in baseline drags
  (panel b-slow: 82 % old against 9 % new, no jump or stretch in either).
- **`web_paint`**: in the baseline web drags it removes a few frames (b-slow 13 % -> 4 %); in the fix web drags it
  sets aside 9 frames in 12 drags. Looked at: the page reflowing its text at the new width (WebKit's own). Justified,
  but vertical in-page edges are not excluded (R8-QAI2-06).
- **Blind spots found by planting faults into a clean fix recording** (`plant/`): an empty content area, a black
  window, a black bottom strip: seen per recording (corner/lost); a black strip on the right 30 % below the title
  row: not seen (R8-QAI2-05); the aggregate drops no-fit rows (R8-QAI2-04). The scratch `strip.py` sees all five.
- **The eye against the score.** Contact sheets of fix drags (starts, ends, mid-drag, both edges and corners) show
  every frame drawn for its window size; control frames the measure scores affected show the stretched, displaced
  text. The things the measure does not score: the hand-over brightness change (R8-QAI2-01, NCC is blind to a
  brightness change by design) and the zoom animation (outside live resize).

## Series on the fix, per scenario and kind (main's measure; affected frames / frames)

| set | drags | measure: drags affected | strip.py (black, edge bands) | load (1-min) |
|---|---|---|---|---|
| lean, 6 kinds x 10 | 60 | 0 | 0 frames | 11-46 |
| split / panel / full, 6 kinds x 2 each | 36 | 0 | black 0; right band differs by layout reflow (split) | 18-44 |
| web, 6 kinds x 2 | 12 | 5 (2-3 frames each, in-page vertical edges, R8-QAI2-06) | black 0 | 18-25 |
| 11 motion profiles x 3 | 33 | 1 (r-rampup-02, 11 frames, R8-QAI2-03) | 0 | 19-22 |
| left, top, top-left, top-right, bottom-left edges, slow and fast x 3 (window at 600, 400) | 30 | 0 | 0 frames | 21-24 |
| engine ON checking a 12,000-line file during the drags (first drag ~5 s after launch) | 6 | 0 | 0 | 24-25 |
| a Lake build running and the engine checking | 6 | 0 | - | 11-13 |
| a 40,050-line file / Markdown preview with math / theme designer / two groups + infoview + panel + web tab | 6 / 6 / 6 / 6 | 0 / 0 / 0 / 0 | 0 | 21-24 |
| near the minimum size (shrinking into it) / across the side bar's hide width | 4 / 4 | 0 / 0 | 0 | 28-29 |
| across the hide width with split and panel | 3 | 3 (16 frames: anchors lost and the side bar's edge 5 pt from the trace's figure while the panes collapse) | 0 | 29 |
| near the whole display (2500 x 1380), inward | 2 (2 more refused: a notification window topmost at the corner) | 1 (4 frames, the side bar's Outline header; looked at: no scaling) | 0 | 27-28 |
| stop-and-go inside one drag (stops of 40, 60, 100 ms) x 3 | 9 | 0 | 0 | 29 |
| chained drags with no reset (grow 120 x 80, then shrink) x 6 | 12 | 6 shrink drags, 4-6 frames each (the side bar's Outline header, see R8-QAI2-11) | 0 | 30 |
| the detached web window (the driver dragged the detached window itself) | 6 | 6 (WebKit's page in its own window; outside the live-frame path; not judged by eye) | - | 22 |
| interleaved with the control (A/B, 6 rounds of the six kinds) | 36 | 0 (control: 36 of 36 affected) | - | 8-33 |
| `tests/gui/flicker_check.sh` (the acceptance row) on the bundle | 18 + 2 control | `flicker: PASS (18 drags, 1698 frames, 0 affected; control 2 of 2 drags affected)` | - | ~13 |

Controls in the same hours: `IDEIL_GUI_LIVE=swap` 12 of 12 drags affected (3-178 frames each), the pre-fix
product 6 of 6 (21-158 frames): the instrument is not blind.

**Frame pacing and cost** (the app's trace): live frames 60.6 a second median (55-63) and 99 % one refresh apart
for the fix's 108 scenario drags, against 60.3-60.7 and 98-100 % for the controls and the author's base set; a live
frame takes 7.6 ms median (p95 10.3) against 6.8-8.3 ms. Slower live resize where the frame itself is costly: the
theme designer 45-48 a second (18 ms frames), a window near full display 53-59 (15-16 ms), a 40,000-line file and a
Markdown preview with math up to 31-39 ms single frames.

**Window size on screen per refresh** (`steps.py`, pixels): the window's size did not change in 10-25 % of refreshes
inside a drag in some stretches, both for the fix and for the swap control; interleaved in the same minutes the fix
had 205/2048 stalled refreshes against 62/2058 for the control at load 21-33, and 204/1021 against 247/1025 at load 8-10;
the author's quiet fix recordings 66/10244, the author's pre-fix set 0-3 %, and the round-7 product recorded at 21:10
(the owner-witnessed baseline) 32-43 %, with steps up to 488 pt. Not a property of the fix: a cadence effect of the
window server (or the recorder) that comes and goes, and was large on the evening the owner watched; it may be
part of what reads as jerky resizing by hand. Not filed as a defect of the fix. Left and top edges: 41/2836 stalled refreshes for the fix, 145/556 for the control.

## Memory and resources over long resizing

100 real corner drags back to back (9,026 live frames as layer contents, 100 layer drops; `leak-samples.txt`):
resident memory 256 MB at the start, 230 MB after drag 1 through drag 100 and 60 s later (no growth per drag); the
process's IOSurface regions 51-64 MB throughout (78 MB at launch); the system's IOSurface object count 3671-3678 (no
growth); open files 55 -> 56; 0.9 s CPU per drag; idle afterwards 0.07 s CPU in 20 s. The layer probe after 60 s at
rest: the live `CALayer` is still a sublayer of the GL view's layer with `contents=none`, the GL view's
`NSCGLSurface` presenting (`QA-I2/layers-after-rest.txt`): no image held. Mach ports and GPU memory could not be
read without root (`lsmp` gave nothing; `footprint` output was not parsed).

## Regressions around the change (product, real input under the lock, `reg/`, `reg2/`)

| check | result |
|---|---|
| typing right after a drag | typed text appears at the cursor (`reg/typed.png`) |
| Window ▸ Zoom and back | works; animation stretched (R8-QAI2-02) |
| full screen in and out (Window menu) | works; window back at 1100 x 750 at (40, 40); a drag afterwards presents as layer and drops it |
| minimise and restore (Window ▸ Minimize, then the window's item in the Window menu) | works; the next drag is clean |
| hide and unhide the app | works; the next drag is clean |
| moving the window | the next drag is clean |
| layer dropped after each drag | yes: 4 drags, 4 drops (`reg2`), 100/100 in the long run |
| hit-testing in the 50 ms hand-over | not measurable with the guarded driver (each command takes ~0.3 s); by construction the live layer is a `CALayer`, not a view, so it takes no events |
| the terminal UI | the bundle's `ideil` starts, draws and takes typing (pty harness) |

Not done: the green button and a title-bar double-click by real input (pid-posted presses do not reach the title
row), the trust prompt or a menu open during a drag (a modal menu blocks the drag), Stage Manager, spaces,
display sleep, a second display or another scale.

## Golden images

(Hidden runs with `IDEIL_WATCH=off` per run; watch mode is the owner's and is on for `golden`.)

| commit | golden hidden | LIVE=off | LIVE=swap | v2_dark2026 hidden | LIVE=off | LIVE=swap | visible |
|---|---|---|---|---|---|---|---|
| main `2b533d39` | FAIL (12/12 shots) | PASS | FAIL | FAIL | PASS | FAIL | golden PASS, v2_dark2026 PASS |
| `452b38a3` | FAIL | PASS | FAIL | FAIL | PASS | FAIL | - |
| `b9e0db9d` | FAIL | PASS | FAIL | FAIL | PASS | FAIL | - |

The bad shots have the right pixel size (2880 x 1800 for 1440 x 900 pt) but only their bottom-left 980 x 724 pt is
drawn (a correct crop of the frame); the top 176 pt and right 460 pt are black (v2: 76 and 220 pt). 980 x 724 pt is
the window's size at launch. A hidden window grown by `resize ... pt` after it has settled (`wait 1500` first) gives
the same black with `IDEIL_GUI_LIVE=off` too; growing at once does not; shrinking never does; the hidden resize
logs no live frame. So the live layer is not the cause, and the author's "v2_dark2026 fails either way" does not hold
visible. What a fixer needs: on a 2x display the shot reads the window's default framebuffer (`LoadImageFromScreen`
at `GetRenderWidth/Height`); the 1x path through the offscreen `g_big` texture (`c/ideil_gui_scale.c`, taken only
when the backing scale is below 1.5) was what every shot used until the monitor changed. Suspected: the parked,
transparent hidden window's drawable is not resized after it settles; print `GetWindowScaleDPI`, the render size and
the view's backing size at each shot of a hidden run; the hidden runs could always take the offscreen path.

## The quick gate

`bash scripts/qa.sh --quick` on main (test build, gate place QA-I2, load 18-24 at the start): `QA FAIL (quick, 519s)`:
every stage ok except `doc-check` and `feature-coverage`, both failing again alone: stale documentation and coverage
rows that came with main (R8-QAI2-09), not load or display. `gui-timing` reported "not comparable" (load).

## What was not checked

A physical mouse or trackpad; the earlier 1x 120 Hz monitor; another display or scale; spaces; display sleep;
repeated release-and-press with pauses shorter than 2 s (the driver's idle guard needs 2 s between drags; the
nearest done: stop-and-go stops of 40-100 ms inside one drag, 9 drags, and 12 chained drags back to back); the
detached-web-window case drove the detached window itself (the driver picks it as the window), so the main window
beside a detached page was not dragged; a build running during drags was done once (6 drags with `lake build` and
the engine both working); a window near full size dragged at its corner (refused: a notification window was topmost
there).

## For the owner (by hand)

The bundle: `/tmp/r8-handtest/IDEiL.app` (the terminal editor beside it: `/tmp/r8-handtest/ideil`), main
`2b533d39`, signed ad hoc. Open it from Finder (or `open -n /tmp/r8-handtest/IDEiL.app --args <file>`), with a
Lean file.

1. Drag the right edge, bottom edge and corner, slowly and fast, out and back: text stays still and sharp, the side
   bar and panels stay put, the status bar is at the bottom in every frame.
2. Watch the text's weight at the start and the end of a slow drag: does it thicken while you drag and thin again a
   moment after you let go (R8-QAI2-01)? Is it noticeable at normal viewing distance?
3. Double-click the title bar (or the green button's zoom): does the content stretch for a moment while the window
   grows (R8-QAI2-02)?
4. The left edge, top edge and top-left corner: same as 1.
5. Full screen and back, minimise and restore, move the window to another space and back: type right after; nothing
   stale.
6. With the trackpad and with a mouse: does the edge follow the hand smoothly, without stutter?
