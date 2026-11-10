# WP5-V2 status: Dark 2026 as the GUI default

In progress on branch `wt-v2` (worktree `/Users/eric/Github/IDEIL-wt-v2`, cut from `1bc6af5`).
Decision file: `docs/decisions/WP5-V2-dark-2026.md` (where every value came from, the deviations from
PLAN-5's table). Not merged, not pushed.

## What changed

- `scripts/gen-theme-vscode.py` → `Ideil/UI/ThemeVsCode.lean`: every colour from the installed VS Code
  1.145.2 (theme files, the colour registry in the workbench bundle, the git extension, the Lean 4
  grammar's scopes); `--check` (qa.sh stage `theme-sync`, SKIP without VS Code).
- 188 slots (114 new, at the end of their groups; new group Terminal); presets Dark 2026 (GUI default),
  Dark Modern, Light 2026, the terminal's Dark 2026 (truecolour default); Dark+, Dark (16 colours),
  Light+ draw exactly as before.
- GUI palette from the theme (`IdeilGui/Palette.lean`, `Backend.setPalette`, `ideil_gui_set_colors`):
  no colour constants left in `c/` or `IdeilGui/Raylib.lean`.
- Commands `themeDarkPlus`, `themeDarkModern`, `themeLight2026`; `resetThemeDark` is
  "Preferences: Dark 2026 Theme (Reset)"; View menu entries.
- `docs/THEMES.md` (the generated Dark 2026 table, unit-checked), `docs/FEATURES.md` rows (V2 and V1's
  `IDEIL_PX_CHROME`, `IDEIL_CODICONS`), `docs/PURITY.md`.

## Acceptance (tails)

(filled in below as the runs finish)

## Notes

- GUI lock: waited for another agent's lock (taken 01:18) before the first GUI run.
