# Pacing at the display's rate, input polled at the start of the frame: before and after

The evidence for `docs/decisions/WP7-FE6-pacing.md` (status `docs/status/WP7-FE6.md`). Every figure comes from
`python3 -I scripts/trace-stats.py` on the traces in this folder (definitions in its docstring; `ftc v=2` for the
new build). **Before** = main `f382989c` (FE5 merged), **after** = this branch; the two binaries were run
alternately, group by group, through `docs/qa/round8/feel-baseline/run.sh` (hidden background instances, the
timing lock held, 1 pixel per point, pixel chrome on). The display is 120 Hz; `after60` is the new build with
`IDEIL_GUI_REFRESH=60` (a 60 Hz display).

**The load.** The machine was shared with up to ten other package agents (Lean builds, other suites): the
committed A/B (`before/`, `after/`, `after60/`) ran at load averages **40–65**, the idle and taps repeats
(`idle-taps/`) at **30–57**, the resize repeats (`resize/`) at **22–55**. At that load the frame's own work is
10–30 ms median for both builds, so the rates and one-refresh shares below are bounded by the load, not by the
pace; the figure that does not depend on load is the delay from an idle wake to the poll. One probe ran at a low
load (`low-load/type.*`, load average 3–11, the pace without the later changes to the trace's `t0` and the poll
skip, which do not touch the pace).

## At a low load (load average 14–18, `low-load-ab/`, the final merged build against `f382989c`)

| Metric | Scenario | Before | After |
|---|---|---|---|
| Frames per second while frames follow each other / one 120 Hz refresh apart | `type` | 54.4 / 6.6 % | **110.8 / 94.1 %** |
| | `taps` (the script's stretch) | 56.7 / 5.6 % | **112.1 / 89.5 %** |
| Frame work (step start to the work's end), median / p95 | `type` | 4.73 / 12.61 ms | 2.80 / 5.04 ms |
| Scripted key: step start to swap, median / p95 | `type` | 9.25 / 26.92 ms | **5.63 / 14.59 ms** |
| M3 input to swap, exact (the input woke the idle loop), median / p95 | `taps` | 24.1 / 86.4 ms (n 12) | **7.2 / 25.9 ms** (n 16) |
| | `wheel-precise` | 19.5 / 21.5 ms (n 3) | **3.9** / 41.1 ms (n 18) |
| M3 lower bound (arrival at the poll that took it), median | `taps` | 11.5 ms | 5.8 ms |
| Idle wake to the event's dispatch (`wake_to_poll`), median / p95 | `taps` | 8.1 / 48.2 ms | **0.03 / 8.75 ms** |
| | `wheel-precise` | 11.5 / 14.6 ms | **0.03 / 0.13 ms** (n 85) |
| Woken frames without their input | `taps` | 12 of 12 | 1 |
| Wheel travel per GLFW step (precise) | `wheel-precise` | 10.0 | 12.5 (FU1's trackpad factor 1.25, merged from main; not this package) |

**M2's frames per second while scrolling cannot be read from the wheel scenarios**: the injection hook
(`c/ideil_gui_wheelinj.c`) delivers each event through a main-thread job after its own 8 ms sleep, so its events
arrive 16.5–18 ms apart (median, both builds) and the frames follow the events (about 60 a second in both).
The pace itself is measured by `type` and `taps`, whose frames follow each other back to back.

## The figures

| Metric | Scenario | Before | After |
|---|---|---|---|
| Frames per second while frames follow each other / share one refresh apart | `type` at load 3–11 (low-load) | 56.0–56.7 / 1–3 % (FE1's baseline at load 7–10) | **117.6 / 98.9 %**; interval 8.37 ms median (wait ends 8.334 ms apart, 8.323–8.345 p5–p95) |
| | `type` at load 40–65 | 38.5 / 9.6 % | 43.1 / 39.2 % |
| | `wheel` (scripted) | 44.1 / 12.0 % | 50.6 / 53.1 % |
| | `taps` (the script's stretch) | 39.5 / 7.4 % | 82.4 / 93.2 % |
| | `wheel-precise` (125 Hz stream) | 27.4 / 5.1 % | 49.1 / 32.8 % |
| | `after60`: `type`, `drag`, `wheel-precise` at 60 Hz | — | paced at 60.0 (`r`); 31.9 / 46.2 %, 37.1 / 72.7 %, 32.8 / 40.9 % of 60 Hz refreshes |
| **Idle wake to the event's dispatch** (`wake_to_poll`: QA10-FE504's delay for any queued event, a web page's scroll among them), ms median / p95 | `taps` | 59.0 / 210.7 (n 8); repeats 18.5, 32.6, 20.4 | **0.19 / 0.97** (n 7); repeats 0.10, 0.06, 0.08 |
| | `wheel-notch` | 49.5 / 78.4 | **0.07 / 0.59** (n 22) |
| | `wheel-precise` | 23.6 / 33.9 | **0.12 / 0.31** (n 37) |
| | `wheel-trackpad` | 18.1 / 36.4 | **0.05** |
| | `idle-web` (a web page in front) | 10.2 / 16.1 | **0.09 / 0.16** |
| Woken frames drawn without their input (`woken_without_input`) | `taps` (12 taps) | 8, 10, 8, 10 | 3, 1, 4, 2 (wakes whose event changed something drawn other than an input, e.g. a hover) |
| M3 input to swap, exact (the input woke the idle loop), median | `taps`, three repeats at load 30–57 | 48.1, 118.8, 49.3 ms | **13.3, 52.4, 24.1 ms** |
| | `wheel-precise` | 54.3 (n 2) | **8.7** / p95 9.6 (n 5) |
| | `wheel-notch` | 159.1 (n 3) | **10.0** / p95 45.2 (n 9) |
| | `taps` on the final build with main `01766ef6` merged (FE7: the loop thread at user-interactive), load 44–60 (`merged/`) | — | **6.0 / p95 12.0 ms** (n 16); wake to poll 0.01 ms; no woken frame without its input; idle 0.7 % |
| M3 lower bound (arrival at the poll that took it), median | `taps` | 74.9 | 26.2 |
| Wheel distance (unchanged: FE5's) | `wheel-notch`, `-burst`, `-precise`, `-trackpad` | 50.0, 50.0, 10.0, 10.0 per step; posted = delivered | the same; monotone |
| Live resize, live frames per second / one refresh apart | `resize-c200`, load 22–30 (`resize/1`) | 106.5 / 86.5 % | 117.2 / 82.0 % |
| | `resize-c5`, `-c200`, `resize/2` (load 25–28) | 119.5 / 76.4 %, 116.3 / 79.8 % | 73.8 / 73.9 %, 66.4 / 46.1 % |
| | `resize/3` (load 32–55) | 35.0, —, 32.6 | 36.5, 67.6, 30.4 |
| Idle CPU of the GUI process (ps, 10 s, hidden instance, `ok.lean`), % of a core | `idle`, three pairs (`idle-taps/`) | 3.2, 3.0, 1.2 | 1.3, 1.9, 2.7 |
| | `idle`, four earlier pairs with the poll at every idle step (not kept) | 1.1, 3.0, 2.6, 3.7 | 3.9, 3.8, 3.1, 3.5 |
| | `idle-web` | 3.1, 2.6, 1.0 | 1.6, 3.5, 3.0 |
| | `sample`d 8 s at load ≈ 45 | 0.50 | 0.75 |

**Reading.**

- **Pace**: at a low load the new build draws back-to-back frames at 117.6 a second, 98.9 % of them one 120 Hz
  refresh apart, where the old one drew 56–57; at 60 Hz (`IDEIL_GUI_REFRESH=60`) the trace records a 60 Hz pace.
  At load 40–65 both builds are bounded by the frame's own work, and the new one is still ahead on every
  scenario. The ≥ 110 frames a second the plan asks for while scrolling (M2) was met at low load (`type`); the
  wheel scenarios could not be measured at a low load in this session.
- **QA10-FE504**: an event the idle loop wakes on is dispatched 0.03–0.19 ms (median) after the wake instead of
  10–90 ms: no frame and no pace wait come before the poll any more. That is the delay a WKWebView's scroll
  events had; that a page now scrolls smoothly is the owner's hand check (status file).
- **Input drawn in the frame it woke**: the woken frames now carry their input (`woken_without_input` 8–10 → 1–4,
  the rest being wakes whose event was not an input event), and the exact input-to-swap is lower in every
  repeat; at this load the absolute numbers are the load's, not the 12 ms target of M3.
- **Live resize**: the resize repeats scatter with the load in both directions (106 → 117 in one pair, 119 → 74
  in the next, 35 → 37 at load 55); no consistent regression shows, and none was expected (live frames take
  the same path; only the poll they run in moved). F-7's locked check (`tests/gui/a4_live_check.sh`, AppKit
  drags 4 ms apart) runs in the end-of-round acceptance, not here.
- **Idle CPU**: no difference beyond the scatter in the final build (1.2–3.2 % before, 1.3–2.7 % after at load
  30–57; 0.50 / 0.75 % in an 8-second sample at lower contention). An earlier version polled at every idle step
  (5 a second) and read about one point higher on average (3.1–3.9 % against 1.1–3.7 %); the final build skips
  the poll after an idle wait that timed out (the queue was empty), so an idle editor makes exactly the trips
  it made before.
- The first A/B's after-build `resize-*` `work` figures (3–6 s) are the live resize inside the step's poll
  counted as the next frame's work: the trace's `t0` is now taken after the poll.

**Measurement fix.** The first idle runs (`cpu 2.10 %` for all four in `before/`, `after/` of the first A/B,
since removed) sampled the newest process with the file in its arguments, which was not the GUI; the runner now
picks the process whose command is the measured binary and prints its pid.
