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
- [x] 11. Gate (`--wfail`, own tests, `qa.sh --quick`), main merged.

## Results

- `ThProv` alone (`IDEIL_TH_ONLY=1 ideil-gui-test`, the qa `th-provenance` stage): 46 passed,
  0 failed, about 22 s. Full matrix (`IDEIL_TH_FULL=1`, the accept `th-provenance` row): 42 of
  the then 42 checks passed, about 130 s (run before the hand-made theme's, the codes-literal and
  the timing checks were added; not re-run since).
- Timing (compiled, timing lock): real + value probe + decode 3.59 ms median, 3.98 ms p95 at
  load 12.3; owner job 2.67 / 3.06 ms. On the merged head inside the qa stage at load 24.8:
  3.79 / 9.30 ms and 2.80 / 2.81 ms.
- The parent's editor branch fails the keyword-as-text check and 8.2.4 on the hand-made theme;
  the frame digests (300 frames) are unchanged by the rewrite, also on the merged head.

## Gate

- `bash scripts/qa.sh --quick` before the merge: `QA PASS (quick, 179s)`, no stage retried.
- Main (`dc65cbab`) merged at `083093a1` (conflicts in `scripts/accept.sh` and the themes chapter,
  both sides kept); `lake build --wfail` and every test executable built; `ThProv` alone 46 passed.
  Quick gate on the merged head: `QA PASS (quick, 546s)`; `unit`, `gui-test`, `gui-test-home` and
  `engine-unit` passed on their retry (load 25 to 28).
