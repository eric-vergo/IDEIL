# WP7-FE9 status: point-first GUI layout

Branch `wt-fe9` (worktree `/Users/eric/Github/IDEIL-wt-fe9`), cut from main `7f3de0e3` (FE8, FE14, FE6, LG1
merged); main `a7cd43c9` (TR7, TR14, EN5b), `e048fb13` (TR8, TH1, BP8, LB1) and `2ed307db` (TH2) merged. Model:
Opus, then Fable.
Spec: `docs/PLAN-7.md` §3.1 FE9; the owner's decisions 25 and 76. Decision file:
`docs/decisions/WP7-FE9-point-layout.md`. Measurements: `docs/qa/round8/point-layout/README.md`.

## What changed

- `Ideil/UI/Layout/Points.lean` (new): the GUI's panes laid out in points by three split views (the root row,
  the editor groups, the editor column), and the cell `Layout` derived from them (`Points.cells`).
- `Ideil/UI/State/Layout.lean`: `layout` takes the point layout with pixel chrome (it no longer reads the
  state's grid); `State.pointInput`; `syncPanePts` keeps the sizes each layout gave; `State.sashDragTo` (the
  four sash drags through `SplitView.dragStart`, `dragTo`, `dragEnd`, the drag kept in `State.sash?`).
- `Ideil/UI/Layout/Cells.lean`: `Layout.place`, `Layout.belowTop`, `cardsTop`, `cardsBottom` factored out and
  shared with the terminal's `computeBase`, which computes what it did; `compose` places the cards at the point
  layout's sizes; the tile cut, `PxLayout.overflow` and `PxLayout.fits` are gone. `Layout/Px.lean`:
  `composedCols` gone.
- `Ideil/UI/PxFrame.lean`: `fitGrid` gone; `gridFor` (the grid the layout derives) and `sized` (a state laid out
  for any rectangle).
- `Ideil/UI/Reduce.lean`, `RunSplit.lean`, `Update.lean`, `State/Record.lean`: the sash drags; a split is never
  refused with pixel chrome.
- `IdeilGui/Loop.lean`, `Backend.lean`, `Raylib.lean`, `Script.lean`: `gridFor`; `Backend.setGrid` replaces
  `setGridExtra`, and a script's `resize <cols> <rows>` keeps its grid by sizing the window again when a pane
  opens (the old `scriptGrid` forced a grid on the layout).
- The trust banner (TR7) is part of the cards' top edge; the side bar's rows are counted from under it
  (QA10-FE902).
- Tests: `LeanTests/PointLayout.lean` (40 checks through the stub shell's frames and pointer events), the smoke
  flow `point_layout` (`tests/gui/point_layout_mouse.txt`), updated expectations in `ResizeScroll`, `F3Round5`,
  `V1Pixel`, `V5Polish`, `V7Polish`, `tests/gui/v7_split.txt`, `split_blueprint` (smoke).
- Docs: decision file, FEATURES rows (area 19), BUGS rows QA10-FE901 and FE902, the guide's Window chapter
  (sizes, small windows), the architecture chapters (Layout and Cell Views: The Point Layout; Pixel Chrome),
  `docs/QA-GUI.md` (scripted resize), API pages, `manual/coverage.tsv`.

## Step log

| Step | Commit | What |
|---|---|---|
| 0 | `d08901c3` | worktree set up; status file |
| 1 | `2b5a592d` | the point layout, the cells derived, sash drags, `gridFor` / `sized` |
| 2 | `93e50a23` | the stub tests follow the point layout |
| 3 | `29d480c7` | main `a7cd43c9` merged; the trust banner row placed in the point layout |
| 4 | `bd77a64b` | `LeanTests/PointLayout.lean`; the panel's top edge follows the pointer |
| 5 | `3da1e2ab` | a script's cell grid kept by sizing the window; `v7_split`, `split_blueprint`; decision file |
| 6 | `3462d7e3` | FEATURES, guide, architecture, API pages, flow `point_layout`, resize traces |
| 7 | `e3fe801a` | hit and frame digests re-pinned (six of 33 scenes), on their own |
| 8 | `998a97e1`, `217035fe` | dead code removed; BUGS rows; manual coverage row |
| 9 | `5e9989c9` | main `e048fb13` merged (bug rows of both sides kept) |
| 10 | `0e3c3ce2` | the layout shortcut and its check; the panel's sash in the flow; the chrome's three parts named |
| 11 | `238ca25f` | main `2ed307db` merged (clean) |
| 12 | `cb9cd558` | goldens re-baselined, one commit, five of nine |
| 13 | `f52a6cb4`, `1859c2f2` and the next | BUGS row QA10-FE903 (open, not this package's); docs; traces of the final build; gate; this file |

## Verification

- **Stub suite** (`ideil-gui-test`) on the merged head: 3667 passed, 0 failed; unit 1073 / 0.
- **Cost**: one `layout` takes 2 µs when every pane keeps its size and 5 µs when panes give way (two groups,
  panel, infoview at 1440 × 900 points; printed by `PointLayout`). The stub frame beside main's binary, run
  alternately at load 15 to 26: composed frame 912 to 967 µs (main 872), named targets 251 to 276 µs (241),
  pointer cell 87 to 95 µs (77 to 79), keystroke frame 1277 to 1320 µs (1300).
- **M1 as stub checks** (`LeanTests/PointLayout.lean`, the shell's own frames): 1500 → 600 points in 10-point
  steps with the caret at column 5 and at column 200: document column 0 at the same x, the scroll and the side
  bar's width unchanged in all 90 frames, and back; two groups and a 300-point side bar: 300 points until the
  window is 798 points wide, 170 at 668, then the panes overflow, no group under 220 points, the even split's
  border 5 points a 10-point step; with the infoview: the side bar first, then the infoview, each to 170.
- **Planted faults** (an APFS copy of the worktree, each reverted): the editor part's minimum ignoring its
  groups (5 point-layout checks fail); the sizes a layout gave not kept (2); `layoutFit` instead of `layout`
  (4); the side bar without snap (2, and FE8's); the groups not proportional (3, and 3 older checks); the side
  bar's rows counted without the banner (1). A seventh, the editor part without High priority, fails only
  FE8's own tests: in this design the editor takes what the others leave by construction.
- **Frame traces** of hidden instances, the final build at load average 7 to 13 (`resize-c5` /
  `resize-c200`), beside FE3's VS Code figures and main before this package (FE4's traces):

  | Figure | VS Code | Before | After |
  |---|---|---|---|
  | editor text x over 1500 → 600 points | moves 0 points | 196 points at once at 750 (side bar hidden) | 0 points: 291 in all 90 live frames, both carets |
  | side bar | kept until the groups are 220 points wide, then to 170 | 196 → 0 at 750 points | 196 in every frame; with two groups 196 until the window is 694 points, then down to 170 |
  | frames a second while the width changes | 117.5 / 117.4 | 117.9 / 119.7 | 119.9 / 118.6 |
  | frames one refresh apart | 97.8 % | 71.9 % / 75.3 % | 68.5 % / 73.0 % (an earlier run: 70.8 % / 74.2 %) |
  | work of a live frame, median | not measured | 5.06 / 5.90 ms | 4.70 / 5.64 ms |
  | frames drawn for another window size | 0 % | one main frame after the drag | none |

  The share of frames one refresh apart scatters between 68 and 78 % from run to run in these hidden instances,
  before and after; it is at IDEiL's 70 % floor, not above it. Full tables:
  `docs/qa/round8/point-layout/README.md`.
- **Scripted GUI suites** on the merged head, hidden instances: `scripts/gui-smoke.sh` 72 jobs, 0 failed (the
  new flow `point_layout` among them); `scripts/gui-regress.sh --no-idle` PASS (six flows and the goldens, the
  golden flow watched). A restored session with a 702-point side bar comes back at 702 points (the window's
  size is applied before the first layout).
- **Hit digests**: 27 of 33 scenes identical to main's, compared probe by probe; the six others in the
  decision file, §5.
- **Goldens**: four of nine identical at 0 px; the five shots with two editor groups differ in one cell
  column and the find widget's place; re-baselined in one commit (`cb9cd558`) that says so; a compare run
  after it is at 0 px on all nine.

## Not verified

- A visible window, real pointer input and AppKit's own live resize (the end-of-round batch;
  `tests/gui/a4_live_check.sh` needs the GUI lock).
- VS Code below the side bar's 170 points and the sash snap: read from Code-OSS through FE8's port.
- FE2's M1 gate is not switched on (FE2 is not merged).

## Gate

(filled in below when the runs end)
