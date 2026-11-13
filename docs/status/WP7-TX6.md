# WP7-TX6 status: math in hovers and the infoview, and the per-document layout cache

Branch `wt-tx6` (worktree `/Users/eric/Github/IDEIL-wt-tx6`), cut from main `865cee40` (TX4, TX5, FE13, FE13b,
FX7 merged; FX9 not yet). Model: Opus. Spec: `docs/PLAN-7.md` §3.5 "TX6 - Hovers and the infoview (stage 4b)"
and the task brief (layout cache, engine switch, hit testing, timing, golden, the math golden's determinism).
LeAnTeX at the pinned `370b7f8` (three manifests, unchanged).

## Plan

0. M2 before (feel runner `pane-infoview`, `pane-markdown`) on the base build.
1. Layout cache: the infoview (`Infoview.buildAll`), the Markdown preview (`layoutLines` of its rows), the hover
   (`PxHover.contents`); keyed by content version, width, font metrics and theme; property test.
2. Math in the hover (pixel flow: inline boxes, line height the maximum of text and formulas, display blocks).
3. Math in the infoview's messages (cells, as the preview: inline formulas over their cells, display blocks).
4. Engine switch (`IDEIL_MATH_ENGINE`), formulas LeAnTeX rejects, recolouring; hit tests with formulas.
5. Timing (hover with ten formulas, infoview update with fifty), M2 after, the hover M2.
6. The math golden's determinism (twenty runs), the new golden in its own commit.
7. Docs, FEATURES, BUGS, decision file, gate, main merged.

## Step log

| Step | Commit | What |
|---|---|---|
| 0 | (this commit) | worktree, status file; M2 before running |

## Resume notes

- Scratch: `/tmp/tx6-*` (feel runs `/tmp/tx6-feel-*`, builds `/tmp/tx6-build*.log`).
