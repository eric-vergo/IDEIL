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
- [x] 11. Gate (light); main `5746ce81` merged at `e44cf46e` (conflicts in `AppMsg.lean`,
      `State/Cmd.lean`: main's export question kept, the package markers left out; `ThemePalette.lean`,
      `lakefile.lean`, `docs/qa/BUGS.md`: both sides; a generated API page: main's). Three TH14 frame
      digests re-recorded in their own commit (`6fcb2760`: the quick pick's selected row in Dark+).
      On the merged head: `lake build --wfail` (default targets, `ideil`, `ideil-gui`, `ideil-test`,
      `ideil-gui-test`, `ideil-engine-test`, `ideil-fuzz`, `ideil-product`, `ideil-gui-product`);
      `IDEIL_THFIX_ONLY=1` 331 / 0 with the timing (load 5.8: every row within its budget);
      `IDEIL_TH_ONLY=1` 229 / 0; `IDEIL_TH9/TH7/TH18/TH6/TH12/TH15_ONLY` 84, 31, 30, 34, 53, 27 / 0;
      `IDEIL_FXTR2C_ONLY=1` 383 / 0; unit 1082 / 0; fuzz `theme-import`, `settings-recipe`,
      `settings-theme-file` PASS; theme scenarios (62, 72, 86, 129, TH5b, TH7, TH8, TH9, TH18,
      THFIX) 11 / 11; `test_th16.py` OK; hidden flows `theme` (theme_mouse, check_mouse,
      th18_header), `th12_slots`, `th9_pair`, `th8_import`, `v7_theme` pass; goldens PASS (0 px);
      style, brand, purity, layer, local headers, trust-suites, theme-sync, proofs PASS.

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
- `manual/Manual/Guide/Themes.lean` (the themes chapter):
  - line 125: the import line's *contrast problems* now count the pairs the Check page lists
    (measured on the imported theme's scenes), shown as `contrast problems …` until measured.
  - lines 200-205 (the filter): when the filter hides the selected value, the selection moves to the
    first value it keeps on the page (the probe line follows), so the keys act on a row you see.
  - lines 299-301 (Undo): a pin, and a link that changes no colour, are undo steps of their own.
  - line 352 (the outline): the outline (GUI) and the underline (terminal) also cover the values that
    follow the selection through a link (the interpolation braces follow the keyword colour), since
    an edit of the selection changes them.
  - the Mode switch, `o`, `C` and Follow macOS: the hint row says `<edit>: being prepared…` until
    the theme changes (the other mode is generated, the theme derived, off the main thread); keys
    pressed meanwhile are applied after it, in order; `z` before it takes the edit back.
  - a scene not shown yet, and after a mode switch: the preview is drawn at once and pointing works
    when its map arrives a moment later (a click meanwhile selects then).
  - `P` in a window too narrow for two previews: the hint says the Pair view needs a wider window
    (the view stays on and shows when the window is wide enough).
  - Contrast High: IDEiL Dark and IDEiL Light have no contrast problem at High either.
  - buttons, the Mode switch's lit segment, badges and the quick pick's selected row draw their text
    white or black, whichever reads, when the theme gives no text colour for them.
- `manual/Manual/Architecture/UiThemes.lean`:
  - line 157: `{name}`Ideil.UI.ThemeRecipe.fixPairIn`` names a removed function (the manual build
    fails on it): the designer's Fix is `ThemeRecipe.fixOn` (one measured pair, on the channel that
    draws the ink: `setInk`), Fix all `fixJointOn`; `FixResult` stays; line 160's `fixJointIn` stays
    (used by `pairUp`). The proved properties are `fixOn_*`, `fixJointOn_*`, `setInk_*`.
  - lines 303-313 and 348-352 (the jobs): two more jobs: `AppJob.themeWork` (`ThemeRecipe.work`:
    `pairUp` and a whole derive for `.mode`, `.generate`, `.follow`, `.contrast`, the edits
    `ThemeRecipe.heavy` names; `ThemeEditorState.work?`; `State.startWork`, `drainPending`,
    `workMsg`; stale answers dropped by `workKey`) and `AppJob.themeMap` (`ThemePreview.runMap`, the
    value probe decoded off the main thread for a scene not shown yet or a value-key change;
    `Cache.mapPending`, `ThemeEditorState.mapWant?`, `mapMsg` by `mapDigest`; a press meanwhile is
    `pickWant?`, made by `State.pickPending`). Every theme job's work runs inside its task
    (`IO.lazyPure`).
  - line 303 (the reach): nudged channels are `ThemePreview.reachChannels` (the selection's and its
    followers, `ThemeRecipe.readsCh`, `followers`); `ReachKey.follow`.
  - line 551 (provenance): `Paint.KnownSite.readable` (white or black chosen for a control's text);
    the surface of an outline drawn apart from the fill under its centre is what lies under the middle
    of its left edge; a frame's line is judged on the cell under the middle of its left edge.
  - the palette: `ThemePalette.controlText`, `readableOn`, `controlRatio`.
- `manual/Manual/ProvedProperties.lean`: regenerated by `proofs-check --update` (done here).
- FEATURES rows (each with its test in `LeanTests/ThFixes.lean`): undo of a pin or link ("undo: …");
  the filter moves a hidden selection ("filter: …", scenario `THFIX_theme_fixes`, flow
  `th18_header`); the reach covers followers ("reach: …"); readable control text ("controls: …");
  IDEiL Dark/Light at High ("contrast: …"); the import line's measured count ("import: …"); the slow
  keys behind the jobs ("jobs: …", `ThBudget.timing`, `ThFixes.shellTiming`).
- Screenshots: none of the goldens moved (all 0 px); an import preview of a light theme without
  button colours now shows Accept in black.
