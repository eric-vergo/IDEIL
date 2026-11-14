# WP7-FE16 status: Go to Symbol in Workspace

Branch `wt-fe16` in `/Users/eric/Github/IDEIL-wt-fe16`, from `bcb115b9`. Model: Opus. Spec: `docs/PLAN-7.md`
§3.1 FE16 (SCALE-PNT-10) and the brief. Test copy `/tmp/pnt7-fe16` (APFS copy of `/tmp/pnt7`; delete when
done). Scratch `/tmp/fe16-*`.

## Plan

1. `Ideil/Project/WorkspaceSymbols.lean` (new): the index of the built modules' declarations from their
   `.ilean` files (only the `decls` object is read; the format version is checked), cached per workspace and
   refreshed by modification time, queried with Lean's own fuzzy matcher as Lean's server does.
2. `Engine.workspaceSymbols` (new field, default none); the external engine answers it with the server's
   `workspace/symbol` (switched off once with a note when a server lacks it).
3. Bridge: a single-flight workspace-symbol request (`State.wsSymReq?`) answered off the main thread by the
   engine's own search (external routes) or the index, merged with the open documents' live outlines.
4. UI: `#` in quick open and the command *Go to Symbol in Workspace…* (Cmd-T in the macOS app), rows as VS
   Code's (name, relative path), the missing-modules row, Enter opens the declaration at its line.
5. Tests: stub test on a small fixture; external engine (fake server, real servers on the lanes); GUI run on
   `/tmp/pnt7-fe16` (a never-opened file's declaration lands on its line), query timing, load time.
6. Docs: FEATURES row, guide, architecture, decision file, BUGS; gates; main merged.

## Steps

- [x] 0. Worktree, symlinks, build directories cloned; baseline build green.
- [x] 1-4. Index (`Ideil/Project/WorkspaceSymbols.lean`), `Engine.workspaceSymbols` + external `workspace/symbol`,
      bridge (`EngineBridge/Symbols.lean`), picker (`RunSymbols`, `#` mode, Cmd-T, Go menu).
- [x] 5a. Stub tests `LeanTests/WorkspaceSymbols.lean` (43 checks + timing unit), engine checks
      `LeanTests/WorkspaceSymbolsEngine.lean` (`--external`), lanes beam436 / oldtclsp rows.
- [x] 5b. VS Code's `fuzzyScore` ported (`Ideil/UI/FuzzyScore.lean`), equal to the 1.145.3 bundle's on 22,558 pairs.
- [x] 5c. GUI runs on `/tmp/pnt7-fe16`: `docs/qa/round8/workspace-symbols/README.md` (both scripts pass; the 26
      buildable modules built on the copy, row = unbuilt-modules.txt exactly).
- [x] 6. Docs: guide (Lean ▸ Go to Symbol in Workspace), architecture (Project ▸ Workspace Symbols), FEATURES,
      coverage, decision file, BUGS QA10-FE1601, THIRD-PARTY + Credits, API pages, references regenerated.
- [x] 7. Light gate; main `6384f623` merged (`74bf2c07`; ledger conflicts in `Gui.lean`, `lakefile.lean`,
      `TrustPolicy.lean`: both sides kept; NonLean chapter, API pages regenerated). After the merge: `--wfail`
      build with every test and product executable; `ideil-gui-test` units (WorkspaceSymbols, timing and 11
      neighbours) 549/0; `ideil-test` 1078/0; `ideil-engine-test --external` 84/0; lanes beam436 28/0 and
      oldtclsp 29/0 (before the merge; the merge changed no engine file); scenarios 04, 20, 44, 45, 95 OK;
      both GUI scripts pass; style, brand, purity, layer, headers, docs-coverage, api, feature-coverage,
      trust-suites, toolchain-suites, proofs PASS; manual chapters Guide.Lean, Architecture.Project, the two
      references and the new API pages built.
- [x] 8. `/tmp/pnt7-fe16` and `/tmp/fe16-*` removed.
- [x] 9. Landing round 1: main `ec05db82` merged (`a36d3f7a`; `AppMsg.lean`, `TrustPolicy.lean`, `Gui.lean`,
      FEATURES, coverage: both sides kept). `WorkspaceSymbols.timing` read the process's CPU time in
      centiseconds on one ranking (10 or 20 ms), so it failed about one run in three on a quiet machine; it
      now ranks each query ten times per reading (4-10 ms per ranking over five runs, load 5-9). After the
      merge: `--wfail` build with every test and product executable; `ideil-gui-test` units coreChecks,
      WorkspaceSymbols.run, BuildVerifyTests.run 145/0, U3Menus, M3Menus, R6D1Help 132/0, timing shard
      47/0; `ideil-test` 1078/0; `ideil-engine-test --external` 84/0; scenarios 04, 20, 44, 45, 95 OK;
      style, brand, purity, layer, headers, docs-coverage, feature-coverage, api, trust-suites,
      toolchain-suites PASS; manual chapters CommandReference, NonLean, Guide.Lean, Architecture.Project built.
- [x] 10. Main `dd5b737c` merged (`14b9f3ac`; `LeanTests/Engine.lean`, `tests/engine/run.sh`, PURITY: both
      sides kept, NonLean regenerated). EN4 resolves a project without `lean-toolchain` to elan's default, so
      the hand-made fixture of `LeanTests/WorkspaceSymbols.lean` read the machine's toolchain modules too:
      the fixture now names a toolchain that is not installed. EN4's `Limits.serverLacks` wording taken in
      the engine check and the decision file. After the merge: `--wfail` build with every test and product
      executable; gui units 277/0, timing shard 47/0; `ideil-test` 1078/0; `ideil-engine-test --external`
      120/0; lanes beam436 27/1 and oldtclsp 27/2 (the workspace-symbol rows pass; the failures, "recovered:
      checked again, the goal is back" and "pool: Back shows the first file's diagnostics again", fail the
      same way on main `dd5b737c` built alone); scenarios 04, 20, 44, 45 OK, 95 OK on re-run (it timed out
      three times under load, also once on main); static checks PASS; manual chapters built.

