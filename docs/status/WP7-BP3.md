# WP7-BP3 status: auto-blueprint extractor (a request of a supervised worker, trusted folders only)

Branch `wt-bp3` in `/Users/eric/Github/IDEIL-wt-bp3`, from `aa5ddaaf`. Model: Opus. Spec:
`docs/PLAN-7.md` §3.4 BP3, `docs/research/round7/AUTO-BLUEPRINT.md` §2. Test copies `/tmp/rok5-bp3`,
`/tmp/noper5-bp3` (APFS copies; delete when done). Scratch `/tmp/bp3-scratch/`.

## Plan

1. `Ideil/Project/AutoBlueprintCore.lean`: the standalone extractor (`import Lean` only): nodes,
   kinds, ranges, signatures, docstrings, status, axioms (BP8's classes), edges through helpers;
   `extract` (in the worker) and `scriptMain` (the `lean --run` route for other toolchains).
2. Protocol `Req.autoBlueprint` / `Resp.autoBlueprint`; the worker answers it through a hook
   `EngineMain` passes to `Worker.serve` (the layer rule: the worker cannot import Project).
3. `Ideil/Project/AutoBlueprint.lean`: the service: trust check, own modules (root package and
   path packages, Verso documents left out, conflicts), per-module cache by `.olean` hash
   (`IDEIL_AUTOBP`), a dedicated worker (or `lean --run`), `.ilean` references, unbuilt modules,
   the index.
4. CLI `ideil-engine --auto-blueprint DIR`, AppJob for the UI, tests (fixture with sorries, axioms,
   `module` files; restricted refusal; cache; other toolchains), evidence on both projects.
5. Docs, gates, main merged.

## Steps

- [x] 0. Worktree, symlinks, build dirs cloned; copies made.
- [x] 1a. Core builds; script route on `/tmp/rok5-bp3`: research counts 81 / 232 reproduced
      exactly (compat mode).
- [x] 2-3. Request, worker hook, service, cache, CLI (`a83c9906`).
- [x] 4a. Fixture tests `ideil-engine-test --auto-blueprint`: 25 passed (worker route, cache,
      restricted, 4.34.1 and 4.36.0-rc2 script route) (`4dd75573`).
- [x] 4b. Command Blueprint: Extract from Code, job, trust prompt resume; stub tests
      (`LeanTests/AutoBlueprintUi.lean`); `ideil-gui-test` 3644 passed, 0 failed (`01c8e3f6`).
- [x] 4c. Evidence `docs/qa/round8/autobp/` (Rokicki 81/232 and Noperthedron 180/489 reproduced,
      every difference of the product explained by `compare.py`; timing under the lock, load 11-14).
- [x] 5a. FEATURES, PURITY, qa stage `auto-blueprint`, pty default `IDEIL_AUTOBP=off`, manual
      (Sites architecture, guide, environment, caches), command reference, API pages, decision file.
- [x] 5b. First `qa.sh --quick` (unmerged): style and docs failed on this package's manual text
      (a record name in a Verso text, two long lines, `**` emphasis); fixed, docs build PASS alone.
- [x] 5c. Main (`f9f78c30`) merged in `eb2bdec1` (no conflicts; ledgers union-merged by git);
      `lake build --wfail` and every test executable; API pages and the Non-Lean chapter current;
      `ideil-engine-test --auto-blueprint` 25 passed, 0 failed.
- [x] 5d. `qa.sh --quick` on the merged tree: `QA PASS (quick, 180s)` (unit passed on its retry:
      the load-sensitive `50k first frame < 150 ms`).
- [x] 6. `/tmp/rok5-bp3`, `/tmp/noper5-bp3`, scratch and logs removed.
- [x] 7. Landing round 1: main (`980cc6b8`) merged in `5661abc4`; the one conflict,
      `manual/coverage.tsv`, resolved by keeping both blocks (BP3's and FE9's rows). `lake build
      --wfail` and every test executable built; API pages and the Non-Lean chapter unchanged by
      their generators; `ideil-engine-test --auto-blueprint` 25 passed, `ideil-gui-test` 3692
      passed, 0 failed. `qa.sh --quick` twice: every stage ok except `engine-unit=FAIL(124)` (its
      120 s cap, load average 28 to 60, also after the script's lone retry); the same binary run
      directly: `engine-unit: 429 passed, 0 failed` (54 s and 125 s).
- [x] 8. Landing round 2: main (`a8f42d91`, TH3) merged in `b326d6d3`; conflicts resolved by keeping
      both sides: `Commands.all` ends `themeIdeilDark, themeIdeilLight, blueprintExtract]`, and
      `manual/coverage.tsv` keeps the TH3 and BP3 blocks. `lake build --wfail` (default and every
      executable) built; API pages and the Non-Lean chapter unchanged by their generators;
      `ideil-engine-test --auto-blueprint` 25 passed, `ideil-gui-test` 3731 passed, 0 failed;
      `qa.sh --quick`: `QA PASS (quick, 516s)` (engine-unit passed on its retry, load 20 to 45).

## Not run

`bash scripts/accept.sh` (the round's batch), the pty stress test (`--quick` skips it), GUI flows
(no real-input or hidden-instance flow was added: the command is palette-only and stub-tested), the
timing again on a quiet machine.
