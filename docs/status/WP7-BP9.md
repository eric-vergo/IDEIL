# WP7-BP9 status: project stats data captured with the render model

Worktree `../IDEIL-wt-bp9`, branch `wt-bp9` (from `8d51e991`). Fork work: verso-blueprint
`feat/project-stats` off `sbs` (`1bb4bd56`), worktree
`/Users/eric/Github/verso-blueprint/.worktrees/project-stats` (the fork's `blueprint_harness
create-worktree`, reference sync skipped). Fork tooling: `/tmp/bp8-env.sh` (WP5-S3's recipe). Pins
are not moved here (BP13 moves them).

## Steps

1. Read the brief, AGENT-RULES, the fork decisions, BP8's records and the stats discovery
   (`/tmp/doc4-input/stats-theme-discovery.json`; the design record is not on main yet).
   Preconditions: BP8 is in `/tmp/ideil-merged/`.
2. Fork `feat/project-stats` (worktree `.worktrees/project-stats`): `ba7c7557` line scanner
   (`Stats/Source.lean`, test `BlueprintStatsSource`), `86fe7865` project identity
   (`Stats/Repo.lean`, test `BlueprintStatsRepo`). Line totals: Rokicki 18 files, 2,133 lines
   (= `wc -l`); Noperthedron 165 files, 13,616 lines: one more than `wc -l` because
   `Noperthedron/Cayley/Soundness/KGapPoly.lean` has no final newline (its last line counts).
   Identity: Rokicki LICENSE → Apache-2.0; Noperthedron has no licence file at its root.
3. Fork `9dbc39fc` capture (`Stats/Data.lean`, `Stats/Collect.lean`, `RenderModel` fourth
   member and `stats` overview, `refreshStats` in both generator entry points; test
   `BlueprintStats`), `e639eaed` MANUAL section and `doc/schemas/project-stats.schema.json`
   (the test checks the schema's fields against the captured JSON at every level; a drifted
   schema fails it, checked by hand). Decision file `docs/decisions/WP7-BP9-project-stats.md`.
4. Test copies `/tmp/rok5-bp9`, `/tmp/noper5-bp9` (APFS clones): VersoBlueprint commit fetched
   from the local clone into `.lake/packages/VersoBlueprint`, manifest `rev` set to `9dbc39fc`
   (no `lake update`); `lake build VersoBlueprint vbp`, `lake exe vbp build --reproducible`.
   The statistics are read back from the generator's compiled C file
   (`/tmp/bp9-dbg/extract_stats.py`), since no page shows them yet.
5. Fork `793ce37a` (the generator file run with `lean --run` has no module name; it now counts
   by file name, so `BlueprintMain.lean` is "imported", not "in no build") and `0324de27` (byte
   scanner). Results on the copies at `0324de27` (stats read back with
   `/tmp/bp9-dbg/dump/<copy>.lean`, which captures as the generator does and refreshes):
   - Rokicki: 18 files, 2,133 lines (378 blank, 402 comment, 1,353 code); 16 imported,
     `RokickiConstant.lean` compiled, `Comparator/Challenge.lean` in no build (the
     `ComparatorChallenge` library is not a default target); 16 modules, 95 declarations
     (73 theorems, 22 definitions); licence `LICENSE` → Apache-2.0; 58 nodes, all formalized
     with ancestors; 146 edges (62 statement, 84 proof); trust ledger empty.
   - Noperthedron: 165 files, 13,616 lines (2,420 / 853 / 10,343): `wc -l` says 13,615 because
     `Noperthedron/Cayley/Soundness/KGapPoly.lean` has no final newline. 61 imported,
     2 compiled, 102 in no build (Cayley checker and kernel files, which no built target of
     this copy compiled); 62 modules, 861 declarations; **no licence file** (`license: null`);
     69 nodes (68 formalized with ancestors, 1 ready); trust ledger empty.
   - Two `lake exe vbp build --reproducible` runs per copy: sites identical (`diff -r`); two
     captures: statistics JSON byte-identical.
   - Cost (timing lock, native code via `lake lean`, load 6.5 → 10.4): whole `captureJson`
     27–34 ms Rokicki, 69–104 ms Noperthedron; of that the statistics 13–14 ms and 45–51 ms;
     the generator-time refresh 6 ms and 35–38 ms.
6. Fork suites on the branch: `lake build`, `lake test` exit 0; `validate-test-blueprints.sh`
   (the root checkout's browser venv copied in, `UV_OFFLINE=1`): generation and panel checks
   OK, browser suite 6 failed, 98 passed, 100 skipped (the baseline BP2 and BP8 recorded).
7. Fork: `feat/project-stats` merged into `sbs` (`24cb6242`, tree equal to the branch); pushed
   `feat/project-stats` and `sbs` to `origin` only. Pins not moved (BP13).
8. Gate: `lake build --wfail` and the test executables; `bash scripts/qa.sh --quick` → QA PASS
   (quick, 859 s; `gui-test-home` and `engine-unit` passed on retry under load). Main merged
   (no conflicts; my package changes only this status file and the decision file); rebuilt with
   `--wfail` including the test executables. The quick gate was not repeated (the merge touched
   no file this package changed).
9. Cleaned up: fork worktree `.worktrees/project-stats` removed (branch merged and pushed),
   `/tmp/rok5-bp9`, `/tmp/noper5-bp9` removed. Left in `/tmp`: `/tmp/bp9-dbg/` (stats dump
   scripts, extracted JSON) and `/tmp/bp9-*.log`.

## Not run here (for the end batch)

- `bash scripts/accept.sh`; anything visible on a site (the page is BP13's); the pins (BP13).
