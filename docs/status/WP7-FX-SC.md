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

## Notes for the overseer

## Docs to write
