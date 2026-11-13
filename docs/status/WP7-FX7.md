# WP7-FX7 status: far jumps in very large files (QA10-FX203, QA10-FX205)

Branch `wt-fx7` (worktree `/Users/eric/Github/IDEIL-wt-fx7`), cut from main `f2a088d5`. Model: Opus. Spec: the
task brief (no PLAN-7 block). Bug rows: QA10-FX203, QA10-FX205 (both closed). Decision file:
`docs/decisions/WP7-FX7-far-jumps.md`. Preconditions FX2, FE12, TX9 merged (`/tmp/ideil-merged/`).

## Outcome

`scripts/parity.sh --only big` (hidden instances, the timing lock held by the runner), the parent build and this branch
minutes apart, load average 7–8:

| M6 | parent `f2a088d5` | branch | VS Code (`tests/parity/vscode/run.sh large`, load 8) |
|---|---|---|---|
| far jump, C-End: the slowest frame's work | 1,163 ms | 2.6–2.7 ms (input to swap 4.8 ms) | 12 ms input to the first frame showing the lines |
| far jump, Go to Line 375000: the slowest frame's work | 887 ms (while the number is typed) | 1.7–2.7 ms | 9 ms |
| far jump, the scroll bar's thumb dragged to the end | 1,185 ms | 3.7–3.9 ms | no figure (a CDP slider drag did not move VS Code's view) |
| open: Go to File Enter to the text drawn | 115.8 ms | 94.9–117.5 ms | 112 ms |
| key work at the end, median / p95 | 5.26 / 6.40 ms | 5.65–5.99 / 7.28–7.33 ms (keys during the catch-up; see below) | key to swap 4.4 / 11.0 ms |

The catch-up task (`lexahead` lines of the frame trace): 1,158–1,206 ms for 500,001 lines at load 6–12; 3.1–4.4 s at
load 22–28; a rebase after typing 3.9 ms. Meanwhile the visible lines show the guessed window's colours, which equal the
exact ones on the parity file (comment lines) and on all of 25,276 sampled Mathlib lines with the 1,000-line look-back.

Phase bench (`IDEIL_FAR_JUMP_BENCH=1 ideil-gui-test`, load 6–8): the far-jump frame (reducer, `prepareFrame`, hit map,
screen) 1.1–1.5 ms at 500,001 lines, 1.1–2.2 ms at 5,001 lines; the parent 1,172 / 875 / 1,070 ms (C-End / Go to Line /
scroll bar) against 12.4 / 8.7 / 10.6 ms. Keys at the end before the catch-up: `prepare` 0.66 ms, after: 0.65 ms (the
math window kept across edits).

## Checks (each fails on the parent, passes here)

Parent run: `/tmp/fx7-parent` (main `f2a088d5` with `LeanTests/FarJump.lean` ported: the parts that use the new API
removed, load 16): FAIL "far jump: the frame after C-End, Go to Line and a scroll-bar click …" (1,172 ms vs 12.4 ms),
FAIL "far jump: the frame lexes at most its budget …", FAIL "far jump: a frame drawn before the catch-up shows no
colours of an earlier text" (valid reached the end: the frame lexed everything), FAIL "large file: the reducer's step for
the engine outline …" (90.6 ms vs 0.9 ms). Branch: all pass (`ideil-gui-test` 4102 passed, 0 failed).

Fuzz `edit-caches`: each case runs with the editor's budget and with a budget of two lines (windows, catch-ups asked,
answered after more edits, rebased); the windows are lex chains of the current text; after the catch-up every state,
the frame spans and the math spans equal a scan from nothing. 2,000 inputs plus `--long` runs of 120–180 s (up to
492,000 inputs) pass; planted faults (the window not cut at an edit; a stale answer adopted) are found at once.

## Step log

| Step | Commit | What |
|---|---|---|
| 0 | `bd534304` | worktree set up; status file |
| 1 | `6734ef24` | frame budget, guessed windows, catch-up task and its adoption; big-file outline merge in a task |
| 2 | `a3360f2e` | `LeanTests/FarJump.lean`, fuzz extension, look-back from the Mathlib statistics; math window keyed on the lexer guesses |
| 3 | `962fbf88` | parity rows for the far jumps (IDEiL, VS Code harness) |
| 4 | `3591911f` | rebase without the log; math window kept across edits; catch-up trace line |
| 5 | `cfed9665` | `VSCODE.md` rows, `parity.py` VS Code numbers |
| 6 | `8fc976ae` | decision file, BUGS rows, architecture chapters (UiViews, UiEditing), API pages, ledger |
| 7 | `33632783` | main merged; gate passed on the merged head |

## Gate

- First `qa.sh --quick` (before the merge, load 36–44): `docs` failed on this package's chapter (`{name}` for a module;
  fixed), `gui-test` failed alone on `LB3 shell runGit: Cancel ends git and its child within a second` (not this
  package), `pty` timed out with `test_qa6_a10_big_paste_is_fast` at 361 s of CPU and 655 s wall; the same test passes
  alone (0.33–0.42 s CPU, also beside 40 busy processes) and the whole pty suite passed alone (260 tests, OK); a
  simulated paste of 40,000 lines in 2 kB pieces with the catch-up answered every fifth piece costs 0.45 ms a piece.
- Main `39596fc0` merged (one conflict in `TrustPolicy.lean`, both sides kept; `LeanTests/Gui.lean`'s `main` reached
  the recursion limit with both sides' lines, so this package's four lines became two: `FarJump.benchesAsked`,
  `FarJump.runWithKeys`); `lake build --wfail` of `Ideil`, `IdeilGui`, `ideil`, `ideil-gui`, `ideil-test`,
  `ideil-gui-test`, `ideil-engine-test`, `ideil-fuzz`; `qa.sh --quick` on the merged head `33632783`:
  `QA PASS (quick, 452s)`, every stage ok (`ideil-gui-test` 4135 passed, 0 failed).
- Paired parity runs on the merged head at load 58–60 (noisy): far jumps parent 1,196 / 898 / 1,214 ms, branch 11.2 /
  12.2 / 14.5 ms; keys median 5.5 (parent) vs 6.1 ms (branch), p95 11.8 vs 24.8 ms (two spikes); the catch-up 6.1 s
  at that load, so all 30 keys ran beside it. At load 7–8 the keys were 5.26 / 6.40 ms (parent) against 5.65–5.99 /
  7.28–7.33 ms (branch, before the math window was kept across edits). The end batch should re-measure the key row on
  a quiet machine.
- Not run: `scripts/accept.sh` (the round's batch), goldens, the GUI smoke.

## Resume notes

- Done; the parent worktree was removed. Scratch left: `/tmp/fx7-parity-{parent,branch2,branch4,final-parent,
  final-branch}` (parity run directories), `/tmp/fx7-vscode3` (VS Code's figures), `/tmp/fx7-pty.log`,
  `/tmp/fx7-qa{1,2}.log`.
