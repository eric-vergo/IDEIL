# WP7-TH4 status: the recipe in theme.conf

Branch `wt-th4` in `../IDEIL-wt-th4`, from `a6c074f2`. Model: Opus.

## Plan

1. `Ideil/Project/ThemeFile.lean`: the file-level reader and writer. Save writes the complete slot
   lines exactly as today, then the recipe's `#@` lines; load reads both. Hostile `#@` lines
   (oversized, control or direction-changing characters, beyond the line cap, not understood) are
   rejected line by line and reported; a file without the `#@ recipe 1` header has no recipe and no
   reported `#@` line, exactly as today. A slot line that disagrees with the recipe becomes an
   override and its slot is listed as edited outside; the slot line wins.
2. Tests (`LeanTests/ThFile.lean`, in `ideil-gui-test`): old-format files unchanged; print then
   parse is the identity on the recipe; the pre-change reader reports no bad lines; edited-outside;
   hostile lines; save and load through an explicit `IDEIL_THEME` path; `off` writes nothing.
3. Fuzz: `settings-recipe` extended to the file-level reader and writer, with hostile lines.
4. Docs: THEMES.md, the guide and the architecture chapter, decision file, API pages.
5. Gate: build `--wfail`, own tests, `qa.sh --quick`; main merged.

## Steps

- [ ] 1. Reader and writer
- [ ] 2. Tests
- [ ] 3. Fuzz
- [ ] 4. Docs
- [ ] 5. Gate and merge
