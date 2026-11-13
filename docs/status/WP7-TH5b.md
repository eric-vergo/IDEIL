# WP7-TH5b status: the designer's recipe saved and loaded, the fit off the main thread, Fix on both sides

Branch `wt-th5b` in `../IDEIL-wt-th5b`, from main `016698d1` (TH3, TH4, TH5 merged). Model: Opus.
Spec: the task brief (no block in `docs/PLAN-7.md`). Decision file:
`docs/decisions/WP7-TH5b-recipe-jobs.md`.

## Plan

1. Fix on both sides (`ThemeRecipe.fixPair`): the foreground's own side first, the other side when
   its own cannot reach the target, a plain reason when neither can; the designer's hint says
   which. Closes QA10-TH5-02.
2. The recipe job (`AppJob.themeRecipe`, `AppMsg.themeRecipe`): started by `kick` when the designer
   shows a theme without a current recipe; reads the theme file's recipe when the theme in use is
   the file's, else fits the theme (or takes an IDEiL preset's recipe); a stale answer is dropped;
   edits made before it arrives are queued and applied when it does; the source column shows
   `preset` until then. No fit or whole derive on the main thread for a designer key or click.
3. Save from the designer writes the recipe (`AppJob.saveThemeHome` carries it); a save asked for
   before the recipe arrives is made when it does; Preferences: Save Theme outside the designer
   writes no recipe. Slot lines edited by hand win, become overrides, and the hint row says so
   once.
4. Tests: `LeanTests/ThRecipeJobs.lean` (model, file round trip, outside edit, stale answer,
   queued edits, Fix cases and property, fix all on a page), a pty scenario (save, restart, load),
   compiled timing of every designer key and click under the timing lock, start-up read timing.
5. Docs: FEATURES row, guide, themes chapter, decision file, BUGS row closed, API pages.
6. Gate: build `--wfail`, own tests, `qa.sh --quick`; main merged.

## Steps

- [x] 0. Worktree set up (symlinks, APFS-cloned `.lake` and `manual/.lake`).
- [x] 1. Fix on both sides (`fixPairIn`, `FixResult`), the drawn surface (`surfaceIn`), `a`
      (`fixPage`, `fixJointIn`: each value against all its pairs).
- [x] 2. The recipe job (`AppJob.themeRecipe`), kept edits and Save (`ThemeRecipe.Edit`,
      `queueEdit`, `recipeMsg`); `ensureRecipe` gone; `styleAt` for the pin's other mode.
- [x] 3. Save writes the recipe (`saveThemeHome sp r?`); `ThemeFile.save` keeps a file's recipe for
      its own theme only; outside edits named on the hint row; picker close keeps a seed edit that
      changes no style (QA10-TH5b-03).
- [x] 4. Tests: `LeanTests/ThRecipeJobs.lean` (stub: shortcuts, job, file, Fix; th-only: `f` and
      `a` on Dark 2026, timing), `tests/scenarios/TH5b_theme_recipe_restart.txt`; the theme tests
      that edit before the recipe feed its answer (`LeanTests.Support.withRecipe`). `ideil-test`
      1078 / 0, `ideil-gui-test` 4096 / 0, th-only 75 / 0, the scenario passes.
      Timing (compiled, timing lock, load 10.8): every designer key and click 1.3 to 4.7 ms median,
      worst p95 4.9 ms; first colour edit 1.05 ms (recipe ready), 0.01 ms (being prepared); before:
      143.3 ms; start-up read 0.85 ms (no recipe) / 0.93 ms (with), code unchanged.
- [x] 5. Docs: guide, themes chapter, THEMES.md, FEATURES row, coverage row, decision file, BUGS
      (QA10-TH5-02 closed; QA10-TH5b-01 to 04), API pages.
- [x] 6. Gate: main (`f2a088d5`) merged at `d51ad28b`: `qa.sh --quick` QA PASS (1057 s; unit,
      gui-test and gui-test-home passed on their retry: other packages' timing checks under load).
      Main (`c5d22788`, EN9) merged at `5e606342` (only shared ledgers overlap): purity chapter and
      API pages unchanged; build `--wfail` with the test executables; `ideil-test` 1078 / 0,
      `ideil-gui-test` 4128 / 0, scenarios TH5b, 72, 129 pass; `qa.sh --quick` QA PASS (371 s;
      th-provenance passed on its retry: this package's timing check, contended mid-stretch, so an
      over-budget stretch is now measured once more, each row keeping its better run).

      Main (`39596fc0`, TH6) merged at `5cd74223`: conflicts only in the shared ledgers
      (`LeanTests/Gui.lean`, `lakefile.lean`, `docs/FEATURES.md`, `docs/qa/BUGS.md`,
      `manual/coverage.tsv`; both sides kept); TH6's `ThPixel` timing took the removed
      `ensureRecipe` and now takes the recipe's answer (`ThDesigner.withRecipe`). Build `--wfail`
      with the test executables; `ideil-test` 1078 / 0, `ideil-gui-test` 4128 / 0, scenarios TH5b,
      62, 72, 86, 129 pass; th-only 105 / 3 at load 32 (the three timing checks, TH14's, TH5's and
      this one, all contended); `qa.sh --quick` QA PASS (1340 s; unit, gui-test and gui-test-home
      passed on their retry; th-provenance passed, its timing not comparable at load 63).

Not run (end-of-round batch, by the rules of this run): `accept.sh`, the goldens, the GUI scripts,
a hand test in the GUI. The parent was not built to run the new scenario on it (it fails there by
construction: the parent's Save writes no `#@` line).
