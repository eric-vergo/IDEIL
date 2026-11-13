# WP7-TH5b: the designer's recipe saved, loaded and prepared in a job; Fix on both sides

2026-11-13, TH5b. Spec: the task brief (three gaps TH5 reported). Status: `docs/status/WP7-TH5b.md`.
Code: `AppJob.themeRecipe` / `AppMsg.themeRecipe` (`State/Cmd.lean`, `AppMsg.lean`, the runner arm
in `App/Jobs.lean`), `ThemePreview.kick`, `ThemeEditor/Edit.lean` (`recipeNow?`, `queueEdit`,
`applyEdit`, `saveThemeEd`, `recipeMsg`), `ThemeEditor/Keys.lean` (the edit keys, `fixSel`,
`fixPage`), `ThemeRecipe.lean` (`FixResult`, `fixPairIn`, `fixJointIn`, `surfaceIn`, `styleAt`,
`pinWith`, `Edit`, `ThemeSpec.designRecipe`), `Project/ThemeFile.lean` (`designerRecipe`,
`keptRecipe`, `save`, `saveHome`). Tests: `LeanTests/ThRecipeJobs.lean`,
`tests/scenarios/TH5b_theme_recipe_restart.txt`.

## 1. One job prepares every recipe the designer edits

- **Chosen: `AppJob.themeRecipe spec fromFile key`**, issued by `kick` whenever the designer shows
  a theme without a current recipe. The runner reads the theme file's recipe when the theme in use
  is the file's (`themeCustom? == themeSpec`) and its slot lines are that theme's; otherwise it
  takes IDEiL Dark's or IDEiL Light's own recipe, or fits the theme. Reading a file's recipe costs a
  derive (to reconcile it with the slot lines), a fit about 150 ms; both are off the main thread.
  The answer is taken only while the theme of digest `key` is still the one in use.
- *A load job and a separate fit job*: two answers for the same state, and the fit would need to
  know whether the file has a recipe. Rejected.
- *Read the recipe at start-up*: the start-up path would pay a derive for a recipe only the
  designer uses. Start-up still reads the slot lines only (`ThemeFile.choose`, unchanged; measured
  0.85 ms median for a Dark 2026 file without a recipe, 0.93 ms with one, load 10.8).

## 2. An edit made before the recipe arrives is kept and applied when it does

- **Chosen: queue every edit as data (`ThemeRecipe.Edit`) while the recipe is not current**, and
  apply the queue in order, through the same `applyEdit` the keys use, when it arrives; a Save
  asked for meanwhile is made after them. A picker drag keeps one entry (the last colour);
  `z` takes back the newest kept edit; a theme set from outside the designer drops the queue with a
  note. The hint row says the edit is kept; when the recipe arrives it says how many were applied.
- *Apply slot edits to the theme at once and fold them into the recipe on arrival*: immediate
  feedback during the wait, but the fitted recipe would be for the theme before the edits (so a
  rebase), undo would see two entries per edit, and a file's recipe could be dropped as stale by
  the user's own edit. Rejected: the wait is the fit's time, and the kept edits lose nothing.
- *Fit on the first edit, on the main thread* (as before): 152 ms median measured. Rejected.

## 3. Fix: the other side when the own side cannot reach the target; `a` fixes values, not pairs

- **`f` (`fixPairIn`)**: lightness only, never a pin: the lightness nearest the surface that meets
  the target on the foreground's own side (`solveL` on the rounded colour), else on the other side
  (`FixResult.fixed … flipped`), else nothing moves and the hint row says that no lightness reaches
  the target on that surface and what white and black reach (`FixResult.unreachable`). Fix
  measures the colour actually drawn under the text: a surface slot's foreground when the surface
  is a colour swatch (`surfaceIn … onFg`), else its background.
- **`a` (`fixPage`, `fixJointIn`)**: each failing foreground of the page once, against every
  measured pair it draws (failing or not), at the lightness nearest its own that meets all of them,
  on whichever side of each surface. Repeating `f` pair by pair can undo one fix with the next (a
  border on a dark surface and on a light selection) and can break pairs that were fine; a joint
  fix cannot. A value no one lightness can fix (the editor text drawn on both the dark editor and
  bright ANSI swatches) is left alone and counted on the hint row.
- *Move the surface instead*: Fix moves foregrounds only (the owner's rule). Not done.

## 4. No designer key derives the whole theme on the main thread

- The recipe arrives with its environment rebuilt (`ThemeRecipe.env`), undo and Cancel rebuild the
  environment only (the snapshot holds the spec), Fix reads the spec the designer holds, and a pin
  computes its other mode's value for that slot alone (`ThemeRecipe.styleAt`: the environment's
  tints and the backgrounds only of the slots it depends on; equal to `derive`'s for every slot, both
  modes, four recipes). Measured, compiled, under the timing lock (load 10.8): every designer key and
  click 1.3 to 4.7 ms median, worst p95 4.9 ms (`a` fixing the Terminal page); the first colour
  edit 1.05 ms median with the recipe, 0.01 ms while it is prepared (before: the fit and a whole
  derive, 143.3 ms median).

## Defaults taken, pending the owner's review

1. Edits made before the recipe arrives are kept and shown when it arrives (a short wait as the
   designer opens on a VS Code theme), not shown at once.
2. *Preferences: Save Theme* outside the designer keeps the file's recipe when the file's slot lines
   are already the theme's (saving the file's own theme again does not lose its design), and writes
   none otherwise. TH4's default 4 ("`ThemeFile.save` writes no recipe") is narrowed to that.
3. A file's recipe is read when the designer opens, not at start-up.
4. `a` is bound now (the record gives it to TH7, who builds the Check page on it); it fixes values
   against all their pairs at once.
5. The note about slots edited outside names the first slot and the count, once per read of the
   file; it goes with the next key, like every hint.
6. Fix's answer when nothing can reach the target names what white and black reach on that surface
   and suggests changing the surface.
7. The page's hint row still lists `f fix` only (its text is shared with the pixel chrome and the
   goldens; TH7 adds `a`).
