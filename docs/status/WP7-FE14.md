# WP7-FE14 status: Documentation button; the Welcome logo above the title

Branch `wt-fe14` (worktree `../IDEIL-wt-fe14`), cut from `e5c2be6d`. Model: Opus.
Spec: `docs/PLAN-7.md` §3.1 FE14, decision 18. Decision file: `docs/decisions/WP7-FE14-docs-button.md`.

## Plan

1. Activity bar: a Documentation item after Blueprint (`PxSide.Item.docs`, codicon `library`), a press
   runs Help: Documentation (opens the manual's web tab, or focuses it when one already shows it);
   target `activity:docs`, tooltip "Documentation".
2. Welcome page: the mark above the title (tile on the rows' left edge, the title and every row below
   it moved down by the tile and a gap); dropped when it would push rows off the page.
3. Tests: stub checks (PxSide, PxWelcome, the shell press on `@activity:docs`), a mouse-only GUI script.
4. Goldens re-baselined in one commit (the new activity item in every shot; the Welcome mark).
5. FEATURES rows, docs (decision file, architecture / user guide where they describe the activity bar
   and the Welcome page), BUGS row for the round-6 leftover.
6. Gate: `lake build --wfail` + tests, own tests, `qa.sh --quick`; merge main; rebuild.

## State

- Done: implementation `f7daa634`; hit digests `7cfd76eb`; FEATURES `396415d7`; goldens `591032fc` (one
  commit, reason stated; compare runs after it at 0 px on the branch and on the merged branch); decision,
  BUGS rows, guide, MAC-APP `77deed7d`; API pages; 100-column fixes. Main merged twice (last `e836b917`,
  main at `9bc7c18c`); ledgers union-merged (lakefile test libs, `LeanTests/Gui.lean`, BUGS).
- Own tests after the merge: `ideil-gui-test` 3279 passed, 0 failed; flow `docs_button` passes; golden
  compare 0 px on all nine.
- Quick gate: two runs under load averages of 60 to 120. Every stage passed or passed retried, except stages
  killed by their time limit (`engine-unit`, `pty`, `api`); each of those was re-run alone: `engine-unit`
  354/354, `api` PASS, `pty` 245 tests OK (4 skipped) on the merged branch. In an earlier full run
  `test_qa6_a10_big_paste_is_fast` failed under load (265 s of CPU) and passed alone on the branch
  (0.64 s CPU) and on main (0.70 s CPU).
- No `QA PASS` line: no single quick run finished with every stage green on this loaded machine.
