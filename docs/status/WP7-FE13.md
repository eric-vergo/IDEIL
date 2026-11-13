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

| 11 | `8c5a18cf` | main `c919a741` merged (clean; `NonLean` chapter and API pages regenerated) |
| 12 | `3d73547e` | the press checks sample the rows between the offsets (the stub suite's time) |

## Gate

- First `qa.sh --quick` (before the merge): every stage ok but `feature-coverage` (two FEATURES check names written
  without the loop's `{name}`) and `docs` (`Ideil.UI.RowScroll`, `Ideil.UI.PanelRows` not named by an
  Architecture chapter); both fixed in `230dea87`.
- On the merged head: a run at load 30-45 ended `QA FAIL` only on `gui-test` = 124 (the stub suite, 4082 passed
  0 failed, ran past its 120 s stage limit also on the retry alone; the suite takes 72 s of CPU with or without
  `PaneScroll`, measured); re-run at load 13-20 on `3d73547e`: `QA PASS (quick, 276s)`, every stage ok.
- `lake build --wfail` of `Ideil`, `IdeilGui`, `ideil-gui`, `ideil-gui-test`, `ideil-test`, `ideil-engine-test`
  on the merged head; `ideil-gui-test` 4082 passed, 0 failed.
- Goldens: `scripts/gui-regress.sh --no-idle --flow golden` on the merged head: `golden: PASS`, all ten at 0 px.
- Hidden GUI flows `gui-smoke.sh --flow` quickpick, v7_tree, v5_popups, welcome, split: exit 0.
- Not run (the end batch): `scripts/accept.sh`, `scripts/parity.sh` as a whole, the full GUI smoke.

## State

Done; handed back for landing.
