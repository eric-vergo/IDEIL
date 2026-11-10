# WP5-V7 status: the last visual / interaction leftovers (VS Code 1.145.2, Dark 2026)

Branch `wt-v7` (worktree `/Users/eric/Github/IDEIL-wt-v7`, cut from main `39a9e0a`). Rows:
`docs/qa/round6/VISUAL.md` VIS-080…; before (left) / after (right) images `docs/qa/round6/v7/`.
Decisions: `docs/decisions/WP5-V7-*.md`. Stub checks: `LeanTests/V7Polish.lean`. GUI scripts:
`tests/gui/v7_*.txt` (gui-smoke, V7 section, with expects). Not merged, not pushed.

## Items of the brief

| # | Item | State |
|---|---|---|
| 1 | Inline tree input | done (VIS-080, `WP5-V7-tree.md`, `v7/01_tree_input.png`; `v7_tree.txt`) |

## Tests changed

- `tests/gui/targets_mouse.txt`: comment only (its press after New Folder… now commits the inline input by blur; the steps are unchanged and pass).
