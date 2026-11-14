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
- [x] 1. Generator emits `KeyRow`, `keyMap`, `nullFallbacks` (`TOKEN_FALLBACK`); `--check --self-test` OK.
- [x] 2. `Ideil/Project/ThemeImport.lean` (`strip`, `parse`, `chain`, `mapTheme`, `ofTexts`, `load`,
      `exportText`, `save`); `Ideil/UI/ThemeImportReport.lean`.
- [x] 3. Commands, View menu, pick kinds, jobs, `AppMsg.themeImported` / `themeExported`, the designer's
      import preview (`ThemeEditor/Import.lean`; kick issues no recipe job while previewing; closing the
      tab cancels; Accept / Cancel buttons; `I` / `E`).
- [x] 4. Tests: `LeanTests/ThImport.lean` 45 / 0; fuzz `theme-import` + 4 extremes (planted `..` fault
      found and shrunk); `tests/scenarios/TH8_theme_import.txt` passes; hidden `tests/gui/th8_import.txt`
      and `th8_import_restart.txt` pass (flow `th8_import` in gui-smoke.sh).
- [x] 5. Docs: guide section `theme-vscode`, architecture section, THEMES.md, FEATURES, coverage, decision
      file, ledger, command reference, API pages; chapters and `Manual.Api` build.
- [x] 6. Main (`928ce2a2`, BP5 among others) merged at `b61ba391`: conflicts in `lakefile.lean`,
      `LeanTests/Gui.lean`, `LeanTests/FuzzMain.lean` (both sides kept); purity chapter, API pages,
      command reference regenerated. Build `--wfail` of every executable; ThImport and the related
      units 531 / 0, unit 1078 / 0, TH_ONLY 229 / 0, fuzz PASS (45 targets), theme pty scenarios
      7 / 7, the `th8_import` flow, static checks and the changed chapters pass.

Measured: export + import of Dark 2026 2.6 ms (20 rounds 52 ms, compiled, not under the timing lock).
Pre-existing failure from main (not this package): `gui-smoke --flow v7_theme` expects chrome text
"terminal rendition", which no code draws any more.
