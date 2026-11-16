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
- [x] 1. Reproduced: `LeanTests/SymlinkOperations.lean` on the parent's code: 0 passed, 9 failed (the
      outside folder's contents deleted, `not a directory`; the cycle case even deleted the
      scratch folder above it through `../..`; the scan and Find in Files hang on a link cycle and
      list files outside the workspace). Commit `5caaa55f`.
- [x] 2-4. Fix (`8259d20a`): `lstat` in `c/ideil_sys.c` (`ideil_sys_lstat`, kind 3), `Kind.link`,
      `lstat`, `isLink`, `isRealDir`; `removeAll` / `remove` never follow a link; the Library's
      `removeTree` removed (it calls `removeAll`), `sizeOf` does not follow links; `Tree.walkEntry`
      (walks list a link only when it names a file inside the workspace, never descend through
      one); `pageHashes`, `BlueprintAnchors.pages`, `Ilean.walk`, `Ilean.walkLean` descend only
      into real directories. Trash: `DialogAction.deletePath p toTrash`, `Cmd.deletePath p
      toTrash`, `Tree.trashWith` / `trash` (never delete for good), `AppMsg.pathTrashFailed`,
      `treeTrashFailedDialog` (VS Code's question, Cancel selected). `ideil-gui-test` with
      `IDEIL_FX5_ONLY=1`: 14 passed, 0 failed.
- [x] 5. Scenarios `tests/scenarios/FX5_delete_link.txt`, `FX5_delete_link_trash_failed.txt`:
      fail on the parent (sources checked out from `f5621a3a`, `ideil` rebuilt), pass on the
      branch (`858e7196`).
- [x] 6. Docs: `docs/decisions/WP7-FX5-links.md` (the audit table, the Trash fallback before and
      after, the defaults pending review), BUGS (QA10-LB301 closed; QA10-FX501 to FX504), FEATURES
      rows and `manual/coverage.tsv`, the guide (Explorer files), the architecture (Project files),
      the purity ledger (`ideil_sys_lstat`), API pages.
- [x] 7. Gate: `qa.sh --quick` QA PASS on `8a3a4565` (654 s; gui-test and engine-unit passed on
      the stage's retry). Main (`37045a00`) merged without conflicts; build `--wfail` with every
      test executable; own tests pass (`IDEIL_FX5_ONLY=1` 14/0, `ideil-gui-test` 4036/0,
      `ideil-rt-test` 18/0, scenarios FX5 and T1_tree_ops_disk). The merge touched shared files, so
      the quick gate ran again: its only failures were load (the unit timing check `50k first frame
      < 150 ms` at 160 ms, and gui-test's 120 s limit); both pass alone (unit 1078/0, gui-test
      4036/0 in 84 s).
