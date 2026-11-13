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

## Not run here (for the end batch)

- `bash scripts/accept.sh`; no screenshot of the page in the manual (see the decision file).
