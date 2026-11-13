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
| 1-2 | `f78c2f11` | `RowScroll`, `Mouse.nextRow` and the hit map's `nextRow`, the quick pick |
| 3-4 | `845f2357` | Explorer tree (28 / 22 point rows), panel lists over display rows (`PanelRows.lean`) |
| 5 | (hover commit) | hover by points, its range stamped by the shell (`PxHover.wheelEvents`) |
| 6 | (infoview commit) | infoview tile offset, `PxInfoBody` follows, the row after it |
| 7 | (diff/preview, Welcome commits) | diff and Markdown preview on FE12's path (`PxTile.fixed` toolbar row), Welcome |
| 8-9 | (tests, trace commits) | `LeanTests/PaneScroll.lean`; continuous sliders (`PxScroll.thumbY`); trace `lp`; trace-stats |
| 9 | (single pass commit) | the rows after a scrolled diff / preview / infoview drawn in the same pass |
| 9-10 | `fd5e4750` | feel runner `pane-*` scenarios, M2 before / after, docs, decision, FEATURES, BUGS, ledger, API |

## Evidence so far

- `ideil-gui-test`: 4035 passed, 0 failed (`R6B5aHit` digests and `PxEmbed` unchanged; FE12's slider check
  changed on purpose: the editor's thumb now follows the part of a row).
- Planted faults: the tree's next-row step disabled and the Problems rows not moved by the offset →
  `pane scroll tree: a press lands …` and `pane scroll panel …problems: a press lands …` fail; restored.
- M2: `docs/qa/round8/pane-scroll/README.md` (12,000 points for 240 notches on every surface, the trackpad swipe
  225.88 points at 60 and 120 Hz, monotone; 117.5-118.8 frames/s moving on the lists at load 25-41).

## State

Gate next (`qa.sh --quick`, goldens), then main merged.
