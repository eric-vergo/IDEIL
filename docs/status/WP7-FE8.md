# WP7-FE8 status: the `SplitView` core, pure, with properties

Branch `wt-fe8` (worktree `/Users/eric/Github/IDEIL-wt-fe8`), cut from `e5c2be6d`. Model: Opus.
Spec: `docs/PLAN-7.md` §3.1 FE8, decision 3. Decision file: `docs/decisions/WP7-FE8-point-first.md`.

## What changed

- `Ideil/UI/Layout/SplitView.lean` (new, pure, imported by the `Ideil/UI/Layout.lean` umbrella): the port of
  Code-OSS `splitview.ts` at `ba311972` — `layout` (by priority, or by saved proportions), `resizeCore` /
  `resizeSnap` (Code-OSS `resize`), `distributeEmptySpace`, `relayout`, `resizeView`, `setViewVisible` with
  the cached size, `distributeViewSizes`, `saveProportions`, the sash drag (`dragStart`, `dragTo`, `dragEnd`,
  `findFirstSnapIndex`); `minimumSize` / `maximumSize` for nesting; `offsets`; the part table `SplitView.Part`;
  and IDEiL's `layoutFit` (hides snap views when the container is below the minimums). Lists and folds, one
  structurally recursive scan; no `partial`, no `while`.
- `LeanTests/SplitView.lean` (run by `ideil-gui-test`; lakefile row `SplitViewTests`): 31 checks — FE4's two
  measured cases, sash drags and snap, hide / show, `resizeView`, `distributeViewSizes`, the editor column, and
  eight properties over 2000 generated split views each.
- Credit: module docstring *References*; `docs/THIRD-PARTY.md` (FE8 block in "VS Code layout and scrolling
  logic (ported)"); `mac/Credits.html` (FE8 block).
- Architecture: `manual/Manual/Architecture/UiViews.lean`, section "The Split View" (with a checked example)
  and the Modules entry. API pages regenerated.

## Step log

| Step | Commit | What |
|---|---|---|
| 0 | `05bc6de8` | worktree set up; status file |
| 1 | `cfd7c055` | module and tests (31 checks pass; three planted faults each caught: priority order dropped, rounding to floor, snap limit without the half minimum) |
| 2 | `6fd2b770` | credit, decision file, architecture section, api pages |
| 3 | `cb0c4ec5`.. | line lengths; manual example within Verso's 60 columns |
| 4 | merge | main `09c5a012` merged (clean); `--wfail` build, test executables, doc-check, style, brand, purity, layer, feature-coverage, docs build: pass; gui stub 3278 / 0, unit 1073 / 0, engine 354 / 0 |

## Verification

- `LeanTests/SplitView.lean`: 31 / 31 (run through a scratch main over `SplitViewTests.run`). Non-vacuity of the
  generated cases (of 2000): feasible container 1155; one High view within its limits 386; proportional with
  saved proportions and two or more views 1600; `layoutFit` hiding a view 245; drags with all views shown 875.
- Planted faults (reverted): visiting views without priorities (5 checks fail); `⌊w × s / Σw⌋` instead of
  rounding (1); a snap limit without the half minimum (3).

## The quick gate

First `qa.sh --quick` (load 70–105): QA FAIL with only load-sensitive stages: `unit` (50k first frame < 150 ms,
2 MB paste), `gui-test` (R6M2 timing; passed on its retry), `gui-test-home` (the same binary), `engine-unit` and
`pty` (timeouts), `docs` (the new example's line over Verso's 60 columns: fixed). Re-run alone: gui stub, unit,
engine all pass; the four failing pty tests (`test_responsive_while_busy`, `test_65_progress_lens`,
`test_resize_storm`, `test_T1_git_stash_refresh`) pass alone; docs build passes.

Second `qa.sh --quick`, on the merged head `a16105d2` (load 45–55): every stage ok except `engine-unit` and
`pty`, both exit 124 (the stage timeouts, 120 s and 900 s). Alone on the same head: `ideil-engine-test`
354 / 0 (it needs more than 120 s at this load); the pty suite `Ran 245 tests in 921.778s OK (skipped=4)`.

Main merged again (`d106845d`; conflicts in the `LeanTests/Gui.lean` and lakefile test rows with TX9, both
kept): `--wfail` build and every test executable, gui stub 3353 / 0 (split view 31 / 31), doc-check, style,
api: pass. The new `fuzz` stage (TR10, from main) fails on main's own code, not this package's:
`web-location: shown "/Ð%2F" for the site path "/%c3%90%2F"` (the site-path decoding against TR10's oracle);
reported to the overseer.

Third merge of main (`12342733`; lakefile test-row conflict with FE7, both kept): `--wfail` build and every
test executable including `ideil-fuzz`, gui stub 3353 / 0 (split view 31 / 31; one load-timing failure on the
first run, clean on the re-run), doc-check, style, api: pass. FE3's VS Code M1 figures agree with the core
(decision file §5).

Fourth merge of main (`03f860d5`, main `701e1033`; `LeanTests/Gui.lean` import conflict with the Documentation
button tests, both kept; lakefile merged cleanly): purity chapter and api pages regenerated (no change);
`--wfail` build of the library and every executable; gui stub 3365 / 0 (split view 31 / 31; one R6M2 timing
failure at load 49 on the first run, clean on the re-run at load 59).

Fifth merge of main (`df01b0ed`, main `4d93b368`; `LeanTests/Gui.lean` and lakefile test-row conflicts with
FE15's search-scale tests, both kept): purity chapter and api pages regenerated (no change); style and
doc-check pass; `--wfail` build of the library and every executable; gui stub 3450 / 0 (split view 31 / 31;
one R6M2 timing failure at load 43 on the first run, clean on the re-run at load 37).

## Not run (the round's rule: the full acceptance runs once at the end of the round)

`bash scripts/accept.sh`, the pty stress test (`--quick` skips it).
