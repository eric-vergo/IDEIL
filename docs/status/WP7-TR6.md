# WP7-TR6 status: workspace trust: model, store, chokepoint, restricted mode (SECURITY S-1)

Branch `wt-tr6` in `../IDEIL-wt-tr6`, from `e5c2be6d`. Model: Opus.

## Plan

1. Pure model `Ideil/UI/TrustPolicy.lean` (`Trust`, `Effect`, `Cmd.effect`, `allowed`, the store's
   text), the store `Ideil/Project/Trust.lean` (`IDEIL_TRUST=<file>|off`, `IDEIL_HOME/trust`,
   subjects), the chokepoint in `runJob` (git) and the bridge's start path (`createEngine`,
   `openOp`, `onOpen` / `onDocSwitched`, `onBuild`, `onBlueprint`); full submodule status in
   trusted folders only (decision 38). Default: trust off (`Trust.onByDefault = false`).
2. Tests: unit tests of the predicate over every `Cmd` and of the store; the chokepoint in
   process (git jobs refused, full submodule status only when trusted, engine refused);
   GUI flow `t1b.sh trust` on a marker fixture, restricted then trusted.
3. Docs: SECURITY S-1 row, guide, architecture chapter, decision file, FEATURES, BUGS.
4. Gates, `qa.sh --quick`, main merged.

## Steps

- [x] 1. Model, store, chokepoint (builds)
- [x] 2. Tests: `LeanTests/WorkspaceTrust.lean` (in `ideil-gui-test`: 33 checks, all pass; the
      predicate over a sample of every `Cmd` / `AppJob` / `BlueprintOp` constructor, the store,
      the chokepoint in process); GUI flow `t1b.sh trust` (hidden instance, marker project, git shim,
      the app's descendants sampled every 50 ms): PASS on the branch (restricted: nothing; trusted:
      git, ideil-engine, lake, both markers). Parent run (throw-away worktree at `e5c2be6d`, the flow
      with the restricted script's `expect` lines removed): FAIL, `left 'lakefile .lake
      lake-manifest.json', git calls 12, processes 'git ideil-engine lake'`
- [x] 3. Docs: SECURITY S-1, BUGS, FEATURES, QA-GUI, PURITY + Non-Lean chapter, guide (Environment),
      architecture (Project: Workspace Trust), decision file, API pages
- [x] 4. Gates and merge: main (`84f44692`) merged in `78b06f98`; generated files clean after it.
      `qa.sh --quick` at load 35-48 (fourth run): every stage ok except `engine-unit` and `pty`, both
      killed by the stage timeout (124); run alone without it: `ideil-engine-test` 354 passed, 0 failed
      (172 s, limit 120 s), the pty suite `Ran 245 tests ... OK (skipped=4)` (1228 s, limit 900 s; three
      tests failed in their shard and passed alone). `ideil-gui-test` 3280 passed after the merge;
      `t1b.sh trust` PASS after the merge. Earlier runs at load 70-128 also failed the timing checks
      `50k first frame < 150 ms` and `R6M2 timing` (both pass at lower load).

Not run (end-of-round batch): `accept.sh`, the golden suite, the other `t1b.sh` flows.
