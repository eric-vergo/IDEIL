# WP7-TH8 status: VS Code colour theme import and export

Branch `wt-th8` in `../IDEIL-wt-th8`, from main `da443142` (TH3, TH4, TH5, TH5b, TH7, TH9, TH12,
TR10 merged). Model: Opus. Spec: the task brief (no block in `docs/PLAN-7.md`). Decision file:
`docs/decisions/WP7-TH8-vscode-import.md`.

## Plan

1. Generator: `scripts/gen-theme-vscode.py` also emits the slot to VS Code key map (`keyMap`:
   fg key, bg key, flags, base key, token fallbacks) and VS Code's null fallbacks into
   `Ideil/UI/ThemeVsCode.lean`; `--check --self-test` passes.
2. `Ideil/Project/ThemeImport.lean`: JSON with comments (comments, trailing commas, nesting cap),
   `include` chain (own directory only, depth 4, size cap, no absolute path, no `..`, no link),
   colours blended with `ThemeVsCode.blend` over the slot's surface, `tokenColors` by scope prefix
   with fallbacks, `.default` for unset keys, counts; the pure `ofTexts`; the export
   (`colors`, `tokenColors`, and an `ideil` section for what VS Code keys cannot carry).
3. UI: commands Import / Export (palette, View menu, designer keys `I` / `E`), the path pick
   kinds, the import job and its answer, the designer's import preview (Accept / Cancel), export
   job.
4. Tests: `LeanTests/ThImport.lean` (round trip of Dark 2026, counts of the fixtures, hostile
   inputs, preview / accept / cancel), fuzz target `theme-import`, pty scenario, hidden GUI flow.
5. Docs: FEATURES rows, coverage map, guide and architecture chapter, THEMES.md, decision file,
   BUGS rows if any, API pages, purity ledger for the fixtures.
6. Light gate; main merged.

## Steps

- [x] 0. Worktree set up (symlinks, APFS-cloned `.lake` and `manual/.lake`).
