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
