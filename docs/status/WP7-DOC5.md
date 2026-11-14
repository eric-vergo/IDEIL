# WP7-DOC5 status: documentation, first pass

Branch `wt-doc5` in `../IDEIL-wt-doc5`, from main `82cd5d4f`. Model: Opus. Brief: the overseer's task text
(the manual builds again; the packages' "Docs to write"; the theme designer's documentation; stale screenshots).
Preconditions TX8, FX11, FX-TR2a, FX-TR2b, TH18, FE18 merged (markers present).

## Steps

- [x] 0. Worktree set up (symlinks, APFS-cloned `.lake`, `manual/.lake`, `proofs/.lake`); `lake build --wfail` green.
- [x] 1a. API pages regenerated (`api-coverage.sh --update`: 392 modules; the `MathImg` page removed).
- [x] 1b. Chapters that named removed declarations repaired: `UiMath` (the bitmap section replaced by the
      first-frame layout with a checked example), `GuiWeb` (the math web view section removed), `GuiRender`,
      `Term`, `Gui`, `Overview`, `Ui`, `UiState`, `GuiTesting`; guide `Math`, `Environment`.
- [x] 2a. Written: environment rows (test hooks, the engine's refusal, `HOME`), workspace trust (prompt line,
      record failure, test-build `IDEIL_TRUST`), a section "Without a Settings Folder", quitting and recovery
      (copies read back, the quit dialog, the messages), Explorer delete with unsaved tabs, `.git` in the walks.
- [x] 3a. `docs/THEMES.md` rewritten as the current reference (ThDraw 53/0 reads it).
- [ ] 1c. Full manual build (`docs-build.sh`, slot taken).
- [ ] 2b. The remaining "Docs to write" items (FE18, FX14, FX11, FX-TX, FX-BP, TH18, FX15).
- [ ] 3b. Theme guide and architecture chapters: filter, Contrast, header, the parts.
- [ ] 2c. FEATURES rows and `manual/coverage.tsv`.
- [ ] 4. Screenshots `theme-editor` and the Welcome shots.
- [ ] 5. Gate, merge main, final checks.
