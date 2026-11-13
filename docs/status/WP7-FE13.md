# WP7-FE13 status: pixel scrolling in panes, lists and the remaining tab kinds

Branch `wt-fe13` (worktree `/Users/eric/Github/IDEIL-wt-fe13`), cut from main `1a4f5742` (FE12, FE15, EN8,
FU1 merged). Model: Opus. Spec: `docs/PLAN-7.md` §3.1 FE13 and the task brief; FE12's model
(`docs/decisions/WP7-FE12-pixel-scroll.md`). Deviation from the plan's block, by the owner's decision 48: no
scroll settings, so no smooth-scroll setting and no ease.

## Plan

1. A pure helper `Ideil/UI/RowScroll.lean` (a position as the first row and the points of it scrolled out;
   rows of any height); `Mouse.nextRow` and the hit map's `nextRow` (a press on the row shown in part under
   the last whole row).
2. Quick pick.
3. Explorer tree.
4. Panel lists (Problems, Search, References, Sorries, Audit).
5. Hover.
6. Infoview.
7. Non-text tabs: diff, Markdown preview (the editor tile, FE12's path), Welcome.
8. The editor's sliders follow the sub-row offset.
9. Trace field and M2 per surface (feel runner scenarios), stub tests at every sub-row offset.
10. Docs, FEATURES, decision file, gate, main merged.

## Step log

| Step | Commit | What |
|---|---|---|

## State

In progress: step 1-2.
