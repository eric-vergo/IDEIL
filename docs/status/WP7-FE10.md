# WP7-FE10 status: the terminal on the split view, sessions in points

Branch `wt-fe10` (worktree `/Users/eric/Github/IDEIL-wt-fe10`), cut from main `2cf8b27e` (FE9, FE9b merged).
Model: Opus. Spec: `docs/PLAN-7.md` §3.1 FE10. Decision file: `docs/decisions/WP7-FE10-terminal-sessions.md`.

## What changed

- `Ideil/UI/Layout/Cells.lean`: `computeBase` sizes the terminal's panes with `SplitView` in cells
  (`cellRow`, `cellGroups`, `cellColumn`); which panes are shown is still the terminal's rule (it cannot clip);
  `splitRightWidth` gone.
- `Ideil/UI/Layout/SplitView.lean`: `layoutFit`, `Item.fitHidden`, `fitOrder` removed; `laidOut`,
  `fixedItem`, `item` (from `Points.lean`) and `proportionalOf` shared. `Points.lean` uses them.
- `Ideil/UI/SessionText.lean`: `Session` in points (`sidebarPt`, `infoPt`, `panelPt`, `splitRatio`,
  `splitPt`); no cell key written; the old form read (`Session.ofOld`); the default cell and the conversions.
- `Ideil/UI/Session.lean`: `State.sessionPanes` (what is saved), `applySessionPrefs` (cells derived from the
  points; the GUI's split gets its proportions back).
- Tests: `LeanTests/CellLayout.lean` (8 checks), `LeanTests/SessionPoints.lean` (12 checks), fixtures
  `tests/fixtures/session/old-{terminal,gui}.session` (written by the parent commit's code), pty
  `test_editor.py::EditorTest.test_narrow_terminal_panes`; `LeanTests/SplitView.lean` without the three
  `layoutFit` checks; `W2Session`, `T1Coverage` on the point fields; the fuzz tokens with the old keys.
- `tests/parity/ideil/parity.py`: "M1 text x" failing; the side bar row counts "never changed" as met.
- Docs: decision file, FEATURES rows (FE10 block) and the renamed check, BUGS row QA10-FE1001, the guide's
  Sessions, the architecture (Layout and Cell Views: The Layout, The Split View; Project: settings files), API
  pages, THIRD-PARTY.

## Step log

| Step | Commit | What |
|---|---|---|
| 0 | `310fafa9` | worktree set up; status file |
| 1 | `9836b20f` | the terminal on the split views; `layoutFit` removed; `CellLayout` tests; pty test |
| 2 | `fc2d0035` | sessions in points, the old form read, fixtures, `SessionPoints` tests |
| 3 | `5e6727d2`, `2891f801`, `9b22679b` | parity rows; decision file, FEATURES, BUGS, guide, architecture, API pages |
| 4 | `ffa54a81`, `ba13d6af` | status; manual coverage rows; the pty comparison with the parent |
| 5 | `c72e2736` | main `77b6adf5` merged (Gui.lean imports, BUGS and coverage rows of both sides kept) |

## Verification

- **Same terminal layout**: the old `computeBase` against the new over 3,711,360 inputs: 0 differ
  (decision file §1). Planted fault (the editor keeping its minimum when the row overflows): 1 check fails.
- **Stub suite** `ideil-gui-test`: 3761 passed, 0 failed; **unit** `ideil-test`: 1073 / 0.
- **Fuzz**: `ideil-fuzz` seeds 7, 11, 23 at 20,000 inputs: PASS (the session target draws the old keys).
- **Ratio across a session**, the same scenario on the parent commit's code (a scratch copy in `/tmp`) and on
  the branch: 1440 points, split 377 : 803, restored at 1200 points: parent 220 : 720, branch 300 : 640.
- **Parity** (`bash scripts/parity.sh --only feel`, two runs on the branch, load 20 and 10):
  `parity.py series` over FE9's final traces and the two runs: text x 0 / 0 / 0 points (both carets, failing
  row passes); rate 114.7 to 120.5 frames a second; one refresh 73 to 79.8 %; the side bar row "never
  changed (met)" except run 1's `resize-c5`, whose window ran 970 → 80 points (not 1500 → 600) and so reached
  the side bar's limit (editor 228 → 222 points in the frame the side bar first shrank). `--selftest`: PASS.
- **pty suite, screen by screen**: the whole suite on the parent's binaries (a scratch copy) and on the
  branch: 254 OK and 255 OK (4 skipped each); of the 227 last screens both wrote, after normalising the
  scratch folders' names, pids, durations and the engine's progress and check marks, 15 differ, every one
  in a run's timing (a file still elaborating, a build log, a commit hash, the monkey test's stop); no pane
  moved or changed size (decision file §3).
- **Goldens**: not run (the GUI's layout code is unchanged in what it computes: `laidOut`, `fixedItem`, `item`
  moved, `groupsOf` on `proportionalOf` with the same value; the stub suite's 33 pinned hit and frame digests
  are unchanged).

## Gate

- `bash scripts/qa.sh --quick` before the merge, load 13 to 26: on `ffa54a81` `QA FAIL (quick, 365s)` with
  `docs=FAIL(1)` only (the two new FEATURES rows had no `manual/coverage.tsv` section; fixed in `ba13d6af`),
  then on `ba13d6af` `QA PASS (quick, 432s)`, `gui-test-home` and `engine-unit` passed on their retry (the first attempts ran
  into the 120 s stage cap under load; their first logs are empty).
- On the merged head `c72e2736`: `lake build --wfail` and all 14 executables (product ones included);
  `ideil-gui-test` 3964 / 0, `ideil-test` 1073 / 0, `ideil-fuzz` PASS, the new pty test OK; then
  `QA PASS (quick, 467s)` (`engine-unit` on its retry).

## Not run

`bash scripts/accept.sh` (the round's end batch), the golden suite (`scripts/gui-regress.sh`),
`scripts/gui-smoke.sh`, the pty stress test (`--quick` skips it), a visible window.

## State

Done; handed back for landing.
