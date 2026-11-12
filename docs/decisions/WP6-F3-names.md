# WP6-F3: build-target and test names that carry round numbers and package ids (QA9-312)

2026-11-12, F-3. C2e noted code names that still carry the history of how they were made
(`docs/status/WP6-C2e.md` "Things noticed"): the GUI's second static archive `ideil_gui_r6_a` /
`libideil_gui_r6.a`, the 48 test libraries of the `test_libs` table (`C1Tests` … `R6B5bTests`) and
the 72 test files under `LeanTests/` whose names are package ids (`R6F2Keys.lean`, `F3Round5.lean`,
`FAFixes.lean`, `V6Pages.lean`, …). The style gate's `ticket` rule covers comments and docstrings,
not identifiers, so none of these fails a check; the question is whether they should stay.

## Done now: the archive

`ideil_gui_r6_a` → `ideil_gui_extra_a`, `libideil_gui_r6.a` → `libideil_gui_extra.a`. Cheap and
safe: the name appears only in `lakefile.lean` (five lines; the purity gate reads the `c_objects`
rows, not the archive); no script, test or document outside the historical status files names it.
`lake build --wfail ideil-gui` rebuilt the archive under its new name and relinked; the acceptance
run's GUI suites ran on that binary.

## The test files and libraries: options

**A. Leave them as historical identifiers.** Their names are the link from a check to the package
that wrote it and to its status file and `docs/qa/BUGS.md` rows, which is how the round's records
are read. Cost: none. Drawback: a reader looking for the find bar's tests has to know that they are
in `R6A3Find.lean`, `FAFixes.lean`, `F3Round5.lean` and `Unit.lean`; new files keep the pattern
(`docs/PLAN-6.md` "Records" asks for `LeanTests/R6<Pkg><Topic>.lean`).

**B. Rename to topic names** (`LeanTests/Find.lean`, `LeanTests/Web/Links.lean`, …, with
libraries named after them), merging the per-package fix files into the topic they test. Cost,
measured on this tree:

| what | how much |
|---|---|
| test files to move (and often merge) | 72 under `LeanTests/` (not `Support/`) |
| `test_libs` rows / library names | 48 rows in `lakefile.lean`, plus `GuiFeatures`' 12 roots |
| imports and `run` calls in the drivers | 75 `LeanTests.*` references in `Gui.lean` and `Unit.lean` |
| FEATURES refs (`File: check name`) | 1,365 cells in `docs/FEATURES.md`, read by `scripts/feature-coverage.py` |
| style gate entries | 77 `LeanTests/…` lines in `scripts/style-enforced.txt` (append-only by its own rule) |
| scripts and docs naming test files | `docs-reference.sh`, `feature-coverage.sh/.py`, `gui-smoke.sh`, `gen-img-fixtures.py`, three GUI scripts, `tests/interp/corpus.lean`, the manual's Architecture part (`Sites.lean`), `docs/review/STYLE-WORKLIST.md` |
| check names | unchanged (strings; `IDEIL_TEST_NAMES` lists stay comparable), so `docs/qa/BUGS.md` stays valid |

The FEATURES refs are the large part, but mechanical (the file prefix of each ref), and
`feature-coverage.sh` proves the result: every ref must resolve to a check that exists. The real
cost is the merging: deciding which topic each of the ~4,400 checks (1,076 unit, 2,981 GUI stub,
352 engine) belongs to, and conflicts with every package that adds checks meanwhile (the UI style
packages and any fix package touch these files).

**C. A middle way:** keep the existing files, name new test files by topic from now on, and move a
file to a topic name only when a package rewrites most of it anyway.

## Recommendation

C now, B once, later. Rename nothing else in this package: three style packages are editing
`Ideil/UI` and will add checks; a 72-file move would conflict with all of them for no behaviour
change. Change the naming rule for new test files to topic names from round 7 on
(`LeanTests/<Topic>.lean`, library `<Topic>Tests`; the check names keep their `QA…` ids, which
are the link to the bug rows).
If the full rename is wanted, run it as one mechanical package (Sonnet-heavy, `feature-coverage.sh`
and the `IDEIL_TEST_NAMES` diff as its proof) at a point where no other package holds test files,
e.g. right after round 6's last merge.
