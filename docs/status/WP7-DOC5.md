# WP7-DOC5 status: documentation, first pass

Branch `wt-doc5` in `../IDEIL-wt-doc5`, from main `82cd5d4f`; main merged at `2d8f0022` (FX-TR2c). Model: Opus.
Brief: the overseer's task text (the manual builds again; the packages' "Docs to write"; the theme designer's
documentation; stale screenshots). Preconditions TX8, FX11, FX-TR2a, FX-TR2b, TH18, FE18 merged (markers present).

## Steps

- [x] 0. Worktree set up (symlinks, APFS-cloned `.lake`, `manual/.lake`, `proofs/.lake`); `lake build --wfail` green.
- [x] 1. The manual builds: API pages regenerated (392 modules; the `MathImg` page removed by the generator);
      chapters that named removed declarations repaired (`UiMath`'s bitmap section replaced by the first-frame layout
      with a checked example; `GuiWeb`'s math web view section removed; `GuiRender`, `Term`, `Gui`, `Overview`, `Ui`,
      `UiState`, `GuiTesting`; guide `Math`, `Environment`); the FEATURES rows of the removed variables and renamed
      checks fixed. First full build (`docs-build.sh`, slot): site generated, only coverage failing (those rows).
- [x] 2. The packages' "Docs to write" (FE18, TH18, FX14, FX-TX, FX11, FX15, FX-TR2a, FX-TR2b, TX8, FX-BP, and
      FX-TR2c, which landed while this ran): guide chapters (Math, Environment, Files: trust, quitting, recovery,
      delete, walks; Settings: a new section "Without a Settings Folder"; Lean: engine messages, restarts, Library;
      Editing: paste, control pictures, the marked set; Window: point scrolling, the panel; Blueprint: generated
      sites; MacApp), architecture chapters (UiMath, GuiRender, GuiWeb, Gui, Term, Rt, Engine, Lang, UiViews,
      UiChrome, UiShell, Project, Sites, Testing, Core, UiThemes), docs/QA-GUI.md, docs/MAC-APP.md, SECURITY S-12's
      list, 32 FEATURES rows with their tests and coverage lines, the test-hook variables' rows.
- [x] 3. The theme designer: guide (header and its narrow form, the filter, the Contrast control, the tray and the
      ladder; history words out), architecture (the header's squeezes, the filter, the budgets: reach job, parked
      scenes, failing pairs once per step, the derive's memo; the store sizes; the stage that moved), docs/THEMES.md
      rewritten as the current reference (presets, the designer's keys and targets, the terminal query, the file,
      recipes; the two blocks the tests read kept byte for byte).
- [x] 4. Screenshots regenerated with hidden background instances under the GUI lock (watch mode off for
      docs-shots): `theme-editor` and `welcome`, then every other shot script but `docs_blueprint` (it needs a built
      blueprint project), since all of them predated the Library icon and the status bar's `F1 commands`.
- [x] 5. Checks on the merged head (below).

## Checks

- `LEAN_NUM_THREADS=8 lake build --wfail` (885 jobs) and `lake build --wfail ideil-gui-test`: green after the merge.
- `IDEIL_TH12_ONLY=1 ideil-gui-test` (the checks that read docs/THEMES.md): 53 passed, 0 failed, before and after
  the merge; the Dark 2026 table block of docs/THEMES.md byte-identical to the committed one (`V2Theme` compares it).
- `docs-coverage.sh` PASS (924 rows, 105 variables, 391 modules), `feature-coverage.sh` PASS, `api-coverage.sh`
  PASS, `docs-build.sh --selftest` PASS; `docs-build.sh`: see the result.
- `style-check.sh` PASS (enforced 0; the 15 reports are the research probes under `docs/research/round7/c/probe/`),
  `brand-check.sh`, `purity-check.sh`, `layer-check.sh`, `tests/build/local_headers.sh` PASS.

## Findings

- QA10-DOC501: `scripts/docs-shots.sh` without names also runs `tests/gui/docs_button_mouse.txt`, a smoke flow, and
  fails; naming the shot scripts works.
- QA10-DOC502: the docstring of `Screen.putStr` states the old control-character rule.

## Docs to write

What this pass left for the second documentation pass:

- `docs/MAC-APP.md` and `docs/QA-GUI.md` still carry history and package or round ids in headings and prose
  (`WP3-U3`, `round 5 B8`, `QA-0`, …); only the items of this round were brought to the code. A rewrite to the
  current truth, as docs/THEMES.md got, is open.
- The manual's `blueprint` screenshots (`tests/gui/docs_blueprint.txt`) were not regenerated: they need
  `DOCS_SHOTS_BLUEPRINT` (a built Verso blueprint project); they predate the Library icon in the activity bar.
- The fix packages that land after this pass (FX13 and later) leave their own "Docs to write".
