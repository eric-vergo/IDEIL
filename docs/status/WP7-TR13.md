# WP7-TR13 status: first general proof tranche

Branch `wt-tr13` in `../IDEIL-wt-tr13`, from `2fb81d45`. Model: Opus.
Spec: `docs/PLAN-7.md` TR13, `docs/research/round7/PROVABLE-PROPERTIES.md` §4, the task brief.
Strict axioms (decisions 57, 58): `propext`, `Classical.choice`, `Quot.sound` only.

## Plan

1. Survey the targets and the definitions the product calls (undo, buffer, `Rect` and the split
   helpers, the packed mouse and key words, the wheel, `SplitView`, then the cheap ones:
   `ChromeOp.translate`, the editor's scroll position, `solveL`, `Rgb.hex`, the recipe's Fix).
2. Statements first: one proofs file per IDEiL module, statements with `sorry`, commit `statements`.
3. Proofs, each main statement with a proved `example` or a `#guard` beside it.
4. Generated chapter (`scripts/proofs-check.sh --update`), API pages, decision file, BUGS rows if
   anything is found.
5. Light gate; main merged.

## Steps

- [x] 0. worktree, symlinks, `.lake` clones (root, manual, proofs); leantex at the pinned
      `370b7f88` in all three; baseline `proofs-check.sh` PASS (56 theorems, 19 modules)
- [x] 1. survey (targets in the decision file once written)
- [x] 2. statements: `319dea55` (13 files, every proof `sorry`)
- [ ] 3. proofs: done for undo, rect, wheel, mouse and key words, colour, recipe Fix and seeds,
      translate identity, split helpers, buffer (validity, line counts, three round trips);
      open: scroll position, split view
- [ ] 4. chapter, API pages, docs
- [ ] 5. gate, main merged
