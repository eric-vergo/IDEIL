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
      Timing (compiled, timing lock, load 17.8): every designer key and click 1.4 to 5.0 ms median,
      worst p95 7.4 ms; first colour edit 1.10 ms (recipe ready), 0.02 ms (being prepared); before:
      152.7 ms; start-up read 0.94 ms (no recipe) / 1.04 ms (with), code unchanged.
- [x] 5. Docs: guide, themes chapter, THEMES.md, FEATURES row, coverage row, decision file, BUGS
      (QA10-TH5-02 closed; QA10-TH5b-01 to 04), API pages.
- [ ] 6. Gate: `qa.sh --quick`; main merged; rebuild; own tests again.
