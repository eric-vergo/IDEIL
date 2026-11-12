# WP7-FE4 status: the editor's scroll kept on a resize

Branch `wt-fe4` (worktree `/Users/eric/Github/IDEIL-wt-fe4`), cut from `c60c641b` (FE1 merged). Model: Opus.
Spec: `docs/PLAN-7.md` §3.1 FE4, decision 25. Decision file: `docs/decisions/WP7-FE4-resize-scroll.md`.

## What changes

- `State.resize` (`Ideil/UI/State/Layout.lean`) no longer resets `scrollCol` to 0 and no longer calls
  `ensureVisible`: both scroll positions of both editor groups are kept and clamped (`State.clampScroll`):
  the vertical one to the last line (the wheel's maximum), the horizontal one to `State.maxScrollCol`
  (the widest line on screen plus VS Code's `scrollBeyondLastColumn` 4 and, with pixel chrome, the 14-point
  overlay scrollbar, less the text width). The caret may leave the view. Live frames (`Loop.liveResize`) take
  the same function (through `closeMenu.resize`).
- QA10-FE101 (the view snapping back to the caret while the wheel scrolls): root cause `RunNav.navTick`, which
  called `ensureVisible` after every navigation answer, among them the mouse-rest hover the wheel's pointer
  position asks for. Now only when an answer moved the caret or the tab. `Ideil/UI/RunNav.lean` is not
  FE4's hot file: a three-line change in `navTick` only (no FE5, EN8 or FE13 package was running).
- The same family: `applyEngineUpdate` (`Ideil/UI/State/Engine.lean`, UI state, not EN5's engine) called
  `ensureVisible` on every update carrying build output, so a running build pulled the view back to the caret
  on each poll; now it clamps only (one line).

## Step log

| Step | Commit | What |
|---|---|---|
| 1 | `4616ad5a` | reproduced QA10-FE101 with a labelled `ensureVisible` (4, 2, 2 snaps in three 60-step wheel runs, none from build data); `resize`, `clampScroll`, `maxScrollCol`; `navTick`; `applyEngineUpdate`; `LeanTests/ResizeScroll.lean`; `run.sh` scenarios `resize-grow-c200`, `resize-bottom`, `resize-split` |
| 2 | `996f731c` and the next | decision file, BUGS rows (QA10-FE101 fixed, FE401, FE402), guide sentence, PURITY row, scenario `08_resize` follows the kept scroll (the cursor's line may leave the view; it was the old reveal) |
| 3 | `00d55d56` | `scrollColAllowed`: the clamp reads each line only up to the scroll plus the width |
| 4 | (this commit) | before/after traces and figures: `docs/qa/round8/resize-scroll/README.md`; `run.sh` `FEEL_SETTLE` |

## Verification

- `LeanTests/ResizeScroll.lean` (15 checks in `ideil-gui-test`): 14 fail on the old bodies, all pass after.
- Traces (hidden instances, `docs/qa/round8/resize-scroll/`): `scrollCol` 91 in every frame of the c200 shrink
  (before 33 → 137), `scrollLine` 0 through a bottom-edge shrink and grow (before 0 → 17), c5 / info unchanged.
- QA10-FE101: three 60-step wheel runs per build: before at most line 144 of 180 (snaps), after 180, no snap.
- `bash scripts/qa.sh --quick`: QA PASS (234 s) on `00d55d56`; main `573d3b1b` merged (clean), QA PASS again (286 s) on 3198b639.

## Not run (the overseer's rule: the full acceptance runs once at the end of the round)

`bash scripts/accept.sh` (engine suite, docs bundle, GUI smoke and regression with goldens, bundle test, menu check,
idle CPU, crash dumps, home guard), the pty stress test (`--quick` skips it).
