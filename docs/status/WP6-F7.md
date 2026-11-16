# WP6-F7 status: window resizing (QA9-801, QA9-802)

Branch `wt-f7` (worktree `/Users/eric/Github/IDEIL-wt-f7`), cut from main `7238ebda`. Model: Opus.
Decision file: `docs/decisions/WP6-F7-resize.md`. No subagent used.

## Outcome

Both fixed. **QA9-801**: every edge and corner resizes (the top ones too); a press on the title row outside
AppKit's resize margin still moves the window. **QA9-802**: live frames went from 60 a second (13–15 ms each, 2
display refreshes apart) to 115–119 (3.2 ms, 95–99 % one refresh apart) at 1000 × 700 points, and from 24 to 106
a second with two groups, a web tab and the panel at 2240 × 1115. Decision: `docs/decisions/WP6-F7-resize.md`.

| Commit | What |
|---|---|
| `899d0352` | `c/ideil_gui_titlebar.m`: a press where the frame view's own hit test returns the frame view (AppKit's resize margin) goes on to AppKit; `IDEIL_GUI_LIVE_LOG=1` logs each title-row decision |
| `3819aeed` | `c/ideil_gui_shape.c`: rlgl gets a batch of 16 vertex buffers (`IDEIL_GUI_BATCH`); the live log splits Lean side / compose / swap |
| `5ab5eaa6` | `Ideil/Term/Screen.lean` `Screen.set` in place; `c/ideil_gui_runq.c` (new): text runs queued, drawn by the main thread before its next job; `c/ideil_gui_px.c` stores chrome ops without a hand-off |
| `9ca57678`, `ee74f4f5` | `tests/gui/a4_live_check.sh` (zones, minimum size, title drag, pacing, captures; in mac-smoke's locked part), `tests/gui/a4_probe.py` (`--animated`, `--transition`), `LeanTests/WindowResizeDrag.lean` (library `R6F7Tests`, 9 checks) |
| `9ff187fe`, `ae75ee14` | decision file, BUGS QA9-801 / 802, the User Guide's window (`Guide/MacApp.lean`), `IDEIL_GUI_LIVE_LOG` / `IDEIL_GUI_BATCH` in `Guide/Environment.lean`, the architecture chapters (`Gui.lean` threads and live resize, `GuiRender.lean` shapes and the title row), FEATURES row, PURITY ledger |

Main merged: `10dbfd03` (W1's watch mode, F-8) at `e5a5bc99` (one conflict, the `ideil_gui_extra_a` member list: both kept).
F-8 had reworded the two brand-gate lines on main, so the allow entries added here were dropped again.

## Defect 1: the zones (in-process drags, `tests/gui/a4_live_check.sh`)

| Zone (press 1–2 pt inside, 40 pt out and back) | `7238ebda` | after |
|---|---|---|
| left, right, bottom, bottom-left, bottom-right | resize | resize |
| top, top-left, top-right | **nothing** (the title row's monitor took the press as a window drag; a posted drag cannot show the move) | resize, opposite edges fixed, back exact |
| minimum size: top-left +150 +150 from 700 × 480 | **nothing** | stops at 640 × 420, bottom-right fixed |
| title row away from the controls | (no log in that build) | `title press 750 16 drag`, size kept |

Earlier wider probe (insets −3 … +3 at each zone): `docs/qa/round7/f7/zones_pre_7238ebda.txt`, `zones_fix1.txt`; the
whole check on the old build: `check_pre_7238ebda.txt`, on the final code: `check_final.txt`.

## Defect 2: pacing (this display, 2560 × 1440 at 1×, 120 Hz; in-process drags, `IDEIL_GUI_LIVE_LOG=1`)

| Case | before (`7238ebda`) | after |
|---|---|---|
| the check's drag (1000 × 700 pt, two Lean tabs, events 4 ms apart) | 72.6 frames/s; 28 % of intervals one refresh, the rest two; whole frame 11.9 ms | 114.9–119.2 / s over four runs; 95–99 % one refresh; whole frame 3.1–3.3 ms (Lean side 1.2, compose 1.3, swap 0.6) |
| one Lean file + one tab at ~1000 × 800 (`/tmp/f7/pace.sh`) | 60–65 / s, all intervals 2 refreshes; compose + flush 9.4 ms | 116 / s, 97 % one refresh (after the batch fix alone) |
| ~1900 × 1000 pt | 52–56 / s | 109 / s, 91 % one refresh |
| two groups, a web tab, the panel, 2240 × 1115 pt | **24.0 / s**, intervals ~5 refreshes (41 ms); layout 14.9 ms | **105.8 / s**, 87 % one refresh; layout 1.4 ms, whole frame 7.5 ms |
| the owner's recording (for comparison) | 33.8 size changes / s, 16.7 / 33 ms alternating | — (a physical drag; see below) |
| content size = window size at presentation (captures during drags) | 39 of 40 exact, 1 one step apart | 40 of 40 exact (`check_final.txt`); 0–2 of 20 one step apart in other runs (A4's residual) |

What each fix bought, measured one after another at ~1000 × 800 (load average 2–6): batch buffers 1 → 16: compose
9.4 → 1.6 ms, 60 → 116 frames/s; run queue + chrome ops without a hand-off: ~440 → ~10 hand-offs, Lean side
4.5 → 2.9 ms; `Screen.set` in place: the heavy layout's `screenOf` 14.9 → 1.4 ms. Ruled out with numbers: a 60 Hz
timer (live frames do not wait), a double vsync (swap 0.8–1.2 ms; swap interval 0 changed nothing), the 2×
offscreen path (not set by the bundle), web-view moves (0.06–0.15 ms).

## Not worse

| What | before | after |
|---|---|---|
| keystroke frame, real app (`IDEIL_GUI_TRACE=1` `frame` lines, 20 pid-posted characters, two runs each) | median 12.1 / 12.1 ms, p90 15.9 / 16.0 | median **3.7 / 4.1 ms**, p90 16.0 / 16.1 (p90 is `EndDrawing`'s 60 fps wait) |
| idle CPU (`accept.sh` idle-cpu) | 0 % | 0 % (60–70 ms of CPU in 10 s) |
| goldens | — | 0 px (gui-regress PASS, none regenerated) |
| memory | raylib's batch 1.4 MB | 16 × 4096 quads ≈ 11 MB (and as much on the GPU) |

## Acceptance (`ee74f4f5`, main `10dbfd03` merged)

`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib bash scripts/accept.sh`: **ACCEPT PASS (14 checks)**, wall 416 s, GUI lock
held 163 s; home-guard PASS (no change to 638 paths); crashdump 0 new. Rows: build, qa (QA PASS full), pty (241 OK),
engine (309 / 0), docs-bundle, gui-smoke, gui-regress (golden PASS), mac-free, bundle-test, menu-check, mac-locked (its new
row `live-resize (8 zones, pacing)`: zones 11 of 11, pacing 118.2 / s, 98 % one refresh), idle-cpu, crashdump, home-guard:
all PASS. Two earlier runs failed on things of mine, fixed: two manual lines over 100 columns and the FEATURES row for
`IDEIL_GUI_BATCH` (run 1); `"${a[@]}"` of an empty array under `/bin/bash` 3.2's `set -u` in the check (run 2; its zones
and pacing passed in that run).

## What only a physical drag can confirm (for the owner)

The posted presses go through AppKit's real dispatch and live-resize loop, and the margin is AppKit's own hit test,
but the window server's routing of the real pointer is not exercised, and a title-row move cannot be shown by a
posted drag. Recipe: open IDEiL on a file and drag each edge and corner where the pointer turns into a resize
arrow, including the top edge and top corners (they resize, the opposite edge stays; the minimum is 640 × 420), then
drag the title row between the search box and the right-hand buttons (the window moves) and double-click there (it
zooms, or minimises per System Settings); Option-drag an edge (symmetric). A screen recording of a fast corner drag
should show the window and its text moving together at every step. `IDEIL_GUI_BATCH=1` (raylib's single buffer) shows
part of the old stutter for comparison.

## Not done / open

- The Option-drag and the double-click on an edge are AppKit's (the monitor leaves both to it); not exercised.
- A display with another scale (one display here), as in A4.

## The recording (owner, 2026-11-12 11:15, 1× display at 120 Hz)

QuickTime region capture, 1212 × 1032 px at 1 px per point, variable frame rate: 464 frames in 13.4 s, at
most 60 per second (frame intervals are multiples of 16.7 ms), so it shows what changes at 60 Hz but cannot
resolve 120 Hz. The window is resized from the bottom-right corner from 2.47 s to 7.5 s (shrink and grow in
circles). Measured per frame (`docs/qa/round7/f7/rec_edges.txt`: frame, time, the window's right and bottom
outline in px, found as the light outline pixel followed by black):

| What | Value |
|---|---|
| recorded frames during the drag | 247 in 5.0 s (49 / s) |
| window size changes during the drag | 168 in 4.97 s: **33.8 per second** |
| interval between size changes (in 120 Hz ticks) | 2 ticks (16.7 ms) 80 ×, 4 ticks (33 ms) 70 ×, 3 / 5 ticks 15 ×; median 25 ms |
| size step per change | median 10 pt, p90 29 pt |
| content vs frame | content laid out at the window size in every frame looked at (toast close button, scrollbar and status bar at a constant offset from the outline: `rec_corner_166_185.png`, crops anchored to the measured corner) |
| pointer vs corner | the pointer runs 20–40 pt ahead of the corner while moving fast (frames 179–184) |

So the stutter is the window being resized only ~34 times a second, at an irregular 16.7 / 33 ms cadence,
in steps of 10–30 pt, on a 120 Hz display: not a stretched or stale frame.
