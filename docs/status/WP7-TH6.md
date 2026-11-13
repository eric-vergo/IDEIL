# WP7-TH6 status: the theme designer's pixel chrome

Branch `wt-th6` in `../IDEIL-wt-th6`, from main `53c27c18` (TH5, FE12, FE14 merged). Model: Opus.
Spec: the theme designer's architecture record (sections 1 to 6, 9 to 12, "TH6", 14), the owner's
decisions 70 to 74, the mock-up's "Preview first" variant; TH5's notes. Decision file:
`docs/decisions/WP7-TH6-pixel-chrome.md`.

## Plan

1. `PxThemeEd`: the pixel chrome over the designer's cells (toolbar, page pills with `●`/`✗`
   counts, list rows, divider, card with its action buttons, tray's seed chips and ladder with
   ratios, hint row); targets `theme.tab:<n>`, `theme.slot:<key>`, `theme.seed:<n>`,
   `theme.ladder:<step>`, `theme.button:<label>`, `theme.card…`, `theme.preview:<region>`.
2. `PxPicker`: the card's OKLCH strips (L, C, h) besides the colour picker; presses on them set
   the component (mouse arm in `ThemeEditor/Keys.lean`).
3. `PxThemeSample`: probe line, hover outline, selection outlines (cell outlines on the terminal
   rendition), reading `s.hoverPt`; the probe line follows the pointer (motion arm).
4. `IdeilGui/Probe.lean`: `themeslot`.
5. Tests: stub checks (hit map at 1440 × 900 and 1200 × 800, hover changes ops, outlines cover
   the reach, bottom-right press), digest row 25.
6. GUI scripts rewritten; hidden runs (status bar, pages by pills, card, picker, re-theme, the
   job answer waking the loop); GUI timing under the lock.
7. `samplePath` removed; docs (FEATURES, guide, chapter, decision, BUGS).
8. Gate: build `--wfail`, own tests, `qa.sh --quick`; main merged.

## Steps

- [x] 0. Worktree set up (symlinks, APFS-cloned `.lake`).
- [x] 1-4. Pixel chrome, strips, preview layer, `themeslot`, the card's controls on two rows, the
      motion arm (`ef9c3a16`, `ab4ac6cd`).
- [x] 5. `LeanTests/ThPixel.lean` (29 checks, `IDEIL_TH6_ONLY=1`; part of `IDEIL_TH_ONLY=1`); two
      defects found and fixed with checks that fail on the parent: the editor scrollbar on the
      designer's tab took presses at the preview's right edge; the pills overflowed their row.
      Digest row 25 re-baselined (`600b676d`).
- [x] 6. Scripts rewritten; hidden runs of `theme_mouse`, `v7_theme` (the wake), `f4_theme`,
      `v5_pages_mouse`, `docs_theme` pass. Timing (load 12.3): seed nudge 1.96 / 2.15 ms, reach
      1.62 / 1.80 ms, designer pixel ops per pointer move 0.20 / 0.22 ms (0.52 / 0.57 before the
      once-per-frame counts), whole frame 1.06 / 1.33 ms.
- [x] 7. Docs: FEATURES rows, guide, chapter, decision file, BUGS rows, API pages.
- [x] 8. Gate. First `qa.sh --quick` (before the merge): every stage ok but `feature-coverage` (check
      names written with the loop's size; `f4_theme` is a by-hand script), fixed; `gui-test`,
      `gui-test-home`, `engine-unit` passed on their retry (load 15 to 20). Main merged at the merge
      commit after `fe4fa01d` (FE13, FX2, FX4, FX6 among it; clean). FE13 had landed, so the list moved
      to its `RowScroll` (`abfa094f`). On the merged head: `lake build --wfail` of `Ideil`,
      `IdeilGui`, `ideil-gui`, `ideil-gui-test`, `ideil-test`, `ideil-engine-test`; `ideil-gui-test`
      4095 / 0; `IDEIL_TH_ONLY=1` 104 / 0; unit 1078 / 0; pty 72, 86, 129, 62, `test_f6` OK; hidden
      runs of `theme_mouse`, `v7_theme` (twice), `docs_theme`, `f4_theme`, `v5_pages_mouse` and one
      `v7_sweep` configuration (29 shots) pass. Quick gate on the merged head: first run failed only
      in `docs` (`{name}` on the `RowScroll` module), fixed; re-run: `QA PASS (quick, 809s)`, `unit`,
      `gui-test`, `gui-test-home`, `engine-unit` on their retry (load 14 to 45).

Not run (end-of-round batch): `accept.sh`, the goldens, the full `gui-smoke.sh`, a hand test.
