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
| 1 | `b2a572f9` | scroll state, `PxTile.dy`, the frame (ops while scrolled, `Screen.extra`), the reducer's drawn row, the trace's `sp=` and trace-stats |
| 2 | `f35396b0` | `LeanTests/PixelScroll.lean`; FE5's editor wheel checks and the trace line check read points now |
| 3 | `c4b9037e`, `40d94460`, `10853d5f`, `40e622e1` | decision file, FEATURES row, architecture (UiChrome, Gui) and guide (Window), the M2 trace row (`parity.py`) and the `wheel-trackpad-60` scenario |

| 4 | `2927ee8d` | main `5a111536` merged (TH14, PV3, BP13; clean); Non-Lean chapter and API pages regenerated (no change) |
| 5 | `2780536a` | the M2 traces before and after |

## Evidence

- `ideil-gui-test`: 3985 passed, 0 failed (the `R6B5aHit` digests and `PxEmbed`'s 13 checks unchanged, nothing
  re-pinned). Planted fault (the reducer's drawn-row reading removed): `FAIL: pixel scroll hit: a press on a drawn
  row lands on its line` (the bottom row lands one line up), restored.
- `trace-stats.py --selftest` PASS (a pixel-scroll case added); `parity.py --selftest` PASS (the M2 trace row and
  two plants).

## M2 before and after (hidden instances, the same probe)

The feel runner (`docs/qa/round8/feel-baseline/run.sh`, this branch's copy, under the timing lock) on big5k, 18 point
rows, at 1 pixel a point; "before" is main `378e6eaa` built in a scratch worktree, "after" this branch. Load average
14 to 27 (about twenty agents; this package's own `qa.sh --quick` was running beside the "after" run), so the frame
rates are only indicative; the end batch measures on a quiet machine. Traces and figures:
`docs/qa/round8/pixel-scroll/before/`, `docs/qa/round8/pixel-scroll/after/` ("frames that moved the text": main
frames whose scroll position, `sp` or `sl` × the row height, changed from the frame before).

| Scenario | | events posted / delivered | travel pt | pt per step | frames that moved the text | largest step |
|---|---|---|---|---|---|---|
| `wheel-precise` (100 × 1 pt, 8 ms apart) | before | 100 / 100 | 125.0 | 12.5 | 7 of 86 | 18 pt (a whole row) |
| | after | 100 / 100 | 125.0 | 12.5 | **86 of 98** | **5 pt** |
| `wheel-trackpad` (a swipe, 72 deltas, 8 ms apart) | before | 72 / 72 | 225.88 | 12.5 | 13 of 68 | 18 pt |
| | after | 72 / 72 | 225.88 | 12.5 | **27 of 39** | 31 pt |
| `wheel-trackpad-60` (the same, 16.7 ms apart) | before | 72 / 72 | 225.88 | 12.5 | 10 of 78 | 54 pt |
| | after | 72 / 72 | **225.88 (0 % off the 120 Hz run)** | 12.5 | **48 of 82** | 28 pt |
| `wheel-notch` (40 notches 30 ms apart) | before | the run's injection did not start (0 events) | | | | |
| | after | 40 / 40 | 2,000 | 50.0 | 40 of 50 | 50 pt |
| `wheel-stream` (240 notches at 120 Hz) | before | 240 / 240 | 12,000 | 50.0 | 161 of 169 (80.1 frames/s moving) | 144 pt |
| | after | 240 / 240 | 12,000 | 50.0 | 198 of 207 (99.0 frames/s moving) | 250 pt |

Offsets were monotone in every run. The distances were already right before (FE5 carried the remainder); what changes
is that the text now moves by the event's points in every frame instead of jumping a whole row when enough has
accumulated. M2's "≥ 110 frames/s while moving" was not met under this load (99.0); it is the parity runner's
report-only row.

## Gate

- First `qa.sh --quick` (before the merge): every stage ok but `docs` (`docs-coverage`: the FEATURES row had no
  section in `manual/coverage.tsv`; fixed in `40e622e1`); `engine-unit` passed on its retry.
- On the merged head `2780536a` (main `5a111536`): `lake build --wfail` of `Ideil`, `IdeilGui`, `ideil-gui`,
  `ideil-gui-test`, `ideil-test`, `ideil-engine-test`; `ideil-gui-test`: 4003 passed, 0 failed; `qa.sh --quick`:
  `QA PASS (quick, 355s)`, every stage ok, `engine-unit` on its retry (B6 `evalScratch` timed out under load, as in
  FE11's and FE9b's runs; this package does not touch the engine). Load average 18 to 25.
- Goldens: `scripts/gui-regress.sh --no-idle --flow golden` on the merged head (hidden instances, the owner's watch
  setting honoured): `golden: PASS`, all ten at 0 px (`half_tile` among them).
- Not run (the end batch): `scripts/accept.sh` (the GUI smoke and the rest of the regression flows, the bundle, the
  engine suite in full, idle CPU, the home guard), `scripts/parity.sh` as a whole.

## State

Done; handed back for landing.
