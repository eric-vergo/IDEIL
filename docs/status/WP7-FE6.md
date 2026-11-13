# WP7-FE6 status: display-rate pacing, input polled at the start of the frame

Branch `wt-fe6` (worktree `/Users/eric/Github/IDEIL-wt-fe6`), cut from `f382989c`; main `e5c2be6d`, `9bc7c18c`
and `01766ef6` merged. Model: Opus. Spec: `docs/PLAN-7.md` §3.1 FE6, decisions 5, 23, 29. Decision file:
`docs/decisions/WP7-FE6-pacing.md`. Figures: `docs/qa/round8/pacing/README.md`. The pre-change binary for A/B
runs: `.lake/build/bin/ideil-gui-before` (built from `f382989c`, not committed).

## What changed

- `c/ideil_gui_pace.c` (new plain C, 73 lines): frames that follow each other end on a grid one refresh
  interval of the window's display apart (GLFW's rate via raylib, asked again every half second of drawing;
  fallback 60; `IDEIL_GUI_REFRESH=<hz>` fixes it); the wait is a one-shot kqueue timer marked critical (a
  plain sleep woke 1.3 ms late in a hidden instance); `ideil_gui_poll_events`, the event poll.
- `c/ideil_gui.c`: `SetTargetFPS(60)` gone; `ideil_gui_end` is compose, flush, swap, pace — no poll.
  `c/ideil_gui_trace.c`: the 60 Hz wait replaced by the pace; `ftc v=2` (`q` this step's poll, `qp` the poll
  before, `r` the pace).
- `IdeilGui/Backend.lean` `gatherInput`, `IdeilGui/Raylib.lean` `rlPollEvents`: the poll as the first call of
  `Loop.step` (with `liveShown` around it, so a resize inside it draws live frames, and the same step then draws
  at the new size); skipped after an idle wait that timed out (`pollDue`). `Loop.tickPlan` / `Tick` / `TickIn`:
  the pure pacing decision; an idle wake no longer forces a frame. The trace's `t0` after the poll.
- `c/ideil_gui_idle.m`, `c/ideil_gui_live.m`: **comment text only** (where the poll now is); no code line
  changed (decision 23).
- `scripts/trace-stats.py`: reads `ftc` v1 and v2, `wake_to_poll`, `woken_without_input`, the refresh from `r`.
  `docs/qa/round8/feel-baseline/run.sh`: scenarios `drag`, `idle`, `idle-web`; `FEEL_REFRESH`, `FEEL_ENV`.
- Tests: `LeanTests/FramePace.lean` (the plan's table; the poll before the reads; the polled key drawn in that
  step; no frame from a bare wake; no poll after a timed-out wait; a resize inside the poll).
- Docs: decision file, manual (Gui chapter, Environment guide `IDEIL_GUI_REFRESH`), PURITY rows, FEATURES row,
  BUGS rows QA10-FE504 (fixed in the loop), FE601–FE603, API pages.

## Step log

| Step | Commit | What |
|---|---|---|
| 1–2 | `bbd6cdad` | pace, poll at the step's start, `tickPlan` |
| 3 | `ddfea0c4` | critical kqueue timer on a frame grid; `FramePace` tests |
| 4 | `c3b159b0` … `7f2f4937` | trace v2 reader, scenarios, manual, PURITY, FEATURES, API pages; main merged |
| 5 | `0c068707` … `a81106bc` | decision file, style, BUGS rows |
| 6 | `0c317a68` | main `9bc7c18c` merged |
| 7 | later commits | `t0` after the poll; the poll skip after a timed-out wait; A/B figures; main `01766ef6` merged |

## Verification

- `lake build --wfail` and the test executables on the merged branch: `ideil-gui-test` 3363 passed, 0 failed.
  The five loop checks of `FramePace` fail with the poll moved after the reads and a wake forcing a frame
  (mutation run, not committed).
- Goldens: `bash scripts/gui-regress.sh <out> --no-idle` before the last two merges (watch mode honoured: the
  golden flow ran hidden because FE3 held the GUI lock): all nine goldens 0 px, the other regress flows PASS.
- Trace scenarios: `docs/qa/round8/pacing/README.md` (before/after, alternated, at load averages 22–65; one
  low-load probe at 3–11; the merged build's `taps` and `idle`).
- `qa.sh --quick`: see Acceptance.

## The owner's hand check (only real hands can confirm)

From this checkout, with a scratch home: `source scripts/home-isolate.sh && IDEIL_GUI_TRACE=1
.lake/build/bin/ideil-gui tests/fixtures/big5k.lean 2> /tmp/fe6.log`; scroll the editor with the trackpad and
the mouse wheel, then open Help ▸ Documentation and scroll a long page with both; quit, then
`python3 -I scripts/trace-stats.py /tmp/fe6.log`. By feel: the editor scrolls at the display's smoothness (120
Hz), the page follows every notch and the trackpad without jumps or skipped notches (QA10-FE504). In the
figures: `paced_hz` 120 (60 on a 60 Hz display), `main_pacing.rate` near 120 while scrolling the editor,
`wake_to_poll` median under 1 ms, `woken_without_input` 0 or near it. Optional: drag the window to a display with
another rate and scroll again — `r` in the `ftc` lines follows within half a second.

## Open questions for the owner (product-visible; not decided here)

1. **A frame-rate cap on battery.** Options: (a) none, as VS Code (current); (b) 60 a second on battery;
   (c) a setting, default none.

## Not verified

- A visible window: every figure is from hidden instances (off-screen, never active); how the window server's
  vsync and compositor interact with the pace on screen, and real input, are the hand check.
- M2's ≥ 110 frames a second *while scrolling*: the wheel injection hook delivers its events 16.5–18 ms apart
  (each through a main-thread job after its own sleep), so the wheel scenarios cannot show it; back-to-back
  frames reach 110.8–117.6 a second, 89–99 % one refresh apart (`type`, `taps` at load 3–18).
- M3's p95 ≤ 12 ms: exact input to swap (woken) 7.2 / p95 25.9 ms in `taps` at load 14–18 and 6.0 / 12.0 ms
  in another run at load 44–60 (hidden instances, 12–16 samples each): the median is well inside, the p95 is
  not shown to be; FE2's gate (not merged) decides.
- ProMotion and external displays with another rate (none here); the refresh query is GLFW's.
- FE2's gates (M2, M3) are not switched on: FE2 (`scripts/parity.sh`) is not merged.
- F-7's locked live-resize check (`tests/gui/a4_live_check.sh`): end-of-round batch; the resize scenarios here
  scatter with the load in both directions.

## Coordination

- `IdeilGui/Backend.lean` (one field) and `IdeilGui/Raylib.lean` (one extern, one field): FE11's hot files later.

## Acceptance

The round's gate (build, own tests, trace scenarios, `qa.sh --quick` with main merged), on main `01766ef6`
merged: **QA FAIL (quick, 866 s)** with every stage ok except
- `fuzz` FAIL(1): `web-location: shown "/Ð%2F" for the site path "/%c3%90%2F"` — red on main itself (FX1's);
- `api` FAIL(1): the `IdeilGui.Loop` API page was stale (`pollDue`); regenerated, `api-coverage` PASS since;
- `engine-unit` FAIL(124) (time cap, load 45–60): passes alone (363 passed, 0 failed, 42 s at load 17);
- `unit` ok on the retry (`50k first frame < 150 ms` under load, a terminal-highlighting timing check this
  package does not touch).
Earlier runs at load 50–95 also had `pty` (passes alone: 245 tests OK), `gui-test` (`R6M2 timing` keystroke
frame, passes on a re-run) and `api` (time cap) fail on time only.

Not run (the round's batch at the end): `bash scripts/accept.sh` (engine suite, docs bundle, GUI smoke, the
full gui-regress after the last two merges, bundle test, menu check, the locked `idle_cpu.sh` and
`a4_live_check.sh` with a visible window, crash dumps, home guard), the pty stress test.
