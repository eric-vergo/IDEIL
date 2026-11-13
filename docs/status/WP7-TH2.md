# WP7-TH2 status: slot metadata (tab, section, surfaces, drawn per front end)

Branch `wt-th2` in `../IDEIL-wt-th2`, from `fb7a1574`. Model: Opus.

## Plan

1. Scan the painters: for every slot, which code draws it, in the GUI and in the terminal.
2. `Ideil/UI/ThemeSlot.lean` (functions only): `Page` (the designer's tabs), `page`, `section`,
   `Paints` (text / mark / surface / text on its own surface), `surfaces`, `drawnIn`, `drawn`,
   `guiOnly`, `tuiOnly`.
3. `LeanTests/V2Theme.lean`: partition, surfaces, not-drawn set, per-front-end tags.
4. Docs: THEMES.md (the not-drawn list if the scan corrects it), architecture chapter, decision file,
   `api-coverage --update`.
5. Gate: build `--wfail`, own tests, `qa.sh --quick`; main merged.

## Steps

- [ ] 1. Painter scan
- [ ] 2. Metadata
- [ ] 3. Tests
- [ ] 4. Docs
- [ ] 5. Gate and merge
