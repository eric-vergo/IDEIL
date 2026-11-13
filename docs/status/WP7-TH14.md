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
- [x] 2. `ThemePalette` (moved from `IdeilGui/Palette.lean`, re-exported), `Screen.resolve`.
- [x] 3. `Paint/Types` (`Box` moved from `Scene/Id`), `presetMatrix`.
- [x] 4. `Paint/Probe`: codes, side tests, value and owner probes, nudge, keys.
- [x] 5. `Paint/Decode`: shape gate, decode, owner decode, known sites, diffBoxes, SlotMap queries.
- [x] 6. `Paint/Pairs`: the pair rule, `Pair.ratio`.
- [x] 7. `View/Editor.lean` information recolour by provenance.
- [x] 8. Tests 8.2.1-5, 7, 9 and the acceptance points; the full-matrix mode.
- [x] 9. Timing under the timing lock.
- [x] 10. Docs: decision file, architecture chapter, FEATURES row, BUGS row, API pages, ledger.
- [ ] 11. Gate (`--wfail`, own tests, `qa.sh --quick`), main merged.

## Results so far

- Quick run of `ThProv` (`th14-dev`): 45 passed, 0 failed, about 16 s. Full matrix
  (`IDEIL_TH_FULL=1`): 42 passed, 0 failed, about 130 s (before the hand-made theme's and the
  timing checks were added).
- Timing (compiled, timing lock, load 12.3): real + value probe + decode 3.59 ms median, 3.98 ms
  p95; owner job 2.67 ms median, 3.06 ms p95.
- The parent's editor branch fails the keyword-as-text check and 8.2.4 on the hand-made theme; the
  frame digests (300 frames) are unchanged by the rewrite.
