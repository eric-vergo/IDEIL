# WP7-TH5 status: the preview-first theme designer in cells

Branch `wt-th5` in `../IDEIL-wt-th5`, from main `a5acd9cd` (TH3, TH4, TH13, TH14, FU1, FE9b merged).
Model: Opus. Spec: the theme designer's architecture record (sections 1 to 6, 9 to 12, "TH5"), the
owner's decisions 70 to 74, the mock-up's "Preview first" variant. Decision file:
`docs/decisions/WP7-TH5-designer.md`.

## Plan

1. `ThemePreview/Cache.lean` (no `State`): `PreviewView`, `Key`, `ReachKey`, `Cache`, the scene port
   (closures over the built scene, so the designer state holds no `State`).
2. `ColorPicker.lean`: the designer's state (page, selection, card, list hidden, stepping, scene,
   recipe, undo/redo, hint row, cache, port, job markers).
3. `ThemeEditor/*.lean`: layout, edits (recipe edits with an incremental derive), pages, header,
   list, card, tray, preview, keys; `ThemeEditor.lean` the umbrella and `draw`.
4. `ThemePreview/Kick.lean`: `kick`, `runOwner`, `runProbe`, the two answers; `AppJob.themeOwner`,
   `AppJob.themeProbe`, `AppMsg.themeOwner`, `AppMsg.themePairs`, runner arms, trust rows; the kick
   at the end of `update`.
5. Delete `slotAtSample`, `infoSlotAt`, `sampleState`, `sampleLayout`, the status strip; the pixel
   list and sample painters (`PxThemeEd`, `PxThemeSample`) draw nothing until TH6.
6. Tests: the acceptance (`LeanTests/ThDesigner.lean`), the rewritten theme tests, the pty
   scenarios 72 and 86, digest row 25, compiled timing under the timing lock.
7. Docs: FEATURES row, guide, themes chapter, decision file, BUGS rows, API pages.
8. Gate: build `--wfail`, own tests, `qa.sh --quick`; main merged.

## Steps

- [x] 0. Worktree set up (symlinks, APFS-cloned `.lake`); build current.
- [x] 1-5. Cache, state, designer modules, kick and jobs, deletions (`a9d595de`).
- [x] 6. Tests: `LeanTests/ThDesigner.lean`, rewritten theme checks (Unit, F4Fixes, W5ThemeMouse,
      V6Pages, V7Polish, R6F2Misc, Wheel, GuiFeatures, WorkspaceTrust table), pty 72, 86 rewritten,
      129 added; digest row 25 re-baselined. `ideil-gui-test` 3977 / 0, `ideil-test` 1078 / 0,
      the four theme scenarios pass. Timing (timing lock, load 14.0): seed nudge 1.21 ms median,
      1.23 ms p95; reach 1.45 / 1.53 ms.
- [x] 7. Docs: FEATURES rows, guide, themes chapter, decision file, BUGS rows, API pages.
- [x] 8. Gate: `qa.sh --quick` QA PASS (301 s) before the merge (the first run failed on a missing
      coverage-map row and the stub suite's 120 s limit: the scene-probing checks moved to the
      `th-provenance` stage). Main (`f5621a3a`, LB3, FE12, BP13, BP16) merged at `c4204cae`: conflicts
      in `App/Jobs.lean`, `AppMsg.lean`, `State/Cmd.lean`, `TrustPolicy.lean`,
      `LeanTests/WorkspaceTrust.lean`, both sides kept. Build `--wfail` with the test executables;
      `ideil-gui-test` 4022 / 0, `ideil-test` 1078 / 0, `th-provenance` 71 / 0, scenarios 62, 72, 86,
      129 and `test_f6.py` pass; `qa.sh --quick` QA PASS (531 s; gui-test, gui-test-home and
      engine-unit passed on their retry, load 27 to 35).

Not run (end-of-round batch): `accept.sh`, the goldens, the GUI scripts (`tests/gui/theme_mouse.txt`
and the other theme scripts are TH6's to rewrite), a hand test.
