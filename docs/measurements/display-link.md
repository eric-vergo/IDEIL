# The display-link pace measured against the timer

What the display link (`c/ideil_gui_link.m`, `docs/design/frame-pacing.md` "The pace") does to the
frame pace, the scroll rate, typing latency, live resize and idle CPU, against the timer behind the
same switch (the same build with `IDEIL_GUI_PACE=timer`) and against the figures recorded for the GL
build in `docs/design/frame-pacing.md` and `docs/measurements/smooth-scrolling.md`.

## Set-up

- The test build `ideil-gui` of this tree; hidden background instances (never frontmost, off every
  screen, so the main display's link paces them); the frame trace read by `scripts/trace-stats.py`.
- Apple M2 Ultra, one external display at 60 Hz (5120 × 2880, the only display connected), macOS 26;
  2 December 2026; one-minute load average 5.2 to 7.6 throughout.
- `scripts/parity.sh --gate` (the quick set: live resize, scrolling, typing, launch, the large file, idle) with the link, then `scripts/parity.sh
  --only feel` with `IDEIL_GUI_PACE=timer`; `tests/parity/ideil/feel.sh` `type` and `wheel-stream`
  with `FEEL_REFRESH=120` for the timer at 120 Hz; `tests/gui/pace_check.sh`; `tests/gui/idle_cpu.sh`
  under the GUI lock (a visible window, which its view's link paces).

**What is measured: three fields, kept apart.** Every stamp is taken on the CPU, on the trace clock.

- **Scheduled** (`ftc`: `k`, `s`): when a frame's wait ended on the display link's tick (the tick's time,
  projected from the link's phase) and when the backend's present call returned. This says when the app
  scheduled and submitted each frame relative to the refresh, not when the window server showed it. All
  the pacing and latency figures below are of this field.
- **Acquired** (`ftc` `d`, `trace-stats.py` `drawable`): whether the present took a drawable from the
  layer and queued its present (1) or took none (0). Acquired is not shown: a queued present may still not
  reach the screen.
- **Presented** (`ftp` lines, `trace-stats.py` `presented`): the screen's own answer, from the drawable's
  presented handler: whether and when (`t`, on the trace clock; 0: not shown) the frame reached the screen,
  and the time from the present call's return to it (`call_to_screen`).

The hidden instances above are off every screen: their window acquires no drawable and nothing of them is
presented, so in the hidden runs both counts are 0 of every frame (`pace_check.sh` requires that). When
frames reach the screen is measured only on a visible window (the flicker check's recordings,
`docs/measurements/live-resize-flicker.md`, and check 7 of `docs/hand-tests/frame-pacing.md`).

**Scheduled on tick** (`trace-stats.py`, `link.on_tick`): of the pairs of frames in a burst, the share
where the second frame's present call returned within the tick interval that the first frame's wait
ended on, and its own wait ended on the next tick. **One refresh apart** (`main_pacing.one_refresh`)
is the share of present-call stamps less than 1.5 periods apart, the figure the 98.9 % was given in.
With the link a present call late in its tick interval after one early in the last is a long interval
but still on the next tick, so the first share is the one that says whether the frames are scheduled
on tick boundaries; the timer has no ticks and only the second.

## Figures

| Figure | Display link, 60 Hz | Timer, 60 Hz | Timer, 120 Hz (fixed) | GL build, timer, 120 Hz |
|---|---|---|---|---|
| Typing pace (`type`): frames/s | 60.0 | 59.9 | 120.1 | 117.6 |
| Typing pace: key frames scheduled on tick | 100 % (42 pairs) | — | — | — |
| Typing pace: present calls one refresh apart | 99.6 % | 99.6 % | 99.8 % | 98.9 % (load 3 to 11) |
| Notch stream (`wheel-stream`), three runs: frames/s while moving | 59.9 to 60.3 | 60.4 | 120.1 | 118.7 to 119.2 (panes) |
| Notch stream: frames scheduled on tick | 100 %, 100 %, 100 % (120 to 121 pairs) | — | — | — |
| Notch stream: present calls one refresh apart | 100 %, 100 %, 100 % | 100 % | 99.6 % | — |
| Keystroke to present call returned, median / p95 | 2.93 / 3.42 ms | 3.34 / 4.03 ms | — | not comparable (GL: 7.99 / 9.19 ms to a real swap, 60 Hz) |
| Input to present call returned, woken from idle, median / p95 | 3.31 / 4.81 ms | 3.63 / 3.98 ms | — | not comparable (GL: 10.88 / 12.72 ms to a real swap, 60 Hz) |
| Live resize, live frames/s, caret c5 / c200 | 125.7 / 125.7, 100 % one refresh apart | 125.7 / 125.8, 100 % | — | — |
| Idle CPU inside an idle step | 0.4 % | 0.7 % | — | 1.9 to 3 % |
| Idle CPU, no script / a plain wait (a frame every refresh) | 0.6 % / 8.2 % | 0.6 % / 9.6 % | — | — |
| Idle CPU, a visible window (`idle_cpu.sh`), editor / web tab, two runs | 0.3 to 0.5 % / 0.3 to 0.5 % | — | — | 1.3 to 2.7 % |
| Launch, exec to the first present call, median | 254.4 ms | — | — | not comparable (GL: 337 to 386 ms to a real swap) |
| The 500,001-line file, key work p95 | 5.1 ms | — | — | 5.89 ms |

The display-link column is the final build (`parity.sh --gate`, load 5.5 to 6.2, and two runs of
`pace_check.sh` at load 6.5 to 8.2); the timer columns are the same build with `IDEIL_GUI_PACE=timer`
(load 5.2 to 7.6). The figures recorded for the same Metal build paced by the timer alone: typing woken
from idle 3.78 / 4.02 ms, idle 0.8 %, live resize 125.7 / s, notch stream 60.4 / s at 60 Hz. The link
changes none of them beyond the spread of these runs.

**Under load.** With 16 busy processes beside it (one-minute load 13 to 24 on 24 cores, above the
point where `pace_check.sh` calls a run not comparable), the notch stream had 98.2 % of its frames scheduled
on tick with the link (96.4 % of present calls one refresh apart) and 97.5 % one refresh apart with the timer.

**`pace_check.sh` by load band** (24 cores: at least 98.9 % scheduled on tick up to load 6, at most two
pairs off tick up to 12, not comparable above): ten runs in a row at load 3.65 to 10.26 (eight in the
quiet band, two in the busy band) all passed with 100.0 % of 120 or 121 pairs scheduled on tick and none off
tick; three more with six busy loops beside them passed twice at load 9.67 to 10.36 (100.0 %, none
off tick) and were not comparable once (load 12.84). The busy band's allowance of two pairs
covers late frame starts under moderate load; a defect that hits every frame still fails the bound on
the wait after the refresh. A run with fewer than 100 frame pairs (healthy runs have 118 to 121) is
not comparable.

The link: after the last frame of every run, exactly 3 ticks came and then none (`pace_check.sh`: 6.1
to 7.5 s with no tick while the app idled), so an idle window gets no ticks. `IDEIL_GUI_PACE=timer`
runs had no tick and `ft-pace src=timer`.

**120 Hz with the link was not measured**: the only display here runs at 60 Hz, and a link asked for
120 Hz there ticks at 60 (`IDEIL_GUI_REFRESH=120` with the link gave 59.6 and 60.3 frames/s). The timer
at a fixed 120 Hz on the same machine draws 120.1 frames/s with 99.6 to 99.8 % one refresh apart, but
that is a timed wait, not the display's refresh. The 120 Hz built-in display and moving the window
between displays are checks by hand (`docs/hand-tests/frame-pacing.md`).

## What the figures do not show

- Hidden instances are paced by the main display's link; a visible window's link (its own display) is
  covered by the idle, live-resize and flicker checks under the GUI lock and by hand, not by a rate.
- The present stamps are when the present call returned on the CPU, and on the hidden instances no
  drawable was acquired, so no frame was shown; when the window server shows a frame is measured only
  by the flicker check's recordings (`docs/measurements/live-resize-flicker.md`).
- The keystroke and input latencies of the hidden runs leave out the drawable's acquisition and its
  copy, which a visible window pays, while the GL figures swapped a real surface: the two are not
  comparable until the Metal build is measured on a visible window (`docs/hand-tests/frame-pacing.md`,
  check 7).
- The GL figures are from other days, a 120 Hz display and other loads; compare the columns of this
  run with each other first.
