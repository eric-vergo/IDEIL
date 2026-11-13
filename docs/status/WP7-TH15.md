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
