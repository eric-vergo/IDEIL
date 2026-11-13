# WP7-EN6 status: per-document workers kept across switches (a worker per open tab)

Branch `wt-en6` in `/Users/eric/Github/IDEIL-wt-en6`, from `a7cd43c9`. Model: Opus. Test copy
`/tmp/pnt7-en6` (APFS copy of `/tmp/pnt7`; delete when done). Spec: `docs/PLAN-7.md` §3.3 EN6,
the owner's decisions 32, 33, 56.

## Plan

1. `Ideil/Engine/Pool.lean` (new): the pool (members by key, per document or per project), the
   members no tab holds, the level changes, the memory; `Engine.memoryMb` (supervised: the
   watchdog's sample).
2. Bridge: `openOp` adds a new supervised engine to the pool; `switchOp` reattaches the
   document's kept engine (no elaboration, an `update` only when the text changed);
   `onDocSwitched` keeps the view state (`DocMember.snap`), step 0 restores it; `poolUpkeep`
   parks what is not shown and stops the engine of a closed tab; `onQuit` stops all side by side.
3. Worker death: the document keeps its diagnostics (`staleUntilIdle`, label ` stale`) until the
   replacement is idle; the message line says the worker was restarted.
4. Memory: the label's tail ` (pid N, K workers) rss=TM`; the hover lists each worker
   (`EngineWorkers.hoverText`); *Lean: Show Engine Workers* puts the list on the message line
   (both shells).
5. Tests: `LeanTests/DocumentPool.lean` (`ideil-engine-test`, `--document-pool` alone); the
   parent-commit run of the bridge part.
6. Measurements on `/tmp/pnt7-en6` under the timing lock (jump and Back, switch, split focus,
   20 files, memory with 2/5/10 tabs, kill during a re-elaboration).
7. Docs: decision file, FEATURES, architecture (Engine), guide, BUGS, API pages; gates; main
   merged.

## Steps

- [x] 0. Worktree, symlinks, build directories cloned; build green.
- [x] 1-4. Pool, bridge, stale diagnostics, memory display (`a2797428`).
- [x] 5a. `ideil-engine-test --document-pool`: 22 passed, 0 failed.
- [ ] 5b. Parent-commit run of the bridge part.
- [ ] 6. Measurements.
- [ ] 7. Docs, gates, merge.
