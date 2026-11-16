# WP7-TH2 status: slot metadata (tab, section, surfaces, drawn per front end)

Branch `wt-th2` in `../IDEIL-wt-th2`, from `fb7a1574`. Model: Opus.

## Plan

1. Scan the painters: for every slot, which code draws it, in the GUI and in the terminal.
2. `Ideil/UI/ThemeSlot.lean` (functions only): `Tab` (the designer's tabs), `tab`, `heading`,
   `Paints` (text / mark / surface / text on its own surface), `surfaces`, `drawnIn`, `drawn`,
   `guiOnly`, `tuiOnly`.
3. `LeanTests/Dark2026Theme.lean`: partition, surfaces, not-drawn set, per-front-end tags.
4. Docs: THEMES.md (the not-drawn list if the scan corrects it), architecture chapter, decision file,
   `api-coverage --update`.
5. Gate: build `--wfail`, own tests, `qa.sh --quick`; main merged.

## Steps

- [x] 1. Painter scan (findings in `docs/decisions/WP7-TH2-slot-metadata.md`)
- [x] 2. Metadata: `ThemeSlot.info` (one line per slot), `Tab`, `Paints`, `FrontEnd`, `Reach`
- [x] 3. Tests: 9 `TH2:` checks in `LeanTests/Dark2026Theme.lean`; `ideil-gui-test` 3611 passed, 0
      failed; a mutation (one drawn slot marked undrawn) fails 4 of them
- [x] 4. Docs: THEMES.md, the themes chapter, decision file, API pages
- [x] 5. Gate and merge: `qa.sh --quick` QA PASS (second run; the first failed only on a long line
      in the themes chapter, fixed); main (`e048fb13`) merged without conflicts; `lake build --wfail`
      and every test executable built; `ideil-gui-test` 3636 passed, 0 failed
