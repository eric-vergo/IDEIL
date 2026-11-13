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
- [x] 5. Gate and merge: first `qa.sh --quick` failed only on `style` (three long lines in the
      manual's new paragraphs; rewrapped). Main (`64275a53`) merged cleanly at `5d9258e7`; purity
      chapter and API pages regenerated (unchanged). Build `--wfail` with every test executable:
      ok; `ideil-gui-test` 3784 passed, 0 failed; `ideil-fuzz --seed 7 --count 2000` FUZZ PASS;
      `qa.sh --quick` on the merged branch: QA PASS (202 s).

Not run (end-of-round batch, by the rules of this run): `accept.sh`, the golden suite, GUI flows.

## Landing round 1

The first landing stopped on conflicts. Main (`e4f689ea`, with TH13 and FE11) merged at `0547c2f3`:
`LeanTests/Gui.lean` and `lakefile.lean` keep both registry rows (TH4 and TH13); the tests
paragraph of `manual/Manual/Architecture/UiThemes.lean` keeps both sides' sentences (theme-file
checks, then the sample-scene checks). Purity chapter and API pages regenerated (unchanged).
Build `--wfail` with every test executable: ok; `ideil-gui-test` 3947 passed, 0 failed; home-leak
check clean; `ideil-fuzz --seed 7 --count 2000` FUZZ PASS (37 targets); `qa.sh --quick` on the
merged branch: QA PASS (230 s).
