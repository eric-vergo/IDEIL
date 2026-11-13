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
- [ ] 8. Gate.
