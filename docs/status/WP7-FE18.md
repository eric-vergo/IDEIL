# WP7-FE18 status: the OUTLINE section, the key reference and the scratchpad scroll by points

Branch `wt-fe18` (worktree `/Users/eric/Github/IDEIL-wt-fe18`), cut from main `b6ed1fc7` (FE17, FE13b merged).
Model: Opus. Spec: the task brief (no block in `docs/PLAN-7.md`); decisions 48, 78, 83. Decision file:
`docs/decisions/WP7-FE18-outline-help-scratch.md`. Tests: `LeanTests/OutlineHelpScratch.lean`
(`IDEIL_FE18_ONLY=1 ideil-gui-test`).

## Plan

1. Read the code of the three surfaces and the shared point-scroll helpers (`RowScroll`, `Wheel`, `RunSmooth`).
2. The OUTLINE section by points (state, wheel, painter, hit map, slider, trace, smooth).
3. The key reference by points (the page's geometry in its view model, wheel, keys, painter, slider).
4. The scratchpad by points (state, wheel, the window drawn moved over its tile, hit map).
5. Click tests at every part-row offset with planted faults; distance, Option, trackpad, smooth, terminal.
6. Feel runner M2 rows for the three and for the hover; the infoview's row checked; `parity.sh --only feel
   --gate`.
7. Goldens, light gate, main merged.

## Step log

| Step | Commit | What |
|---|---|---|
| 0 | `255add34` | worktree, status file |
| 2-4 | `2319ab97` | the three surfaces by points |
| 5 | (tests commit) | `LeanTests/OutlineHelpScratch.lean`, the `IDEIL_FE18_ONLY` selector, the lakefile row |

## State

In progress: planted faults running; feel runner next.
