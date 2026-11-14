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
- [x] 3. proofs: 62 new theorems (118 in 30 modules), no `sorry`, the three axioms only; a proved
      example or `#guard` beside each main statement, the hypotheses checked where they are not
      trivially met. Undo, buffer (validity of every edit and movement, line counts, three round
      trips), `Rect` and the split helpers, the packed mouse and key words (by hand over the bits),
      the wheel, the split view (limits, filling the container, proportional path independence),
      `translate`'s identity, the scroll position's normal form, `solveL` and `Rgb.hex`, the
      recipe's Fix and seeds, theme modes, rules and the slot table
- [x] 4. chapter and API pages regenerated (`proofs-check.sh --update`, `api-coverage.sh
      --update`); `Manual.ProvedProperties` and the 17 changed API pages built; decision file
      `docs/decisions/WP7-TR13-general-proofs.md` (every target: proved, not proved, dropped, why);
      `docs/STYLE.md` "Proofs" (the `Gui/` path, private helpers through `rfl` equations, models of
      C packing). No defect found, so no BUGS row; no product code changed
- [x] 5a. light gate before the merge: `lake build --wfail` (858 jobs); `proofs-check.sh` PASS
      (118 theorems, 30 modules, 1507 declarations, 0 faults; self-test 7 ok); style, brand,
      purity, layer, local_headers, docs-coverage, api-coverage, feature-coverage PASS; manual
      modules `Manual.ProvedProperties` and the 17 changed API pages built
- [x] 5b. main (`b6ed1fc7`) merged without conflicts; `lake build --wfail` (876 jobs) and the test
      executables `ideil-test`, `ideil-gui-test`, `ideil-engine-test` (1194 jobs) built;
      generated files regenerated (chapter, index, API pages, Non-Lean chapter: no change);
      `proofs-check.sh` PASS (118 theorems, 1515 declarations, 0 faults); the static checks above
      PASS; `Manual.ProvedProperties` and three API pages rebuilt

Not run (the round's light gate): `qa.sh`, `accept.sh`, the test suites (no product or test code
changed)
