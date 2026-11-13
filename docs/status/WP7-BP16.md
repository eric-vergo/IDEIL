# WP7-BP16 status: documentation of the Project Stats page

Worktree `../IDEIL-wt-bp16`, branch `wt-bp16` (from `5a111536`). IDEiL repository only; the fork
is read, not changed (`sbs` at `2aabae89`).

## Steps

1. Read the brief, AGENT-RULES, STYLE, BP8–BP13's status files, the stats discovery
   (`/tmp/doc4-input/stats-theme-discovery.json`), the fork's `doc/MANUAL.md` ("Project
   statistics", "Project Stats page") and `src/VersoBlueprint/{Commands/Stats,Stats/Collect,
   PreviewManifest,VbpMain}.lean` at `sbs`, and the Rokicki site's rendered page. Precondition:
   BP13 is in `/tmp/ideil-merged/`. Worktree set up.
2. Guide, `manual/Manual/Guide/Blueprint.lean` "Project Stats" (`blueprint-stats`): rewritten,
   with sections for what each part shows and where its numbers come from
   (`blueprint-stats-sections`), the Comparator headline, its verdicts and what a project needs
   for it (`blueprint-stats-headline`), turning the page off or moving it
   (`blueprint-stats-off`), no version-control data (`blueprint-stats-nogit`), and when the
   numbers change (`blueprint-stats-fresh`).
3. Architecture, `manual/Manual/Architecture/Sites.lean`: section "What the Fork Computes at Build
   Time" (`arch-sites-stats`) and a sentence on the `stats` flow in "Testing".
4. `docs/FEATURES.md`: three rows (BP16 block): the statistics, the headline, opting out; three
   `manual/coverage.tsv` lines.
5. Checked by experiment, on an APFS copy `/tmp/rok5-bp16` with
   `ideil --blueprint-status` (cache `/tmp/bp16-bpcache`): the fingerprint's total is unchanged
   after edits to `README.md`, `Comparator/Challenge.lean`, `LICENSE` and a new unimported
   `Extra.lean`, and changes after an edit to an imported module (`06fe1da3…` →
   `3948b810…`). So a site stays `fresh` after edits the page shows; documented in the guide and
   the architecture chapter.
6. Read in the fork: `lake exe vbp build` does not pass generator flags on (`generatorMainArgs`
   adds only output, verbose, PDF and reproducible flags), so `--no-stats-page` works only on a
   generator run by hand; in IDEiL, `statsPage := false` is the way. Documented.

7. Gate: `lake build --wfail` and every product and test executable; `bash scripts/qa.sh --quick`
   first run QA FAIL (quick, 1003 s) only on `pty=FAIL(124)`: one shard hung in
   `test_fa.FATest.test_qa6_a10_big_paste_is_fast` under load (its worker and app, both mine,
   stopped by pid); the pty suite alone then passed (255 tests, OK, skipped 4).
8. Main merged (`1a4f5742`; no conflicts; it touched `docs/FEATURES.md` and `manual/coverage.tsv`,
   which this package also changed); `purity-doc.py chapter` and `api-coverage.sh --update` (no
   change); rebuilt with `--wfail` including the product and test executables; `qa.sh --quick` →
   QA PASS (quick, 502 s; `gui-test`, `gui-test-home`, `engine-unit`, `th-provenance` passed on
   retry under load). The built manual has the new sections.
9. Cleaned up: `/tmp/rok5-bp16`, `/tmp/bp16-bpcache` removed. Left in `/tmp`: `/tmp/bp16-*.log`,
   `/tmp/bp16-pty/`.

## Not run here (for the end batch)

- `bash scripts/accept.sh`; no screenshot of the page in the manual (see the decision file).
