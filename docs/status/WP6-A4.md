# WP6-A4 status: live resize (QA8-308)

Branch `wt-a4` (worktree `/Users/eric/Github/IDEIL-wt-a4`), cut from main `0305ce8` (main had not moved at
acceptance). Model: Opus (no Sonnet subagent used). Brief: `docs/PLAN-6.md` "A4". Decision:
`docs/decisions/WP6-A4-resize.md`. Stub checks: `LeanTests/R6A4Resize.lean` (library `R6A4Tests`, run by
`ideil-gui-test`, 13 checks).

## Outcome

**Fixed** with the primary approach (the fallback was not needed). During AppKit's live resize, the zoom
animation and full-screen changes the window is laid out and drawn at its new size every resize step;
the old stretched frame is gone.

| Piece | What |
|---|---|
| `c/ideil_gui_live.m` (new, 76 lines) | GLFW's window-size and content-scale callbacks chained after raylib's; inside `ideil_gui_end`'s poll the hook has the Lean thread draw a live frame; elsewhere it wakes the loop; `ideil_gui_present_only` (swap, no `PollInputEvents`); `IDEIL_GUI_LIVE=off` (old behaviour), `IDEIL_GUI_LIVE_LOG=1` |
| `c/ideil_gui_main.c` | a second job slot: the Lean thread, waiting in `ideil_gui_on_main`, takes the live-frame request and its raylib calls run on the main thread from inside the resize callback |
| `c/ideil_gui.c` | `_end` = `ideil_gui_compose` + `EndDrawing` (with `ideil_gui_in_poll` set); `_begin` repaints after a live frame |
| `IdeilGui/Loop.lean` | `liveResize` (the shown state at the new size: `pxSync`, `fitGrid`, `closeMenu.resize`, `prepareFrame`, `screenOf`; `frame … (live := true)`, `webSync`), `screenOf` (shared with `present`), `liveShown` / `liveAfter`, the hook installed in `run`, the next `step` repaints |
| `IdeilGui/Backend.lean` / `Raylib.lean` / `Stub.lean` / `Render.lean` | `drawOnly`, `setLiveHook`; stub `drawOnly` logs `live frame <w> <h>`; `frame` takes `live` |
| `IdeilGui/Probe.lean` | probe key `window` (the size the frame was laid out for) |
| `c/ideil_gui_inject3.m` (new, 96 lines) | test hooks `drag`, `anim`, `zoom`, `fullscreen` (in-process) and the size probe `IDEIL_GUI_LIVE_MARK=1` |
| `scripts/mac-drive.sh` | `axsize <w> <h>` (AX on the pinned pid's window) |
| tests | `LeanTests/R6A4Resize.lean`; `tests/gui/a4_resize_mouse.txt` (in `gui-smoke`); `tests/gui/a4_live_check.sh` + `tests/gui/a4_probe.py` (real AppKit live resize, by hand under the GUI lock) |

## Real input (in-process, guarded)

`scripts/mac-drive.sh selftest` first (exit 0). Instances started by hand with the isolation env,
`IDEIL_ENGINE=off`, `IDEIL_GUI_INJECT`, `IDEIL_GUI_LIVE_LOG=1`, `IDEIL_GUI_LIVE_MARK=1`; quit by `kill`
of the pid started. Every press is in-process (`drag` lines); captures by `screencapture -l <wid> -o -x`
(passive), checked with `tests/gui/a4_probe.py`. Shots `docs/qa/round7/a4/` (downscaled to 1200 px),
probe outputs `docs/qa/round7/a4/probe_live_{on,off}.txt`.

| Path | Enters AppKit live resize? | Result | Shot |
|---|---|---|---|
| in-process drag, press just inside the bottom-right corner (shrink 300 × 220 pt, grow back, 120 steps 25 ms) | **yes** (`inLiveResize` 1 in all 266 live-frame log lines per run) | `a4_live_check.sh`, 12 runs, 204 captures during the drags: **0 stretched**; 197 drawn exactly for the window size, 7 one resize step apart (4–6 px, see below); by hand before the script, 2 drags, 50 captures: 50 exact | `a4_after_shrink_c12.png`, `a4_grow_c20.png` |
| the same with `IDEIL_GUI_LIVE=off` (the old behaviour, baseline) | yes | **38 of 40 stretched** (the 2 matching ones were taken before the drag started); by hand: 24 of 25 | `a4_before_live_off_c20.png` (squashed text, traffic lights scaled) |
| in-process drag, press just outside the frame | no (posted events are routed by window, not by the server's resize border) | — | |
| `zoom` (green button `zoom:`, animated) and back | yes (`inLiveResize` 1) | 12 scripted runs + 1 by hand, 108 captures: 107 exact, **1 stretched** (one run; not kept; not reproduced in 8 further runs; most likely the one-step lag below with zoom's large steps). `IDEIL_GUI_LIVE=off`: 3 of 8 stretched | `a4_zoom_c04.png` |
| `fullscreen` (enter, leave) | resizes once at the end of the animation | 28 captures: 0 stretched; full screen without the traffic-light inset, the lights back in the title row after leaving | `a4_fullscreen_c05.png`, `a4_fullscreen_exit_c12.png` |
| `anim` (20 `setFrame:display:` steps from inside AppKit's dispatch, not live resize) | no | 20 live frames, one per step | |
| AX size (`mac-drive.sh axsize`, 3 sizes) | no; arrives outside the poll (the wake path) | 4 captures exact (the loop's own frame) | |
| scripted `resize … pt` (`tests/gui/a4_resize_mouse.txt`, gui-smoke) | no | `expect window`, `expect target card:status` at 1440 × 900, 900 × 600, 1200 × 760: all ok | `a4_resize_900.png` |
| math bitmaps during a drag (`tests/fixtures/math/Doc.lean`, `mathPreview = on`) | yes | 20 captures: 19 exact, 1 one step apart; the KaTeX bitmaps drawn at their places in every frame | `a4_math_c08.png` |
| web tab during a drag (View ▸ Open URL in Web View… by AX on IDEiL's menu, Enter pid-posted) | yes | 20 captures exact; the WKWebView fills the editor card in every capture (its rect within one cell of the window edge, the cell grid's quantisation, as at rest) | `a4_web_c10.png` |
| a display with another scale | not available (one display) | **not verified** (same code path: the content-scale callback) | |
| a physical drag with the mouse | — | **not verified** (global input; Eric) | |

"One resize step apart": the frame was drawn for the size of the neighbouring step (the new frame's
swap and the window's new size reach the screen separately); the probe counts it apart from a stretch.

## Measurements

| What | Value |
|---|---|
| live frames per second while dragging (200 drag events in 2.3 s, no captures) | **50.3** (116 frames; AppKit coalesces the events) |
| the same with `screencapture` running in a loop (`a4_live_check.sh`) | 34.4–34.7 |
| Lean side + compose up to the swap, per live frame | mean 3.6–6.0 ms, max 7.5–17.6 ms (980–1500 pt windows); full screen 2560 × 1440 pt: 12–17 ms |
| whole live frame incl. the vsync wait in the swap | 16–19 ms |
| idle CPU (`gui-regress`) | **0 %** (20 ms of CPU in 10 s idle) |
| idle CPU (`top`, 10 s, Layout.lean open) | A4 0.15 %, baseline `0305ce8` 0.12 % |
| keystroke frame, real app (`IDEIL_GUI_TRACE=1`, 20 keys pid-posted, incl. `EndDrawing`'s vsync wait as in WP6-M2) | A4 median **15.14 ms**, p90 16.72; baseline `0305ce8` (same machine, same file) median 15.33, p90 16.77 |
| keystroke frame, stub (`R6M2` timing in `ideil-gui-test`) | off 3.1 ms, on 3.6 ms (unchanged range) |

## Acceptance (`e7c7b82` + docs; main `0305ce8`, not moved)

| Check | Result |
|---|---|
| `scripts/qa.sh` (build `--wfail`, unit, gui-test, gui-test home leak, purity, brand self-test + gate, engine unit, abbrev / theme sync, feature coverage, pty with `IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`) | **QA PASS** (604 s): unit 1076/0, gui stub 2577/0, engine-unit 303/0, pty 224 OK |
| `home-leak-check.sh` × 3 test executables | nothing written under HOME (all three) |
| `scripts/gui-smoke.sh` (GUI lock) | PASS, incl. `a4_resize_mouse` |
| `scripts/gui-regress.sh` | PASS (idle CPU 0 %; goldens 0 px) |
| `scripts/bundle-app.sh --test` | OK `dist/IDEiL.app` (worker PASS) |
| `scripts/mac-menu-check.sh dist/IDEiL.app` | PASS |
| `scripts/mac-smoke.sh` | MAC SMOKE PASS (incl. bundle, mathlib-check) |
| `tests/gui/a4_live_check.sh` | 12 runs (4 with 20 captures per drag, 8 with 2–4): 11 PASS, 1 FAIL (1 zoom capture stretched, above) |
| `tests/engine/run.sh` | not run (not an engine package) |

Incident to note: the first `mac-menu-check.sh` run was started before `dist/IDEiL.app` existed in the
worktree (a quoting slip skipped `bundle-app.sh --test`), so it fell back to `/Applications/IDEiL.app`
and launched a second instance of it (`open -n`, its own throwaway config; quit by the script) and failed
on its older menu names. Nothing in `/Applications` was changed; the check passed on the worktree's
bundle afterwards.

## For Eric (by hand)

1. Physical drag: open IDEiL with a file, drag the window's bottom-right corner slowly to the minimum size
   and back: the text, tabs and status bar should be laid out at every size during the drag (no squashed
   or blurred frame, traffic lights stay at the left of the title row). Before / after:
   `IDEIL_GUI_LIVE=off` gives the old stretched frames.
2. If a second display with another scale is available: drag the window from one display to the other;
   the text should be sharp on both, with no stretched frame on arrival.

## Open notes

- Residual: for one compositor frame the window server can show a frame one resize step before / after its
  window size (4–6 px here); a frame scaled by a few pixels for one frame. Not fixable from the app
  without CAMetalLayer-style transactions (GLFW's NSOpenGL view).
- Pages of web tabs reflow asynchronously in WebKit's process; the native view's frame follows each live
  frame, its contents can lag a step.
- `bgFrameMs` / `bgIdleMs` and M2's math queue are unchanged; a live frame asks for no formula (a formula
  that scrolls into view during the drag gets its bitmap after the drag).
