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
- [ ] 5b. `qa.sh --quick`; main merged; rebuild; own tests again.
