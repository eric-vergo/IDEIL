# WP7-FE9 status: point-first GUI layout

Branch `wt-fe9` (worktree `/Users/eric/Github/IDEIL-wt-fe9`), cut from main `7f3de0e3` (FE8, FE14, FE6, LG1
merged); main `a7cd43c9` (TR7, TR14, EN5b) merged. Model: Opus, then Fable. Spec: `docs/PLAN-7.md` §3.1 FE9; the
owner's decisions 25 and 76. Decision file: `docs/decisions/WP7-FE9-point-layout.md`.

## What changed

- `Ideil/UI/Layout/Points.lean` (new): the GUI's panes laid out in points by three split views (the root row,
  the editor groups, the editor column), and the cell `Layout` derived from them (`Points.cells`).
- `Ideil/UI/State/Layout.lean`: `layout` takes the point layout with pixel chrome; `State.pointInput`;
  `syncPanePts` keeps the sizes each layout gave; `State.sashDragTo` (sash drags through the split view).
- `Ideil/UI/Layout/Cells.lean`: `Layout.place`, `Layout.belowTop`, `cardsTop`, `cardsBottom` factored out;
  `compose` places the cards at the point layout's sizes. The terminal's `computeBase` builds the same
  rectangles as before.
- `Ideil/UI/PxFrame.lean`: `fitGrid` gone; `gridFor`, `sized`.
- `Ideil/UI/Reduce.lean`, `RunSplit.lean`, `Update.lean`, `State/Record.lean` (`sash?`): the four sash drags.
- `IdeilGui/Loop.lean`, `Backend.lean`, `Raylib.lean`: `gridFor`; `scriptGrid` gone.

## Step log

| Step | Commit | What |
|---|---|---|
| 0 | `d08901c3` | worktree set up; status file |
| 1 | `2b5a592d` | the point layout, the cells derived, sash drags, `gridFor` / `sized` (library builds) |
| 2 | `93e50a23` | the stub tests follow the point layout; gui stub green but six pinned digests |
| 3 | `29d480c7` | main `a7cd43c9` merged; the trust banner row placed in the point layout |

## To do (in order)

1. `LeanTests/PointLayout.lean`: M1 as stub checks, sash drags, zoom, narrow windows, the banner, `sized`.
2. Decision file, FEATURES row, architecture chapter, API pages, the `IDEIL_GUI_SIZE` row.
3. Hit digests re-pinned in their own commit (six scenes; the reasons go into the decision file).
4. Scripted GUI suites (scripts that say `resize 140 40`), then the goldens re-baselined in one commit.
5. M1 measured with the feel-baseline runner's `drag` scenario beside FE3's VS Code numbers.
6. The pty suite byte-identical; `qa.sh --quick`; main merged again; report.

## Notes

- A second copy of this agent edited the worktree for a few minutes; its edits were reviewed with the rest of
  the uncommitted diff and are part of step 2.
- The six digests that differ from `tests/b5/hit-digests.txt`, compared probe by probe with main's binary
  (`IDEIL_B5_HIT_DUMP`): `split`, `web-side`, `split-panel-infoview` (the right group has the column that fits
  in its points: 81 for 80, 61 for 60; the border's x is unchanged); `zoom-out` (the side bar is at least 170
  points: 28 cells of 6.02 points were 168); `min-window`, `min-window-find` (at 640 points the side bar is
  shown, not hidden).
