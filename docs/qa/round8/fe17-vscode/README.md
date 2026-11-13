# Smooth scrolling and the last surfaces by points: VS Code observed, IDEiL measured

The record behind `docs/decisions/WP7-FE17-smooth-scrolling.md` (its sections 1 and 2 read the figures).

## VS Code (`smoothobs-run1.json`)

Session `smoothobs` of the parity harness (`bash tests/parity/vscode/run.sh smoothobs --runs 3`), the pinned VS Code
1.145.3 with `editor.smoothScrolling` and `workbench.list.smoothScrolling` on, 1440 × 900 points, 120 Hz, load
average 28-33, `vscode-guard: clean`. Per case and run: the frames from the one before the first change to the last,
the duration over them, the travel, and every frame's position with its share of the travel beside the cubic
ease-out at the same time.

| Case | Frames | Duration (ms) | Travel (px) |
|---|---|---|---|
| a notch down | 12, 16, 16 | 133.4, 133.2, 133.3 | 50 |
| a notch up | 12, 12, 12 | 99.9, 98.0, 99.8 (the last pixel reached early: positions cut toward zero) | -50 |
| a second notch 60 ms in | 24, 26, 22 | 199.9, 216.4, 186.9 | 100 |
| three notches 30 ms apart | 25, 20, 21 | 208.2, 166.5, 176.7 | 150 |
| Page Down | 16, 16, 16 | 131.7, 133.4, 133.4 | 69 |
| Cmd-Down (a jump of 115 views) | 16, 16, 16 | 133.5, 132.6, 133.2 | 89,349 |
| a press on the scroll bar's track | 1, 1, 1 | (one frame) | 45,009 |
| a notch over the Explorer | 16, 16, 16 | 133.2, 133.2, 133.1 | 50 |

## IDEiL (`ideil/*.json`)

The feel runner (`docs/qa/round8/feel-baseline/run.sh`), hidden background instances, GLFW-path wheel injection, this
branch's build, under the machine-wide timing lock, load average 9.9 at the start and 12.5 at the end.

| Scenario | Posted / delivered | Travel (pt) | Per step | Monotone |
|---|---|---|---|---|
| `pane-completion` (4 notches 150 ms apart over the completion list of `#check Nat.s`) | 4 / 4 | 200.00 | 50.0 | yes |
| `pane-completion-trackpad` (the swipe, 72 precise deltas, 8 ms apart) | 72 / 72 | 225.88 | 12.5 | yes |
| `pane-completion-trackpad-60` (the same swipe, 16.7 ms apart) | 72 / 72 | 225.88 (0 % off) | 12.5 | yes |
| `pane-build` (4 notches up over the build output of a failing `lake build`, 100 errors) | 4 / 4 | 50.00 a notch (below) | 50.0 | yes |
| `pane-build-trackpad` (the swipe up) | 72 / 72 | 225.00 after the first frame (below) | — | yes |
| `pane-build-trackpad-60` | 72 / 72 | 225.00 after the first frame (0 % off) | — | yes |
| `pane-library` (4 notches over a Library page of 60 items) | 4 / 4 | 200.00 | 50.0 | yes |
| `pane-library-trackpad` | 72 / 72 | 225.88 | 12.5 | yes |
| `pane-library-trackpad-60` | 72 / 72 | 225.88 (0 % off) | 12.5 | yes |

The build output follows its tail until the first wheel event, so the frame trace has no position for it before that
event (`lp` is `-`), and `trace-stats.py` counts its travel from 0 (`travel_pt` 10,564 in `pane-build.json`). Read
from the trace's `lp` values instead: 1,071,400 → 1,066,400 → 1,061,400 → 1,056,400 hundredths of a point after the
first, second, third and fourth notch, 50.00 points each, one direction; the two swipes 225.00 points after their
first frame at 120 Hz and at 60 Hz alike.

Smooth scrolling, the editor of big5k, 10 notches 400 ms apart (`wheel-smooth` with the setting on through a scratch
config file, `wheel-smooth-off` without), the frames that moved the text per notch:

| | Frames per notch | First to last moving frame (ms) | Travel |
|---|---|---|---|
| on | 12, 12, 12, 13, 12, 12, 12, 13, 12, 13 | 114.9-128.5 | 500.00 pt, 50.0 a notch, monotone |
| off | 1 each | 0 | 500.00 pt, 50.0 a notch, monotone |

The first notch's positions with the setting on: 6, 21, 25, 31, 37, 40, 42, 45, 47, 48, 49, 50 points (VS Code's: 10,
17, 24, 29, 34, 38, 41, 43, 46, 47, 48, 49, 49, 49, 49, 50). At this load IDEiL drew 12-13 frames in the 125 ms
where VS Code drew 15-16, one of them late (6 → 21); the end time and the end position are the same.

Nothing keeps the app awake after an ease (`idle-smooth`: big5k, the setting on, 5 eased notches 300 ms apart, then
the CPU sample of `idle`): 0.60 % of a core over 10 s (`ideil/idle-smooth.cpu`; plain `idle` on ok.lean in the same
stretch 1.00 %), and no frame drawn after the last moving one.

## The parity gates on the merged tree (`parity/`)

`bash scripts/parity.sh --only feel --gate` on this branch with main `e9217b50` merged, load average 21.5 at the start:
**parity: PASS (8 failing rows checked, 25 reported)**. M1 text x: 0 pt with the caret at column 5 and at column 200;
M2 notch 50 pt, burst 50 pt, precise 12.5 pt a GLFW step, every event delivered, monotone, the trackpad trace at
60 Hz 0 % off the 120 Hz one; the report rows: M2 rate 119.8 frames/s, M1 live 119.3 and 120.2 frames/s. Nothing to
fix.
