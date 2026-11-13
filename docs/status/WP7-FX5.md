# WP7-FX5 status: recursive delete follows symbolic links, and an audit of every tree walk

Branch `wt-fx5` in `/Users/eric/Github/IDEIL-wt-fx5`, from `f5621a3a`. Model: Opus. Spec: the task
brief (no PLAN-7 block). Precondition LB3 merged (`/tmp/ideil-merged/LB3`). Scratch `/tmp/fx5-*`.

## Plan

1. Reproduce QA10-LB301 as a unit test (fails on the parent).
2. `Ideil.Rt.IO`: an `lstat` wrapper (`c/ideil_sys.c`), `Kind.link`; `removeAll` and `remove` never
   follow a link. The Library's `removeTree` becomes `removeAll` (one implementation).
3. The Trash fallback: a delete confirmed for the Trash never deletes for good; when the Trash
   fails, VS Code's question "Failed to delete using the Trash. Do you want to permanently delete
   instead?" with Cancel selected.
4. Audit every recursive file operation; fix the unsafe walkers (no descent through a link; no
   file outside the workspace reported as inside).
5. Tests: unit, property over generated trees, link cycle in the scan and Find in Files, a pty
   scenario for Delete with no Trash and one for the fallback dialog.
6. Docs: decision file `docs/decisions/WP7-FX5-links.md` (audit table), BUGS, FEATURES, guide,
   architecture, ledgers, API pages.
7. Gate (build `--wfail`, own tests, `qa.sh --quick`), main merged.

## Steps

- [x] 0. Worktree, symlinks, `.lake` clones.
