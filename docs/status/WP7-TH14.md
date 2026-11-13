# WP7-TH14 status: paint provenance

Branch `wt-th14` in `../IDEIL-wt-th14`, from main `e4f689ea` (TH1, TH2, TH3, TH13 merged). Model: Opus.
Spec: the theme designer's architecture record (sections 4.2, 5, 8.2, 10, 11 "TH14"). Decision file:
`docs/decisions/WP7-TH14-provenance.md`.

Development runs `LeanTests/ThProv.lean` through an uncommitted executable (`th14-dev`, root
`LeanTests/ThProvDev.lean`, added to the lakefile by `/tmp/th14-scratch/devexe.py on` and removed with
`off` before each commit).

## Steps

- [x] 0. Worktree set up (symlinks, APFS-cloned `.lake`); build clean.
- [x] 1. Guards on the parent: the palette word table, `tests/th/frame-digests.txt` (300 frames:
      10 presets × 10 scenes × gui, guiCells, terminal), the keyword-as-text check (fails before).
- [ ] 2. `ThemePalette` (moved from `IdeilGui/Palette.lean`, re-exported), `Screen.resolve`.
- [ ] 3. `Paint/Types` (`Box` moved from `Scene/Id`), `presetMatrix`.
- [ ] 4. `Paint/Probe`: codes, side tests, value and owner probes, nudge, keys.
- [ ] 5. `Paint/Decode`: shape gate, decode, owner decode, known sites, diffBoxes, SlotMap queries.
- [ ] 6. `Paint/Pairs`: the pair rule, `Pair.ratio`.
- [ ] 7. `View/Editor.lean` information recolour by provenance.
- [ ] 8. Tests 8.2.1-5, 7, 9 and the acceptance points; the full-matrix mode.
- [ ] 9. Timing under the timing lock.
- [ ] 10. Docs: decision file, architecture chapter, FEATURES row, BUGS row, API pages, ledger.
- [ ] 11. Gate (`--wfail`, own tests, `qa.sh --quick`), main merged.
