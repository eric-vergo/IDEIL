# WP7-FE9 status: point-first GUI layout

Branch `wt-fe9` (worktree `/Users/eric/Github/IDEIL-wt-fe9`), cut from main `7f3de0e3` (FE8, FE14, FE6, LG1
merged); main `a7cd43c9` (TR7, TR14, EN5b), `e048fb13` (TR8, TH1, BP8, LB1), `2ed307db` (TH2), `aa5ddaaf`
(EN6, TR5) and `f9f78c30` (FE2, BP9) merged. Model: Opus, then Fable.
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
| 13 | `f52a6cb4`, `1859c2f2`, `bb6b337b` | BUGS row QA10-FE903 (open, not this package's); docs; traces of the final build |
| 14 | `019800f1` | main `aa5ddaaf` merged (bug rows, coverage rows and imports of both sides kept) |
| 15 | `87af67ea` | the gate on the merged head: QA PASS |
| 16 | `cacd972b` | main `f9f78c30` merged (clean) |
| 17 | `30f975e4` and this commit | FE2's parity runner on the branch (three runs); the gate again: QA PASS; this file |

## Verification

- **Stub suite** (`ideil-gui-test`) on the merged head `cacd972b`: 3684 passed, 0 failed; unit 1073 / 0.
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
- **Scripted GUI suites**, hidden instances: `scripts/gui-smoke.sh` 72 jobs, 0 failed on `1859c2f2` (the new
  flow `point_layout` among them); on the merged head `019800f1` the flows `point_layout`, `v7_split`,
  `split_blueprint`, `targets`, `blueprint_build`, `a4_resize`, `split`, `session` pass and
  `scripts/gui-regress.sh --no-idle` is PASS (six flows and the goldens at 0 px, the golden flow watched). A
  restored session with a 702-point side bar comes back at 702 points (the window's size is applied before the
  first layout).
- **Hit digests**: 27 of 33 scenes identical to main's, compared probe by probe; the six others in the
  decision file, §5.
- **Goldens**: four of nine identical at 0 px; the five shots with two editor groups differ in one cell
  column and the find widget's place; re-baselined in one commit (`cb9cd558`) that says so; a compare run
  after it is at 0 px on all nine.
- **FE2's parity runner** (merged while this package ran), `bash scripts/parity.sh --only feel` three times on
  the merged head `cacd972b`, load averages 21 to 35. Its M1 rows, all report-only:

  | Row | Run 1 | Run 2 | Run 3 | Before (FE2's five runs on main) |
  |---|---|---|---|---|
  | live frames a second, caret at 5 / 200 (floor 90) | 116.5 / 106.8 | 115.7 / 116.4 | 72.3 / 70.8 | 109 to 120 |
  | live frames one refresh apart (floor 70 %) | 76.4 % / 85.4 % | 85.4 % / 78.7 % | 59.6 % / 53.9 % | 74 to 91 % |
  | document column 0 moves while the side bar keeps its width | 0 pt / 0 pt | 0 pt / 0 pt | 0 pt / 0 pt | 0 pt |
  | editor width when the side bar first changes (at most 220) | none | none | none | 508 pt (hidden at once) |

  The layout row holds in every run. The two pacing rows follow the load (the third run was at 30 to 35). The
  side bar row has no figure any more: in these two scenarios the side bar never changes, because the editor
  part is still 348 points wide at 600. The M1 rows are not switched to failing here: the brief leaves that to
  FE2, whose decision file in turn names this package. What the switch needs, in
  `tests/parity/ideil/parity.py`: the text-x row can become failing (`"M1 text x": "fail"` in `MODES`; it held
  in FE2's five runs and in these three); the side bar row needs a figure first, either "never changed" counted
  as met or `resize-split` read against the groups' minimum (the side bar first changes with the editor part
  at 442 to 448 points); the two pacing rows stay report-only while the machine is loaded.

## Not verified

- A visible window, real pointer input and AppKit's own live resize (the end-of-round batch;
  `tests/gui/a4_live_check.sh` needs the GUI lock).
- VS Code below the side bar's 170 points and the sash snap: read from Code-OSS through FE8's port.
- FE2's M1 gate is not switched on: its rows stay report-only (above).
- The share of live frames one refresh apart on a quiet machine: 68 to 78 % here in hidden instances under
  load (FE2's runner: 54 to 85 %), the floor is 70 %.

## Gate

The round's gate: the build with `--wfail` and the test executables, the package's own tests, `qa.sh --quick`.

- **Build**: `lake build --wfail` and every test executable, on each merged head.
- **Own tests**: the stub suite (above), the smoke flows `point_layout`, `v7_split`, `split_blueprint`, the
  golden compare at 0 px, the frame traces.
- **`bash scripts/qa.sh --quick`, first run** (head `1859c2f2` with the traces and this file uncommitted, main
  `2ed307db` merged, load average 10 to 25): `QA FAIL (quick, 1023s)`. Every stage ok but two cut off by their
  time caps: `engine-unit=FAIL(124)` (120 s) and `pty=FAIL(124)` (900 s); `unit`, `gui-test` and
  `gui-test-home` ok on the retry alone (first runs: `50k first frame < 150 ms`, `R6M2 timing`, the 120 s cap).
  The two stages run alone inside the gate slot at load average 8:
  - pty: `Ran 254 tests in 128.274s`, `OK (skipped=8)`: the terminal's scenarios are unchanged;
  - engine-unit: 400 passed, 1 failed in 44 s: `SpawnClass: an active worker runs above the default class
    (#[31, 32, 32, 32, 32, 32, 32, 32, 32])`, FE7's check of a worker's scheduling priority, in code this
    package does not touch. The cause was the way the gate was started (below).
- **Second run**, the merged head `019800f1` (main `aa5ddaaf`), load average 11 to 14: `QA FAIL (quick, 272s)`,
  every stage ok (`unit`, `gui-test`, `gui-test-home`, `pty`, `docs` among them, none retried) but
  `engine-unit=FAIL(124)`: 420 passed, 3 failed, all three checks of a worker's scheduling priority
  (`SpawnClass: an active worker runs above the default class`, EN6's `pool bridge: the first file's worker is
  kept, parked, while the second is shown` and `pool bridge: the shown document's worker is active again`, each
  with priorities `#[31, 32, …]`). Both runs had been started from a shell detached from the tool that ran
  them; the same binary run directly passes: `engine-unit: 423 passed, 0 failed` in 44 s.
- **Third run**, the same head, started as an ordinary task, load average 3 to 14:
  `QA PASS (quick, 151s): build=ok unit-build=ok unit=ok gui-test-build=ok gui-test=ok gui-test-home=ok
  purity=ok brand-selftest=ok brand=ok crashdump-selftest=ok home-guard-selftest=ok qa-retry-selftest=ok
  docs-selftest=ok engine-unit-build=ok engine-unit=ok style=ok doc-check=ok abbrev-sync=ok theme-sync=ok
  icon-sync=ok menu-check-guard=ok feature-coverage=ok pty=ok docs=ok crashdump=ok proofs=ok fuzz-build=ok
  local-headers=ok layer=ok trust-suites=ok toolchain-suites=ok fuzz=ok api=ok`.
- **Fourth run**, after main `f9f78c30` (FE2, BP9) was merged (head `cacd972b`, this file and the parity
  tables uncommitted), load average 16 to 36: `QA PASS (quick, 170s)`, the same 33 stages, each `ok`, none
  retried. The package's flows and `scripts/gui-regress.sh --no-idle` (goldens at 0 px) pass on that head too.
