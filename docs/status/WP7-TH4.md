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

- [x] 1. Reader and writer (`Contents`, `ofText`, `toText`, `recipeOf`, `reconcile`, `scan`,
      `readContents?`, `loadContents`, `saveWith`, `saveRecipe`; launch message counts rejected
      `#@` lines)
- [x] 2. Tests: `LeanTests/ThFile.lean` (14 checks, in `ideil-gui-test`): 3784 passed, 0 failed
- [x] 3. Fuzz: `settings-recipe` extended (file-level reader, hostile lines), new
      `settings-theme-file` (whole file round trip on one input in eight); a planted bug (filter
      removed) is found and shrunk to `#@ recipe 1\n#@name.light=<U+200B>`; `ideil-fuzz --seed 7
      --count 2000`: FUZZ PASS, 37 targets
- [x] 4. Docs: THEMES.md, guide (theme file), architecture chapter (themes), FEATURES row refs,
      decision file, BUGS row QA10-TH4-01, API pages
- [ ] 5. Gate and merge: build `--wfail` with every test executable ok; `qa.sh --quick` running
