# WP7-FX-SC status: fixes from the Scale review (RV-SC)

Branch `wt-fx-sc` in `/Users/eric/Github/IDEIL-wt-fx-sc`, from `9dc814c1`. Model: Opus. Preconditions
EN6, EN5b, FE16, FX-TR2c, FX-ENa: merged (`/tmp/ideil-merged/`). Records:
`/tmp/ideil-review/RV-SC-result.json`, `RV-SC-A.md`, `RV-SC-B.md`, `RV-SC-verdicts.md`; the
verifier's stand-in programs `/tmp/rev-rv-sc-v-{a1,a2,b1,b2,b3}/`. Scratch: `/tmp/fx-sc-*`.
Neighbour: FX-ENb changes `Poll.lean` (`restoreDoc`, labels) and `Ops.lean` (`onDocSwitched`) too.

## Plan (brief order)

1. A1: the text handed to a kept engine recorded at every hand-over; a hidden tab's reload sent to
   its kept engine; the return compares with what the engine holds.
2. B1 (with A3): a pool key stable for the life of the tab; detach by the active member's key;
   `Supervised.respawn` refuses once stopped, and a stopped engine reports an error.
3. A2: Stop Trusting stops every kept worker, server, build and served site of the folder.
4. B2 (with A5): a kind change closes the document's member of the other kind.
5. B3 (with B5): the late-Lake-answer restart resets the check bookkeeping; the outline request
   no longer consumes the one-shot note.
6. JSON nesting cap before every parse of project JSON.
7. Minor findings A4, A6, A7, A8/B8, B4, B6, B7.

## Steps

- [x] 0. Worktree, links, build directories cloned.
- [x] 1-5. Bridge: `Shared.activeKey` and `Shared.keys` (a key per tab path, kept while a tab holds
      it, `ConfigDir.canonicalPath` for a missing file); `noteActive` at every hand-over;
      `sendHidden` in the upkeep; `closeOtherKinds`; `stopRefused` from `onRestart`; the orphan
      restart; step 1b resets the check bookkeeping; `startNav` takes `lines` and `busy`.
      `Supervised.respawn` refuses once stopped; `status` reports `stoppedError` (`dc65ee2b`).
- [x] Tests: `LeanTests/KeptEngines.lean` (`ideil-engine-test --kept-engines`, 18/0);
      `LakeReuse.restartCheck` (`--lake-reuse`, 39/0).
- [x] 6. `Ideil/Core/JsonDepth.lean`, `Ideil/Project/JsonCap.lean`; every project JSON parse routed
      through it; `LeanTests/JsonNesting.lean` (`IDEIL_TEST_UNITS=JsonNesting.run ideil-gui-test`,
      15/0). Probe: Lean's raw parser overflows its stack at 8,000,000 levels (16 MB) and ends the
      process; 1,000,000 levels parse in 84 ms.
- [ ] 7. Minor findings.
- [ ] Decision file, BUGS rows, gate, main merged.

## Notes for the overseer

## Docs to write
