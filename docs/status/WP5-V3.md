# WP5-V3 status: chrome rebuild (VS Code 1.145.2, Dark 2026, floating panels)

Branch `wt-v3` (worktree `/Users/eric/Github/IDEIL-wt-v3`, cut from `51a798f`). Decision file:
`docs/decisions/WP5-V3-chrome.md`. Not merged, not pushed. Resume: continue from the first element
below that is not `done`.

## Elements (in commit order)

| # | Element | Status | Metric (source) | Commit |
|---|---|---|---|---|
| 0 | Composed layout: canvas tiles, cards, grid fit, points ↔ cells, cursor / images / web views at their tiles | done | cards 4 apart, title 32, activity 44 at x 4 (reference capture) | b261695 |
| 1 | Named targets (`Ideil/UI/PxTargets.lean`), script `@name` steps, targets file, `mac-drive.sh target/clicktarget/targets`, tile-aware `mac-drive.sh cell` | done | — | 6add415 |
| 2 | Status bar: `.packed`, left / right groups, hover background | done | items 22 in a 28 area, label margin 3 + padding 5, side padding 12, text 12, codicons 16, `statusBarItem.hoverBackground` (CSS `.statusbar-item-label`) | 6add415 |
| 3 | Tab strip: connected tabs, always shown, file icons, close on active / hover, dirty dot ↔ ×, dividers, overflow `‹ ›` (by tab, the cell strip's), split / more group actions, per-group strips, web tabs' globe | done | strip 32 (`EDITOR_TAB_HEIGHT.modernUI`), padding 8, icon 16 + 6, label 13, actions 28 (close 16 + 2 padding), tab widths rounded up to whole cells (≤ 7 pt), min 80, label ≤ 220 (capture) | (this commit) |

## Notes

- Reference: one window capture of the running VS Code (`screencapture -l`, no interaction), kept
  outside the repository; measurements in the decision file.
