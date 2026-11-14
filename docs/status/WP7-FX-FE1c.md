# WP7-FX-FE1c status: very long lines, the zoom's part-row offset, jobs computed in their tasks

Branch `wt-fx-fe1c` in `../IDEIL-wt-fx-fe1c`, from main `bb83aa6b`. Model: Opus. Preconditions FE4, FE5,
FX2, FX7: merged (`/tmp/ideil-merged/`). Spec: the task brief (no block in `docs/PLAN-7.md`). Records:
`/tmp/ideil-qa/QA-FE1-result.json` (QA10-QAFE1-03), `/tmp/ideil-qa/QA-FE1/ab2/`, `recheck/d03/`;
`/tmp/ideil-review/RV-FE1-AB.md` (AB2, AB3). Scratch of this package: `/tmp/fx-fe1c-*`.

The pinned VS Code copy (`/tmp/ideil-vscode`) is not on disk (the machine restarted) and nothing may be
downloaded: VS Code's rules are taken from its source as known for the pinned line (see the decision file).

## Plan

1. Reproduce: a stub bench of the frames with a 2,000 / 200,000 / 2,000,000-character line (Down, a
   typed character elsewhere, a typed character on the line, a horizontal wheel step, a live-resize
   step, a Search list frame); profile.
2. The render limit (VS Code's `editor.stopRenderingLineAfter`, 10,000) and the tokenisation limit
   (`editor.maxTokenizationLineLength`, 20,000); every per-frame and per-key pass over a line bounded
   by what is shown plus a constant.
3. The scroll clamp (AB2): bounded reads, a maximum that does not measure whole lines, no `while`.
4. Search rows, hover, infoview, Problems rows quoting a long line bounded the same way.
5. AB3: the part-row offset normalised in one place for every scrolling surface, both zoom paths.
6. Jobs: every `IO.asTask` / `Task.spawn` that computes a pure value, computed inside its task.
7. Tests: timing units, correctness beyond the render limit, fuzz extremes.
8. Light gate; main merged; Docs to write.

## Steps

- [x] 0. worktree (already set up: symlinks, `.lake` clones); status file; main merged early (`562124db`)
- [x] 1. bench `LeanTests/LongLine.lean` (`IDEIL_LONG_LINE_BENCH=1 ideil-gui-test`; profile mode
  `IDEIL_LONG_LINE_PROFILE=<kind>`); before figures in `/tmp/fx-fe1c-prof/bench-before.txt`
- [x] 2. render limit (`Text.renderLimit`, `shownPart`, `LineMap` cut with `overflowMark`), token limit
  (`Text.tokenLimit` in every lexer's `scanLine`, `MathScan`, semantic tokens), scroll clamp
  (`fitFrom`), brackets (`readFrom`), indent guides, words, completion prefix (commit `3705e2e6`)
- [x] 4. Search / References / Problems rows, infoview messages, hovers (`Text.cutLongLines`) (`b11ec833`)
- [ ] 5. AB3 part-row after a zoom
- [ ] 6. jobs audit
- [ ] 7. tests (timing units, correctness, fuzz extremes)
- [ ] 3b. buffer edit with slices (proofs in `proofs/IdeilProofs/Core/Buffer.lean` to follow) - optional
- [ ] 8. gate, main merged, Docs to write
