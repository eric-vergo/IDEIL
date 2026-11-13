# WP7-FE12 status: pixel scrolling in the editor

Branch `wt-fe12` (worktree `/Users/eric/Github/IDEIL-wt-fe12`), cut from main `378e6eaa` (FE11, FE10 merged).
Model: Opus. Spec: `docs/PLAN-7.md` §3.1 FE12, `docs/research/round7/VSCODE-PARITY.md` 2c, the task brief.

## Plan

1. Scroll state: `EditorDoc.scrollSub` (hundredths of a point, below the cell height) beside `scrollLine`;
   the wheel moves the editor by whole points (VS Code's integer scroll position); reveal (keys, jumps)
   puts a row at the top (sub 0); the terminal keeps lines.
2. Layout: `PxTile.dy` (the editor tiles drawn `dy` hundredths of a point higher); `tilePt`, `cellAt?`
   follow it; the hit map follows the offset; the sliders keep the viewport.
3. Frame: an editor tile with an offset becomes `clip`, `tile` (its rows and the row after them, drawn
   into the canvas row below the text: `Screen.extra`), `unclip` before the `.tiles` marker; at offset 0
   the frame is as before (goldens, digests, embeds unchanged). Caret, decorations, gutter marks and
   formula images follow and are clipped to the text area.
4. Reducer: presses, drags, hovers and the context menu on the partly shown bottom row land on its line.
5. Trace (`sp=`), trace-stats travel, the M2 trackpad trace at 60 and 120 Hz.
6. Tests, docs, decision file, gate, main merged.

## Step log

| Step | Commit | What |
|---|---|---|
| 0 | `5f57a88e` | worktree set up; status file |
| 1 | `see git log` | scroll state, `PxTile.dy`, the frame (ops while scrolled, `Screen.extra`), the reducer's drawn row, the trace's `sp=` and trace-stats |
| 2 | | `LeanTests/PixelScroll.lean`; FE5's editor wheel checks and the trace line check read points now |
| 3 | | decision file, FEATURES row, architecture (UiChrome, Gui) and guide (Window), the M2 trace row (`parity.py`) and the `wheel-trackpad-60` scenario |

## Evidence so far

- `ideil-gui-test`: 3985 passed, 0 failed (the `R6B5aHit` digests and `PxEmbed`'s 13 checks unchanged, nothing
  re-pinned). Planted fault (the reducer's drawn-row reading removed): `FAIL: pixel scroll hit: a press on a drawn
  row lands on its line` (the bottom row lands one line up), restored.
- `trace-stats.py --selftest` PASS (a pixel-scroll case added); `parity.py --selftest` PASS (the M2 trace row and
  two plants).
