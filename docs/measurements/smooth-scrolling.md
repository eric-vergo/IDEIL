# Smooth scrolling: VS Code's curve observed, IDEiL's measured

With the `smoothScrolling` setting on (off by default, as VS Code's `editor.smoothScrolling`), a
wheel notch and the editor's keys and jumps that scroll move the view to its target over 125 ms on a
cubic ease-out, `1 − (1 − f)³` of the way at a fraction `f` of the duration
(`Ideil/UI/SmoothScroll.lean`). This record gives the observation of the pinned VS Code that those
constants come from and that `LeanTests/SmoothScroll.lean` pins (a notch's positions within two
points of VS Code's, frame by frame), and IDEiL's own figures. The design of scrolling is
[`docs/design/scrolling.md`](../design/scrolling.md).

## VS Code

**What.** The `smoothobs` session of the parity harness, `bash tests/parity/vscode/run.sh smoothobs
--runs 3`: VS Code 1.145.3 with the lean4 extension 0.0.241, `editor.smoothScrolling` and
`workbench.list.smoothScrolling` on; window 1440 × 900 points at 1×, 120 Hz; the machine and display
of [`vscode-parity.md`](vscode-parity.md). Recorded in November 2026, one-minute load average 28 to
33.

**Method.** Wheel events through the DevTools protocol (`deltaY` 7: one notch, 50 px) and key
events; the scroll position read at every animation frame from the CSS `top` of `.lines-content`
(the editor) and `.monaco-list-rows` (the Explorer). Per case and run: the frames from the one
before the first change to the last, the duration over them, the travel, and each frame's position.

| Case | Frames (three runs) | Duration, ms | Travel, px |
|---|---|---|---|
| a notch down | 12, 16, 16 | 133.4, 133.2, 133.3 | 50 |
| a notch up | 12, 12, 12 | 99.9, 98.0, 99.8 | −50 |
| a second notch 60 ms in | 24, 26, 22 | 199.9, 216.4, 186.9 | 100 |
| three notches 30 ms apart | 25, 20, 21 | 208.2, 166.5, 176.7 | 150 |
| Page Down | 16, 16, 16 | 131.7, 133.4, 133.4 | 69 |
| Cmd-Down (a jump of 115 views) | 16, 16, 16 | 133.5, 132.6, 133.2 | 89,349 |
| a press on the scroll bar's track | 1, 1, 1 | one frame | 45,009 |
| a notch over the Explorer | 16, 16, 16 | 133.2, 133.2, 133.1 | 50 |

A notch up reaches its last pixel early because the positions are whole pixels cut toward zero. The
duration over the frames is one frame longer than the ease: the first frame counted is the one
before the first change.

### One notch, frame by frame

The notch down of the second run, from its first frame (the positions `LeanTests/SmoothScroll.lean`
holds as `observed`): time from the frame before the first change, the position, its share of the
50 px, and the cubic ease-out at the same time.

| t, ms | Position, px | Share | `1 − (1 − f)³` |
|---|---|---|---|
| 8.4 | 10 | 0.20 | 0.178 |
| 16.6 | 17 | 0.34 | 0.329 |
| 24.9 | 24 | 0.48 | 0.463 |
| 33.2 | 29 | 0.58 | 0.577 |
| 41.4 | 34 | 0.68 | 0.673 |
| 49.8 | 38 | 0.76 | 0.755 |
| 58.2 | 41 | 0.82 | 0.821 |
| 66.5 | 43 | 0.86 | 0.874 |
| 74.1 | 46 | 0.92 | 0.913 |
| 83.4 | 47 | 0.94 | 0.948 |
| 91.4 | 48 | 0.96 | 0.969 |
| 100.1 | 49 | 0.98 | 0.985 |
| 108.2 | 49 | 0.98 | 0.993 |
| 116.4 | 49 | 0.98 | 0.998 |
| 124.7 | 49 | 0.98 | 1.000 |
| 133.2 | 50 | 1.00 | 1.000 |

The other eased cases follow the same curve: Page Down (69 px) at 15, 25, 33, 40, 47, 52, 57, 60, 63,
65, 67 px in its first eleven frames; the notch over the Explorer at 10, 18, 24, 29, 34, 38, 41, 43,
46 px. A jump of many views (Cmd-Down, 89,349 px) is composed: about three quarters of a view in the
first third of the time (333, 472, 547, 578, 582 px), the middle skipped, then the last part eased
into the target (88,898 px at 50 ms, the target at 132.6 ms). A second notch 60 ms in eases on from
where the view is to the old target plus 50 px.

## IDEiL

**What.** The feel runner, `tests/parity/ideil/feel.sh`: hidden background instances, wheel events
injected through the window's own input path (GLFW's, on the build measured here), a test build, under
the machine-wide timing lock; one-minute load average 9.9 at the start and 12.5 at the end; recorded in
November 2026. Figures from `scripts/trace-stats.py` on the frame trace.

The editor of `tests/fixtures/big5k.lean`, ten notches 400 ms apart (`wheel-smooth` with the setting
on, `wheel-smooth-off` without), the frames that moved the text per notch:

| Setting | Frames per notch | First to last moving frame | Travel |
|---|---|---|---|
| on | 12, 12, 12, 13, 12, 12, 12, 13, 12, 13 | 114.9–128.5 ms | 500.00 points, 50.0 a notch, monotone |
| off | 1 each | 0 ms | 500.00 points, 50.0 a notch, monotone |

The first notch's positions with the setting on: 6, 21, 25, 31, 37, 40, 42, 45, 47, 48, 49, 50
points. At this load IDEiL drew 12 or 13 frames in the 125 ms where VS Code drew 15 or 16, one of
them late (6 → 21); the end time and the end position are the same.

An ease leaves nothing running (`idle-smooth`: `big5k.lean`, the setting on, five eased notches
300 ms apart, then the `idle` CPU sample): 0.60 % of a core over 10 s (plain `idle` on `ok.lean` in
the same stretch: 1.00 %), and no frame drawn after the last moving one.

The panes that scroll by points, four notches 150 ms apart and a recorded trackpad swipe of 72
precise deltas (8 ms apart, and 16.7 ms apart for the 60 Hz replay); every posted event delivered and
every offset monotone in each:

| Scenario | Travel | Per step |
|---|---|---|
| the completion list (`#check Nat.s`), four notches | 200.00 points | 50.0 |
| the completion list, the swipe at 120 Hz / at 60 Hz | 225.88 / 225.88 points | 12.5 |
| the build output of a failing `lake build` (100 errors), four notches up | 50.00 points a notch | 50.0 |
| the build output, the swipe at 120 Hz / at 60 Hz | 225.00 / 225.00 points after the first frame | — |
| a Library page of 60 items, four notches | 200.00 points | 50.0 |
| a Library page, the swipe at 120 Hz / at 60 Hz | 225.88 / 225.88 points | 12.5 |

The build output follows its tail until the first wheel event, so the trace has no position for it
before that event; its figures are read from the trace's positions after each notch instead.

## What the figures do not show

- VS Code's curve comes from DevTools-injected notches on one display at 120 Hz; a physical wheel or
  trackpad was not used on either side.
- IDEiL's figures are from hidden instances at a load average of about 10: the composition and the
  display are not in them, and the frame count of an ease depends on the load.
- Momentum: IDEiL does not ease a trackpad's precise deltas, and a fling's momentum is not compared
  between the two.
