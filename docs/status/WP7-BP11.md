# WP7-BP11 status: one shared set of status tokens; the dependency graph on tokens

Worktree `../IDEIL-wt-bp11`, branch `wt-bp11` (from `a6c074f2`). Fork work: verso-blueprint
`feat/status-tokens` off `sbs` (`08e77690`), worktree
`/Users/eric/Github/verso-blueprint/.worktrees/status-tokens` (the fork's `blueprint_harness
create-worktree`, reference sync skipped). Fork tooling: `/tmp/bp8-env.sh`. Pins are not moved
here (BP13 moves them).

## Steps

1. Read the brief, AGENT-RULES, the fork decisions, BP8/BP9/BP10's records and the stats
   discovery (`/tmp/doc4-input/stats-theme-discovery.json`, package BP11). Preconditions: BP10 is
   in `/tmp/ideil-merged/`. Fork worktree created.
2. Test copies `/tmp/rok5-bp11`, `/tmp/noper5-bp11` (APFS clones; VersoBlueprint at `sbs`
   `08e77690` fetched into `.lake/packages/VersoBlueprint`, manifest `rev` edited, no
   `lake update`); `lake exe vbp build --reproducible` exit 0 both. "Before" captures of both
   graphs, light and dark: `/tmp/bp11-scratch/evidence/*-before-*.png` and `.json` (computed
   colours per node).
3. Fork `feat/status-tokens`: `7824a6e0` tokens (`StatusColors.lean`, `Commands/Common.lean`),
   `cd762cea` summary status cards, `8f367843` graph on tokens (SVG classes, generated
   stylesheet rules, legend swatches, Lean test `BlueprintGraph/StatusColors`, browser test
   `TestGraphStatusColours`), `0114c089` docs. `lake build`, `lake test` exit 0. Fork-suite
   quirk: in a fresh fork worktree the shared artifact cache leaves the Comparator challenge
   fixtures' `.olean` unmaterialised (nothing imports them), so `BlueprintComparator` fails
   until they are rebuilt without the cache (`lake build VersoBlueprintComparatorFixtures`
   after removing their `Challenge.trace`); not caused by this package.
4. Fork suites on `feat/status-tokens` (`0114c089`): `lake build`, `lake test` exit 0;
   `generate-test-blueprints.sh` exit 0; `validate-test-blueprints.sh` (the root checkout's
   browser venv copied in, `UV_OFFLINE=1`): generation and panel checks OK, browser suite
   6 failed, 100 passed, 102 skipped: the same six failures as BP10's baseline (diffed), plus the
   two new graph-colour tests passing (chromium) and skipped (firefox). The new browser tests
   fail on the Rokicki site built at `08e77690` (no status classes) and pass on both sites built
   at the branch.
5. Test copies rebuilt at `0114c089` (`vbp build --reproducible` exit 0 both). Captures in
   `docs/qa/round8/bp11/` (graph light/dark before/after for both sites, the Noperthedron
   Summary overview before/after, computed colours per node as JSON). Light graph captures are
   byte-identical before and after; every node's computed light colours are unchanged. Dark:
   all 58 Rokicki and 69 Noperthedron nodes changed (table in the decision file).
6. Fork: `feat/status-tokens` merged into `sbs` (`887c5f1f`, tree equal to the branch); pushed
   `feat/status-tokens` and `sbs` to `origin` only. Pins not moved (BP13). Decision file
   `docs/decisions/WP7-BP11-status-tokens.md`; FEATURES row added.
7. IDEiL gate: `lake build --wfail`, the test and product executables; `qa.sh --quick` first
   run QA FAIL on `docs` (the new FEATURES row had no `manual/coverage.tsv` line) and
   `doc-check` (`IdeilGui/ProductMain.lean` not built); fixed (a sentence in the guide's "From
   the dependency graph", the coverage line; product executables built), then QA PASS (quick,
   173 s).
8. Main merged (`58655c66`; no conflicts; the merge touched `docs/FEATURES.md` and
   `manual/coverage.tsv`, which this package also changed); rebuilt with `--wfail` including the
   test and product executables; `purity-doc.py chapter --check` ok; `qa.sh --quick` → QA PASS
   (quick, 368 s).
9. Cleaned up: fork worktree `.worktrees/status-tokens` and `_out/status-tokens` removed (branch
   merged and pushed); `/tmp/rok5-bp11`, `/tmp/noper5-bp11` removed. Left in `/tmp`:
   `/tmp/bp11-scratch/` (capture and contrast scripts, PNG captures, baseline failure lists) and
   `/tmp/bp11-*.log`.

## Not run here (for the end batch)

- `bash scripts/accept.sh`; the graph in IDEiL's own web view (WebKit) — the captures are
  Playwright Chromium; the pins (BP13); the group-overview view in dark (no test site has groups).
