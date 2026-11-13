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
- [x] 5b. Parent-commit run (throw-away worktree at `a7cd43c9`, the bridge part adapted to the
      parent's API): fails as expected: another pid on Back, 3.3-3.4 s with `⟳ L1`, diagnostics
      `1, 0, 1` across the kill, message only `engine error: worker exited (exit code 137)`.
- [x] 6a. Jump run (`docs/qa/round8/doc-pool/runs/jump-1.txt`, load 8.9-11.4): Back shows
      ZetaAppendix's own worker, ✓ with its 25 diagnostics, at the first probe 0.3 s after the
      tab change; ten tab switches and ten split focus changes all reach kept workers.
- [x] 6b. Memory with 2 / 5 / 10 tabs (`runs/memory-10*.txt`): status bar = ps exactly at 2 and 5.
- [x] 6c. 20-file run: 20 workers, one per file, none replaced; status bar = ps (0 %) at 2, 5, 10,
      20 tabs (3,038 / 7,307 / 14,088 / 29,690 MB). Switch timing: ✓ on the target's own worker
      150-220 ms after each of 10 switches, no progress line. Kill: diagnostics kept (stale),
      message, new worker 1.25 s, edit kept. All in `docs/qa/round8/doc-pool/`.
- [x] 7a. Docs: decision file, FEATURES, BUGS, coverage rows, architecture (Engine, UiShell,
      UiViews), guide (Lean: A Worker per Open File), command reference, API pages.
- [x] 7b. `ideil-gui-test` 3567 passed 0 failed (WorkspaceTrust included); `t1b.sh trust` PASS.
- [x] 7c. First quick gate: pty failed twice in code of this package (the restart message stayed
      after recovery; a switch carried the previous tab's check label); fixed (`641e4e1c`), both
      tests pass alone. Second quick gate: `QA PASS (quick, 264s)`.
- [x] 7d. Main `2ed307db` merged (TH2 only; no file of this package): build `--wfail` with every
      test executable, `--document-pool` 22/0, generated files current.
- [x] 8. `/tmp/pnt7-en6`, scratch and logs removed.

Scratch outside the repo: `/tmp/pnt7-en6` (copy), `/tmp/en6-scratch/` (runners), `/tmp/en6-*`
logs, `/tmp/en6-t1b`. Never hold the timing lock with a loop that can fall through: use
`/tmp/en6-scratch/locked.sh`.
