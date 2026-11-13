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
