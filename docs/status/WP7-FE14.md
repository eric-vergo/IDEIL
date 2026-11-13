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
  commit, reason stated; compare run after it at 0 px, watched path, hidden because another agent held the
  GUI lock); decision, BUGS rows, guide, MAC-APP `77deed7d`; API pages.
- Own tests: `ideil-gui-test` FE14 / A1b / V3 checks pass (the only failure, `R6M2 timing`, is load: load
  average about 60); flow `bash scripts/gui-smoke.sh <out> --flow docs_button` passes.
- Next: `bash scripts/qa.sh --quick`, merge main, rebuild, own tests again.
