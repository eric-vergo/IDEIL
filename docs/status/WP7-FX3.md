# WP7-FX3 status: the goal request after a cursor move (M7), the second read at open, smoke-flow checks

Branch `wt-fx3` in `/Users/eric/Github/IDEIL-wt-fx3`, from main `769f5701`. Model: Opus. Spec: the task brief
(no PLAN-7 block). Test copy `/tmp/rok5-fx3` (APFS copy; remove at the end). Scratch and logs `/tmp/fx3-*`.
Decision file: `docs/decisions/WP7-FX3-goal-request.md`. Bug rows: QA10-FX204 (fixed), QA10-FX301, QA10-FX302.

## Outcome

M7 (`scripts/parity.sh`, ten moves on `PartialSums.lean`, hidden instance, timing lock): before 197.7 ms median
(p95 203.8, load 9–13); after 39.9, 39.8, 51.7, 39.2, 39.7 ms in five runs (p95 64–74, load 3–12); VS Code 91 ms
(its infoview waits `lean4.infoview.debounceTime`, 50 ms, after every move). The time was the 100 ms engine poll,
twice (the request waited for a poll, the answer for the next); the engine answers in about 5 ms.

## Steps

- [x] 0. Worktree, symlinks, build directories cloned; build OK.
- [x] 1. Baseline (`docs/qa/round8/parity/ideil/fx3-before`).
- [x] 2. `Hooks.pollGoals` every tick, `GoalsPace` (rest time 50 ms, a move from rest at once); the `fgo` trace.
- [x] 3. `LeanTests/GoalTiming.lean` (15 checks: the pace, one move, a burst, a held key, a burst in flight, the loop).
- [x] 4. QA10-FX204: the guard reads the tab's lines; `onDocChanged` keeps a mark; two checks in `LargeFileKeys`.
- [x] 5. Smoke flows: scratchpad and sorry tracker pressed stale cells (QA10-FX302): named targets now; `expect`
      after every step in all three; B6/B5/M3 script checks follow.
- [x] 6. parity.sh `--only m7`, M7 split in the note, M7 failing at 91 ms with a project; selftest with plants.
- [x] 7. Docs: decision, BUGS, FEATURES + coverage, UiShell/Gui chapters, PURITY + chapter, API pages, README.
- [x] 8. Gate: `lake build --wfail` (default targets) and `ideil-gui-test ideil-test ideil-engine-test ideil-product
      ideil-gui-product`; GoalTiming/B6/B5/M3 units 235/0; `FarJump.timingWithKeys` 19/0 under the lock;
      `ideil-engine-test --document-pool` 22/0; flows scratchpad, sorry_tracker, menus pass hidden; static checks
      and `parity.sh --selftest` pass. Main `ccfc7b80` merged (coverage.tsv: both blocks kept), rebuilt, re-run;
      M7 after the merge 39.8 ms (load 11). `/tmp/rok5-fx3` and `/tmp/fx3-*` removed.
