# WP7-BP13 status: the Project Stats page on every blueprint site; the pins

Worktree `../IDEIL-wt-bp13`, branch `wt-bp13` (from `77b6adf5`). Fork work: verso-blueprint
`feat/project-stats-page` off `sbs` (`887c5f1f`), worktree
`/Users/eric/Github/verso-blueprint/.worktrees/project-stats-page`. Fork tooling: `/tmp/bp8-env.sh`.

## Steps

1. Read the brief, AGENT-RULES, the fork decisions, BP8–BP11's records and the stats discovery
   (`/tmp/doc4-input/stats-theme-discovery.json`; the design record is not on main yet).
   Preconditions: BP11 is in `/tmp/ideil-merged/`. Worktree set up.
2. Fork `feat/project-stats-page` (worktree `.worktrees/project-stats-page`): `56a53c22` the page
   (`Commands/Stats.lean`, `Commands/stats.css`, `{blueprint_stats}`, test `BlueprintStatsPage`),
   `5a2229e7` the page on every generated site (`blueprintMain` / `blueprintMainWithPreviewData`
   append it to the HTML document's table of contents unless the document places it;
   `statsPage := false` or `--no-stats-page` leaves it out; browser test
   `tests/browser/test_project_stats_runtime.py`), `8f5e9b40` MANUAL "Project Stats page".
   `lake build`, `lake test` exit 0 (the Comparator fixtures rebuilt without the artifact cache
   first, the quirk BP11 recorded). The reproducibility test of `BlueprintMainWrapper` now passes
   `--no-stats-page`: the page says which modules are compiled, which changes while Lake builds the
   other tests in parallel (seen once as a failing byte comparison).
3. IDEiL: flow `stats` in `tests/gui/t1b.sh` with template `tests/gui/t1b_web_stats.txt` (the copy
   trusted through `IDEIL_TRUST`), FEATURES row, coverage line, the guide's "Project Stats".
4. Test copies `/tmp/rok5-bp13`, `/tmp/noper5-bp13` (APFS clones; VersoBlueprint commit fetched from
   the local clone, manifest `rev` edited, no `lake update`), `lake build VersoBlueprint vbp`,
   `lake exe vbp build --reproducible`. Rokicki's page: 58 nodes, 100% fully proved, 18 Lean
   files, 2,133 lines, 95 declarations, 6 chapters, headline `rho_irrational` (Theorem 7.2,
   Proved, the standard three axioms). Noperthedron's: 69 nodes, 98% fully proved, 165 files,
   13,616 lines, 876 declarations (BP9 recorded 861 at an earlier fork revision), "No license
   file", no headline card, the hint. `t1b.sh stats` PASS on both copies (28 and 27 expects).
5. Fork: `d5a6a8fe` chapters in their numbers' order, `3816c614` chip alignment. Fork suites at
   `3816c614`: `lake build`, `lake test` exit 0; `validate-test-blueprints.sh` (root checkout's
   browser venv copied in, `UV_OFFLINE=1`, at `8f5e9b40`): generation and panel checks OK, browser
   suite 6 failed, 106 passed, 108 skipped — the six baseline failures of BP2/BP8–BP11, plus the
   six new stats checks passing; after the last two commits the stats and dark-theme browser files
   again: 12 passed, 12 skipped. Merged into `sbs` (`2aabae89`, tree equal to the branch); pushed
   `feat/project-stats-page` and `sbs` to `origin` only.
6. Pins moved: `/tmp/rok5` and `/tmp/noper5` VersoBlueprint `fad89488` → `2aabae89` (the copies
   rebuilt at `2aabae89`, then their `.lake`, `_out` and `lake-manifest.json` swapped into the
   shared projects in one step at 07:09; `lake build VersoBlueprint vbp` in place is a no-op);
   verso `ea2e2ab3`, subverso `7202fb62` unchanged; the manual pins nothing of verso-blueprint.
   `docs/PLAN-6.md` "Test projects" updated. `t1b.sh stats` PASS on the shared sites (28 / 27
   expects); captures `docs/qa/round8/bp13/`. `t1b.sh nodeview` fails on both shared sites at the
   step where the view's `lean:` link should open the declaration (the jump is requested, no
   file opens); it fails the same way on a copy of the site built at the old pin, so it does not
   come from this package.
7. Gate: `lake build --wfail` and the test and product executables; `bash scripts/qa.sh --quick`
   → QA PASS (quick, 715 s; `engine-unit` passed on retry under load). Main merged (`0ab6aa6b`;
   no conflicts; it touched `docs/FEATURES.md` and `manual/coverage.tsv`, which this package also
   changed); `purity-doc.py chapter` and `api-coverage.sh --update` (no change); rebuilt with
   `--wfail` including the test and product executables; `t1b.sh stats` PASS on the shared sites
   again; `qa.sh --quick` → QA PASS (quick, 368 s; `engine-unit` passed on retry).
8. Cleaned up: fork worktree `.worktrees/project-stats-page` and `_out/project-stats-page` removed
   (branch merged and pushed); `/tmp/rok5-bp13`, `/tmp/noper5-bp13` removed. Left in `/tmp`:
   `/tmp/bp13-scratch/`, `/tmp/bp13-t1b/` (captures) and `/tmp/bp13-*.log`.

## Not run here (for the end batch)

- `bash scripts/accept.sh`; the page in Safari or on a published site; the 390 px check in WebKit
  (done in Playwright Chromium); a site with an open trust ledger or a failing challenge (fixture
  views in the Lean test cover the markup).
