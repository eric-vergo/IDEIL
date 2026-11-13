# WP7-TH15 status: the GUI preview compositor

Branch `wt-th15` in `../IDEIL-wt-th15`, from main `39596fc0` (TH6, TH14, TH5, FE6, FE9b, FE11, FE12,
FE13 merged). Model: Opus. Spec: the theme designer's architecture record (sections 1 to 12, "TH15",
14, 16), the owner's decisions 70 to 74, 78 and 81; the notes of FE9, FE9b, FE11, FE12, FE13, TH5 and
TH6. Decision file: `docs/decisions/WP7-TH15-compositor.md`.

## Plan

1. Guard on the parent: the digest of `IdeilGui.screenOf` for every `R6B5aHit` scene, recorded in
   `tests/th/screen-digests.txt` before anything changes.
2. `Ideil/UI/Draw/Embed.lean` (`designerEmbed`) and `Ideil/UI/Draw/Frame.lean` (`frame`);
   `screenOf := Draw.frame`; `kick` in `liveResize`; `PxFrame.moveOp` replaced by
   `ChromeOp.translate`.
3. The cache in the GUI: the scene composed at the preview's point size (`Size.px`), its map in
   points, the frame resolved with the scene's own palette for the embed.
4. Pointing by points (`SlotMap.at?`), outlines as 1-point strokes from `Cache.reach`, no caption;
   the list's pointing hand reads the drawn row.
5. Tests: `LeanTests/ThCompose.lean` (embed = alone translated, the guard, decode / owners / reach
   on the composed scenes, own palette, caps); ThPixel and theme scripts updated; digest row 25.
6. The designer golden (own commit); the timing under the lock; the manual's chapter and shot.
7. Gate: build `--wfail`, own tests, `qa.sh --quick`; main merged.

## Steps

- [x] 0. Worktree set up (symlinks, APFS-cloned `.lake`); build current.
- [x] 1. Guard recorded on the parent (`13948912`): `tests/th/screen-digests.txt`, 33 states.
- [x] 2-4. `Draw.frame`, `Draw.designerEmbed`, `screenOf := Draw.frame`, `kick` in `liveResize`,
      `ChromeOp.translate` in `clipRun`; the cache composes the GUI scene in points; pointing by
      points, stroke outlines, no caption; the list's pointing hand (`2b7f0103`).
- [x] 5. `LeanTests/ThCompose.lean` (26 checks, `IDEIL_TH15_ONLY=1`), ThPixel and two theme
      checks moved to the composed frame, `theme_mouse.txt` (hidden run passes), digest row 25
      (`dd2180b8`). Planted faults: no kick in the live resize, the hand on the cell's row: each
      fails its check.
- [x] 6. Golden `theme_designer` (`golden: PASS`, every existing golden 0 px, watched as the
      owner's toggle says); timing under the lock (load 11.5): 1440 × 900 within every budget,
      2560 × 1440 over in four rows; docs, decision, BUGS, API pages.
- [x] 7. Pointing found every point inside a card answering for its outline (the manual shot's
      probe line named `chrome.editorGroupBorder` over the editor's text): `OpMark.edge`,
      `OpMark.hits`, a check that fails with the old answer (`da13ff47`). The manual shot
      `theme-editor` regenerated, hidden, under the GUI lock.
- [x] 8. Gate. First quick gate (before merging main): only `purity` (Non-Lean chapter stale) and
      `docs` (a coverage row) failed; fixed. Main merged twice (TH5b, FX7; then TX4, BP4, DOC4):
      the theme suites' filters moved into `thSuites` (the test main hit its recursion limit),
      `withRecipe` in the timing, the golden script waits for the recipe and the designer golden
      regenerated (TH5b's header counts). On the final merged head: `lake build --wfail` of
      `Ideil`, `IdeilGui`, `ideil-gui`, `ideil-gui-test`, `ideil-test`, `ideil-engine-test`;
      `IDEIL_TH_ONLY=1` 132 / 0; the stub suite 4135 / 0; `QA PASS (quick, 595s)` (`gui-test`,
      `gui-test-home` on their retry); hidden `theme_mouse` passes; goldens: `theme_designer` and
      the v3 / half-tile goldens 0 px, `m2_golden_doc` (TX4's) fails by 3455 px.
