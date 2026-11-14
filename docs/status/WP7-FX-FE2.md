# WP7-FX-FE2 status: fixes from the Feel 2 review

Branch `wt-fx-fe2` in `../IDEIL-wt-fx-fe2`, from `cfbcbcad`. Model: Opus. Preconditions FE17, FE18, FX7,
FX-TX: merged (`/tmp/ideil-merged/`). Spec: the task brief (no block in `docs/PLAN-7.md`). Record:
`/tmp/ideil-review/RV-FE2-result.json`, `RV-FE2-A.md`, `RV-FE2-B.md`, `RV-FE2-verdicts.md`; the reviewers'
scratch programs `/tmp/rev-rv-fe2-{verify,lean,work}`. Scratch of this package: `/tmp/fx-fe2-*`.

## Plan

1. A1 with B6: the panel lists' stored wheel view brought back in one place when the list changes under it
   (normal form against the current list; the tab's cell scroll at the same first row).
2. B1: background answers (lexer catch-up, big-file outline, outline merge) keyed by a nonce that is never
   reused; fuzz target edit-caches with more than one document per case.
3. B2 with A2, A3, B5: a press during an ease is tested against what is drawn; an ease ends when its
   surface closes, loses its document or is left (the editor's at its target).
4. A4 with B3: the sub-row offsets normalised on a change of the row height (editor, infoview, build output).
5. A5 with B9: sub-point coordinates outside the signed 32-bit range dropped or clipped before the C store.
6. A6 with B4: a background tab reloaded from disk compared once, not on every tick.
7. A7: Save As (a path change) while a catch-up runs no longer blocks the next one.
8. B7: the point pass's state kept structurally; the stub tests through the same step.
9. B8: the far-jump check presses the scroll bar.
10. `SplitView.proportionalOf` with all-zero sizes: reachability decided, repaired, session-file test.
11. Light gate; main merged; Docs to write.

## Steps

- [x] 0. worktree, symlinks, `.lake` clones; status file
- [x] 1. `29cdb84c` panel lists: `State.panelViewNorm` in `prepareFrame`; a replaced list drops the view
- [x] 2. `2ebb8224` job numbers (`State.jobSeq`, `nextJob`) for the catch-up and both outline tasks,
      answers matched by job only (also A7); fuzz edit-caches reopens the file (planted fault: caught after
      536 inputs, case kept in `tests/fixtures/fuzz/edit-caches/`)
- [x] 3. `22750a16` eases: due at the tick, advanced after the batch (`State.afterEvents`, called by
      `applyEvents`); runs checked by `postRun` (routing and `surfaceOwner`); the editor's ease keyed by
      (group, path), ended at its target on its document (planted fault: advance at the tick fails both press
      checks)

## Docs to write

(filled in as the steps land)
