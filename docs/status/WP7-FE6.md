# WP7-FE6 status: display-rate pacing, input polled at the start of the frame

Branch `wt-fe6` (worktree `/Users/eric/Github/IDEIL-wt-fe6`), cut from `f382989c`. Model: Opus. Spec:
`docs/PLAN-7.md` §3.1 FE6, decisions 5, 23, 29. Decision file: `docs/decisions/WP7-FE6-pacing.md`.
The pre-change binary for A/B runs: `.lake/build/bin/ideil-gui-before` (built from `f382989c`, not committed).

## Plan

1. C: `c/ideil_gui_pace.c` (new plain C): the pace at the display's refresh (queried from GLFW, every
   half second of drawing; `IDEIL_GUI_REFRESH` override), the wait on a critical kqueue timer on a frame grid,
   `ideil_gui_poll_events`; `SetTargetFPS(60)` gone; the frame's end no longer polls.
2. Lean: `Backend.gatherInput` (raylib: the poll) as the first call of `Loop.step`, with `liveShown` set
   around it (live frames during a resize); `tickPlan` (pure) for `present`; an idle wake no longer forces
   a frame.
3. Tests: `LeanTests/FramePace.lean` (pure plan; poll first; no frame on a bare wake; resize in the poll).
4. Trace format: `ftc v=2` (`q` = this step's poll, `qp` the poll before, `r` the pace); reader support;
   new scenarios (60 Hz, drag stream, idle CPU); before/after table.
5. Docs: decision file, manual (Gui chapter, Environment guide), PURITY rows, FEATURES row, BUGS rows.
6. Main merged; build; own tests; `qa.sh --quick`; goldens alone.

## Step log

| Step | Commit | What |
|---|---|---|
| 1–2 | `bbd6cdad` | pace, poll at the step's start, `tickPlan` |
| 3 | `ddfea0c4` | critical kqueue timer on a frame grid (a plain sleep woke 1.3 ms late in a hidden instance: 105 frames/s); `FramePace` tests (all five loop checks fail with the poll after the reads and a wake forcing a frame) |

## Verification so far

- `ideil-gui-test`: 3264 passed, 0 failed (with main `e5c2be6d` merged); the five loop checks of `FramePace`
  fail with the poll moved after the reads and a wake forcing a frame (mutation run, not committed).
- Goldens: `bash scripts/gui-regress.sh <out> --no-idle` (watch mode honoured: the golden flow ran hidden
  because FE3 held the GUI lock): all nine goldens 0 px, the other regress flows PASS.
- `qa.sh --quick` run 1 at load 80–95: style (4 lines of mine, fixed), and timing / timeout stages under load
  (unit's `50k first frame < 150 ms` and `2 MB paste < 1 s`, gui-test, engine-unit, pty timeouts); re-run at a
  lower load pending.

## Coordination

- `IdeilGui/Backend.lean` (one field, `gatherInput`) and `IdeilGui/Raylib.lean` (one extern, one field): FE11's
  hot files later; TR4, running beside this package, does not touch them (checked its branch diff).
