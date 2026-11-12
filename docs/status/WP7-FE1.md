# WP7-FE1 status: per-frame instrumentation

Branch `wt-fe1` (worktree `/Users/eric/Github/IDEIL-wt-fe1`), cut from `ae46c73d`. Model: Opus. Spec: `docs/PLAN-7.md`
§3.1 FE1. Decision file: `docs/decisions/WP7-FE1-trace.md`.

## The trace format, version 1 (stable: FE2, FE3 and FE4–FE6 read it)

`IDEIL_GUI_TRACE=1` turns on every line below, on stderr; `IDEIL_GUI_LIVE_LOG=1` alone gives the `ft` lines of
live frames (beside its existing `live …` lines). Each line is a tag followed by `key=value` words separated by
single spaces. **Readers ignore keys they do not know; later versions only add keys at the end of a line and
never change a key's meaning** (a change of meaning would be `v=2`).

Units: times are **nanoseconds of `CLOCK_MONOTONIC_RAW`**, which is the clock Lean's `IO.monoNanosNow` reads on
macOS (C and Lean stamps are directly comparable; `ft-clock` checks it); `0` means "none". Lengths are **window
points**. The display refresh is not in the trace (the reader takes it as an argument, default 120 Hz).

| Line | Printed by | When | Keys |
|---|---|---|---|
| `ft-clock` | C (`c/ideil_gui_trace.c`), then Lean (`IdeilGui.FrameTrace.clockLine`) | once each, while the window opens | `v`, `src=c\|lean`, `t` (the two `t` should be within a few tens of ms, Lean after C) |
| `ftc` | C, at the end of `ideil_gui_end` (main frames only) | every main frame, right before that frame's `ft` | `v`; `n` C frame number; `b` the frame's drawing began (`ideil_gui_begin`); `w` the work ended (composition and the GL batch flushed, before the swap); `s` the swap returned; `p` the frame call ended (after the 60 Hz wait and the event poll); `in` the GLFW callback time of the earliest input drained into this frame (0: none); `ni` inputs drained (key, char, button and scroll callbacks); `nw` scroll callbacks among them; `q` the event poll began (after the wait) |
| `fwh` | C, in GLFW's scroll callback | each scroll event as GLFW delivers it (inside the event poll) | `v`, `t`, `dx`, `dy`: GLFW's offsets (a mouse notch: ±1 line; precise trackpad deltas: points × 0.1), positive `dy` = up |
| `ft` | Lean (`IdeilGui.FrameTrace`) | every drawn frame: `k=main` from `Loop.present`, `k=live` from `Loop.liveResize` | see below |

`ft` keys, in order: `v`; `n` Lean frame number (main and live together); `k` `main` or `live`; `t0` the start
of the loop step that drew the frame (live: the live frame's start); `tw` the last idle wait's wake since the
previous drawn frame (0: none; main only); `tl` the Lean side handed the frame to the backend (layout and
composition done, before the drawing calls); `te` the backend returned (main: after swap, wait and poll; live:
after the swap); `win=<w>x<h>` the window; `grid=<cols>x<rows>` the reducer's grid; `cell=<w>x<h>` the editor cell in hundredths of a point (the line height is `h / 100`); `tx` the editor text's left
x (the first text column of the focused group); `ed=<x>:<w>` the editor card; `side` the side bar card's width
(0: hidden); `info` the infoview's width (its tile; 0: closed); `sl`, `sc` the active document's `scrollLine`,
`scrollCol`; `cl`, `cc` the caret's line and column; `ev` the events the reducer got for this frame (summed
over steps that drew nothing); `wv`, `wh` the frame's vertical and horizontal wheel events as the reducer got
them, signed hundredths of a step (`+` down / right; `+0` / `-0`: unknown size, e.g. a scripted `wheel` step),
comma-separated, `-` for none; `wrem` the wheel accumulator's remainder in points (`-` until FE5 adds the
accumulator). Without pixel chrome `win`, `ed` are `-` and `tx`, `side`, `info` 0. FE12 will add the pixel
offset as a new key at the end.

Pairing: a main frame's `ftc` is the last `ftc` before its `ft`. `fwh` lines are printed while the poll runs,
before the `ftc` of the frame that drains them; a frame's `nw` says how many of the oldest undrained `fwh` lines
are its own.

## The reader: `scripts/trace-stats.py`

`python3 -I scripts/trace-stats.py [--refresh HZ] [--json] [--from NS] [--to NS] <log>...` prints, per log: frame
counts (and frames drawn with no input), the `ft-clock` difference, frame work (`ftc.w − ft.t0`), swap, main-frame
pacing (rate, share one refresh apart, intervals), input to swap (upper bound, exact for woken frames, lower bound,
callback to swap, scripted step to swap), wheel (lines and points per event, rate while moving, monotone per
gesture, raw GLFW events), resize (live-frame pacing; ranges of `tx`, `content_x`, `side`, `info`, `sc`; the side
bar's changes with the window and editor widths; a track per 100 points of window). `--selftest` checks it on a
synthetic trace. The definitions are in its docstring; the first frame (the launch's) is left out.

## Baseline

`docs/qa/round8/feel-baseline/` (`run.sh`, a trace and its figures per scenario, `README.md` with the table and
the Explorer-width answer).

## Step log

| Step | Commit | What |
|---|---|---|
| 1 | `99536f6f` | `c/ideil_gui_trace.c` (new): `ideil_gui_end_frame` (EndDrawing's steps), stamps, `ftc` / `fwh` / `ft-clock`; `c/ideil_gui.c`, `_input.c`, `_mbtn.c` call it; `IdeilGui/FrameTrace.lean` (new) and `Loop.lean`: `ft` lines |
| 2 | `90f12e04` | `scripts/trace-stats.py` with `--selftest`; `cell` in `ft` |
| 3 | `8b4d9bd6` | `LeanTests/FrameTrace.lean` (11 stub checks, library `FrameTraceTests`) |
| 4 | `5526ff32` | `q` in `ftc` (input-to-swap bounds), `docs/qa/round8/feel-baseline/` (run.sh, traces, figures, README), decision file, manual (Gui chapter, Environment guide), PURITY rows, FEATURES row, BUGS QA10-FE101 |
| 5 | `401c43b8`, `7263e8a8`, `edaa5574` | API pages; main `8072ccf9` merged (clean); the Gui chapter without package ids (style gate) |

## Acceptance

Run 1 (after the merge): ACCEPT FAIL on two rows: `style` (two package ids in the Gui chapter, mine: fixed in
`edaa5574`) and `home-guard` (`~/Library/Preferences/org.ideil.harness.vscode.plist` changed at 16:03 during
the run: written by FE3's VS Code harness, not by this package). Run 2 (`edaa5574`): FAIL on `mac-locked` only (live-resize: one zoom capture stretched in the first attempt, pacing 74 / s in the retry, load average 27); run 1 had passed that row at 119 / s. Run 3 (`2181fc65`, main `8072ccf9` merged): **ACCEPT PASS (14 checks)**, wall 574 s.

