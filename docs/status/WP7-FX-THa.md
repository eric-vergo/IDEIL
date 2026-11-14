# WP7-FX-THa status: theme designer fixes from RV-TH and QA-TH

Branch `wt-fx-tha` in `../IDEIL-wt-fx-tha`, from main `f5a895b5`. Model: Opus. Spec: the task brief
(no block in `docs/PLAN-7.md`); the records RV-TH (`/tmp/ideil-review/RV-TH-AB.md`) and QA-TH
(`/tmp/ideil-qa/QA-TH-result.json`). Preconditions TH18, TH9, TH8, TH7, TR13 merged.

## Steps

- [x] 0. Worktree set up (symlinks, APFS-cloned `.lake`, `manual/.lake`, `proofs/.lake`).
- [x] 1. Fix proofs about the live functions (`fixOn`, `fixJointOn`); dead path removed; table.
      Statements first (`2d5f205e`), proofs (`33f6b92e`), the dead path (`Edit.fix`, `Edit.fixJoint`,
      `fixPairIn`, `fixPair`) removed and the TH3/TH5b checks pointed at `fixOn` through
      `ThRecipe.fixLive` (`a0651299`), generated pages in their own commit. `proofs-check` PASS (127
      theorems, only the three standard axioms).
- [x] 2. Undo of a pin and a link (own undo step): `applyDerived` pushes an undo entry when the
      design changes but no style does (`ThemeEditor.design`, `pushUndo`). `ea27305b`.
- [x] 3. Filter moves a hidden selection to the first kept row (`setFilter`, `firstKept?`);
      stub (cells, pixels), scenario `THFIX_theme_fixes`, step in `tests/gui/th18_header.txt`. `80d3558f`.
- [x] 4. The reach covers the followers: `ThemeRecipe.readsCh`, `followers`;
      `ThemePreview.reachChannels`, `ReachKey.follow`. `b8…` (see git log).
- [x] 5. Control text: `ThemePalette.controlText` (the theme's text where set, else white or black
      by contrast with the resolved fill); `Paint.KnownSite.readable` in the decoder. `eb7f526d`.
- [x] 6. Slow keys (`m`, `z` after `m`, `o`, `C`, `M`, `s`) off the main thread: the recipe job
      (`AppJob.themeWork`, `ThemeRecipe.work`), the map job (`AppJob.themeMap`, `runMap`), the
      theme jobs' work in their tasks (`IO.lazyPure`), a press kept while the map is decoded;
      `ThBudget.timing` rows, `ThFixes.shellTiming`; before/after frame traces in the decision file.
- [x] 7. IDEiL Dark and Light without failures at Contrast High: chrome.accent solved as text
      (`syntax` tier) on its panes and the tab bar; outline surfaces (rings apart, frame lines).
      Normal digests unchanged (specHash recorded in the test). `eb7f526d`.
- [x] 8. The import line counts the measured failures (`…` until measured). `3d1e7f56`.
- [x] 9. `while` loops (dependsOn, closure, specificity?, allocateCodes); TH/TX6/FX-TX markers. `04526513`.
- [x] 10. `P` at a narrow window; picker hint on a seed. `50c7ec26`.
- [ ] 11. Gate (light); main merged.

Decision file: `docs/decisions/WP7-FX-THa-designer-fixes.md`. Bug rows: `docs/qa/BUGS.md` (RV-TH-AB2,
AB3, AB7, QA10-QATH-01, 02, 03, 06, 08).

## Tests and what each would catch

- `ThFixes` "undo: …" (3): a pin or an equal-colour link that pushes no undo step.
- "filter: …" (4): keys acting on a row the filter hides (cells and pixels); scenario
  `THFIX_theme_fixes`, step in `tests/gui/th18_header.txt` (`expect themeslot = token.string`).
- "reach: …" (5): an edit's change outside the reach (token.keyword, token.string, token.comment,
  editor.text; cells and pixels); the check that the selection's own channel alone misses the
  braces documents the defect.
- "controls: …" (2): a primary button's text below 4.5:1 for 8 presets and 3 synthetic themes.
- "contrast: …" (2): a failure at High for IDEiL Dark or Light in any front end; Normal changed.
- "import: …" (1): the import line's count differing from the Check page's.
- "pair: …", "picker: …" (2): the narrow-window Pair hint; the seed picker's name.
- "jobs: …" (9): a slow key's work on the main thread; edits meanwhile lost or out of order;
  stale answers taken; a press while the map is pending lost.
- `ThBudget.timing` new rows (13 per size) and `ThFixes.shellTiming`: a key's step over 4 ms; the
  work done while the task is made.
- TH3/TH5b Fix checks now through `fixOn`: a regression of the live Fix.
- Proofs: `fixOn_*`, `fixJointOn_*`, `setInk_*` (statement first in `2d5f205e`, `#guard` examples).

## Theorems about theme code, and what the product calls

| Theorem (proofs package) | Product function | Where the product calls it |
|---|---|---|
| `Core.Color.solveL_ok_meets`, `solveL_ok_colour`, `solveL_unreachable` | `Ideil.Core.Color.solveL` | `ThemeRecipe.solveOrExtreme` (the pair's re-solve), `solveOn` (every derived text and mark), `fixOn`, `fixJointOn` (the designer's Fix, Fix all), `fixJointIn` (`pairUp`) |
| `Core.Color.hex_toList` | `Ideil.Core.Color.Rgb.hex` | `ThemeRecipe.toLines` (the `#@ seed.*` lines of `theme.conf`), `Rule.describe` (the card's source line) |
| `UI.ThemeRecipe.fixOn_pinned`, `fixOn_fixed`, `fixOn_keeps_pins` | `ThemeRecipe.fixOn` | `ThemeCheck.preview` (Check page rows, `f`, the card's Fix), `applyEdit` arm `.fixOn` with one surface (`ThemeCheck.edit?` → `fixFailure`, `fixCheck`) |
| `UI.ThemeRecipe.fixJointOn_pinned`, `fixJointOn_fixed`, `fixJointOn_keeps_pins` | `ThemeRecipe.fixJointOn` | `applyEdit` arm `.fixOn` with several surfaces (`fixAll`, the `a` key and the Check page's Fix all), `ThemeCheck.apartOf`, `ThemeEditor.fixAll` |
| `UI.ThemeRecipe.setInk_rest`, `setInk_override_self`, `setInk_override_of_ne` | `ThemeRecipe.setInk` | `fixOn`, `fixJointOn` |
| `UI.ThemeRecipe.get_set`, `get_set_of_ne` | `Seeds.set`, `Seeds.get` | `ThemeRecipe.setSeed` (every seed edit), `fit`, the tray's background chip |
| `UI.ThemeRules.other_other` | `ThemeMode.other` | `pair`, `pairUp`, `switchMode`, `inputsFor` |
| `UI.ThemeRules.inMode_ne_dual`, `inMode_inMode` | `Rule.inMode` | `tintOf?`, `fgRule` (derive), `source` (the list's source column) |
| `UI.ThemeSlot.tab_not_virtual` | `ThemeSlot.tab`, `Tab.isVirtual` | the designer's pages (`Pages.lean`, `Header.lean` pill counts) |
| `UI.ThemeSlot.surface_of_usesFg` | `ThemeSlot.surface`, `paints` | `ThemeRecipe.pair` (`surf`), `declaredPairs`, `ThemeCheck` declared rows |
| `Project.ThemeFile.cleanName_no_hostile`, `cleanName_length` | `ThemeFile.cleanName` | `ThemeFile` reading the `#@` names, `ThemeImport` (the imported theme's name) |
| `Term.ColorQuery.reply_color_bounds` | `ColorQuery.reply` | `Term.Input.oscStep` (the terminal's colour answers) |

Before this package `fixPairIn_fixed` and `fixPair_pinned` were about `fixPairIn` / `fixPair`, which
nothing in the product called since TH7; they are replaced by the theorems above and the two
functions are gone. No other theorem about theme code is about a function the product does not
call.

## Docs to write
- The manual's Proved Properties chapter (`manual/Manual/ProvedProperties.lean`) is regenerated by
  `proofs-check --update` (done); the hand-written `manual/Manual/Architecture/UiThemes.lean:157`
  names `{name}`Ideil.UI.ThemeRecipe.fixPairIn`` (removed): it should name `fixOn` (the designer's Fix of
  one measured pair, on the channel that draws the ink) and `fixJointOn` (Fix all); line 160's
  `fixJointIn` stays (generating the other mode). Until then the manual build fails on that name.
- `manual/Manual/ProvedProperties.lean` lines that the old text described ("the one-click Fix …
  `fixPairIn_fixed`") are gone; the Fix theorems are `fixOn_*`, `fixJointOn_*`, `setInk_*`.
