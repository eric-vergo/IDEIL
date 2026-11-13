# WP7-TH9 status: the light and dark pair, and following the macOS appearance

Branch `wt-th9` in `../IDEIL-wt-th9`, from main `05226d45` (TH15, TH6, TH5b, TH5, TH3, TH4, FE6
merged). Model: Opus. Spec: the task brief (no block in `docs/PLAN-7.md`), the theme designer's
architecture record (the Pair view, "changes to planned packages" for TH9), the notes of TH3, TH6,
TH15 and FE6, decision 81 (no colour-blindness view).

## Plan

1. Recipe: both modes kept (the edited mode and the other mode's overrides), generation of the
   other mode (`ThemeRecipe.pair`), the `#@` format extended compatibly; fuzz targets.
2. Designer: Mode Dark|Light switch, Follow macOS control, Pair `P` (cells and pixels).
3. Pair view: two previews of the same scene, one per mode, each resolved with its own palette
   (GUI: two embeds; terminal: two cell copies).
4. Following the macOS appearance: read the system appearance in plain C (no Objective-C), apply
   the matching mode live, web tabs in step; a simulated flip for tests.
5. Tests: contrast of the generated mode, Pair view, appearance flip (hidden GUI script), file
   round trip; pty scenario; timing under the lock.
6. Docs: FEATURES rows, guide, themes chapter, decision file, BUGS rows, API pages.
7. Gate: build `--wfail`, own tests, `qa.sh --quick`; main merged.

## Steps

- [x] 0. Worktree set up (symlinks, APFS-cloned `.lake`, `manual/.lake`; leantex for `proofs/`
      cloned from the main checkout at the pinned revision); build current.
- [x] 1. Recipe: `paired`, `follow`, `pairUp` (re-solve, then a lightness fix pass so every met
      target stays met), `#@ pair = on`, `#@ follow = on`; fuzz keys; the theme file's pair
      (`designerRecipe` takes the other mode); `ThPair` checks (a planted fault, no fix pass,
      fails 10 of them).
- [x] 2. Designer: `m` / Mode switch (generates the other mode the first time), `o` generate again,
      `M` / Follow macOS, `P` / Pair control; header parts and controls in cells and pixels;
      targets `theme.mode:<m>`, `theme.follow`, `theme.pair`, `theme.preview.other`.
- [x] 3. Pair view: `Regions.other`, `ThemePreview.otherStep` (the other mode derived again where
      the recipe changed, `ThemeEditor.otherSpec`), `drawOther`, `Draw.designerEmbeds` (two).
- [x] 4. Following: `ThemeFollow` / `ThemeChoice`, `State.followSystem`, `followMacCmd`, the pick's
      entry and title, a hand pick while following (VS Code), `AppMsg.appearance`,
      `c/ideil_gui_appear.c`, `Backend.systemLight`, `Loop.appearanceEvents`, the script step
      `appearance light|dark`, probe keys `theme`, `follow`, `appearance`, `themepair`; launch
      from the file's `#@ follow = on`.
- [x] 5a. Stub checks (`IDEIL_TH9_ONLY=1`: 84 / 0 with the GUI, loop and timing checks).
- [x] 5b. GUI: a defect found and fixed: an embed's tiles ran past the embed (BUGS QA10-TH9-01;
      `PxFrame.embedTiles`; the check fails without the cut). Hidden run of
      `tests/gui/th9_pair_follow.txt` passes (web page `prefers-color-scheme` follows); registered
      in `scripts/gui-smoke.sh` (flow `th9_pair`). `tests/scenarios/TH9_theme_pair.txt` passes.
      Golden `theme_designer` regenerated (toolbar row and Pair control only; every other 0 px);
      hit digest row 25 re-baselined (32 other rows unchanged). `theme_mouse` hidden run passes.
- [x] 5c. Timing (timing lock, load 16.8): 1440 × 900: seed nudge with the Pair view 6.1 / 7.6 ms
      (one preview 3.9 / 5.0; the other mode's derive 0.19, its draw and resolve 1.9), the light
      background 14.3 / 28.5 (one preview 15.7 / 28.9), window frame two embeds 1.18, one 1.09,
      live resize 4.4 / 4.6; 2560 × 1440: nudge 7.2 / 12.9 (one 5.5 / 8.9), frame 2.5 / 2.4,
      live 6.7 / 10.3. Over the 4 ms budget: the nudge with two previews at both sizes, live
      resize; not hidden.
- [x] 6. Docs: FEATURES rows, coverage map, guide, architecture chapter, THEMES.md, QA-GUI.md,
      decision file, BUGS row, API pages, command reference, purity chapter.

- [x] 7. Gate (the owner's decisions 94 and 95: the light gate, no `qa.sh --quick`). Main
      (`e9217b50`: TH7, FX9, BP7, BP4b, TR15) merged; conflicts in `ColorPicker.lean`,
      `ThemeRecipe.lean`, `ThemeEditor/{Edit,Header,Keys,Preview,Tray}.lean`, `PxThemeEd.lean`,
      `LeanTests/Gui.lean` (my `run` line and timing unit beside TH7's, FX9's units), `BUGS.md`,
      the architecture chapter (both sides kept; the header's failures take TH7's
      `ThemeCheck.Failure`). On the merged head: `lake build --wfail` of `Ideil`, `IdeilGui`,
      `ideil`, `ideil-gui`, `ideil-gui-test`, `ideil-test`, `ideil-engine-test`, `ideil-fuzz`,
      `ideil-gui-product`, `ideil-product`; `IDEIL_TH9_ONLY=1` 84 / 0; `IDEIL_TH_ONLY=1` 176 / 0;
      the stub suite 4480 / 0; unit 1078 / 0; pty theme scenarios 7 / 7 and TH5b, TH7, TH9; fuzz
      PASS (41 targets); goldens PASS (designer golden regenerated on the merged code: the toolbar
      row and the Pair control only); hidden runs of `th9_pair_follow` and `theme_mouse` pass;
      static checks (style, brand, purity, layer, local headers, docs-coverage, api-coverage,
      feature-coverage) pass; manual chapters and API pages build.

## Resume notes

- Done; the integrator lands the branch.
