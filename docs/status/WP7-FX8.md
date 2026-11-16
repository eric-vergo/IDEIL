# WP7-FX8 status: small safety and VS Code parity fixes

Branch `wt-fx8` in `/Users/eric/Github/IDEIL-wt-fx8`, from `ccfc7b80`. Model: Opus. Spec: the task
brief (no PLAN-7 block). Preconditions FX5, TR14, FU1, FX1, PV3 merged (`/tmp/ideil-merged/`).
Scratch `/tmp/fx8-*`. Tests: `LeanTests/SymlinkScanDeleteDialogs.lean`, run alone by `IDEIL_FX8_ONLY=1 ideil-gui-test`.

## Plan (one commit per item)

1. Workspace scan follows links whose resolved target stays inside the workspace (decision 84);
   Replace in Files re-checks the real path before it writes.
2. Invisible characters: (a) `WebPolicy` shown path falls back to raw on invisible format
   characters, fuzz oracle updated; (b) one shared marker function for the pixel chrome's
   untrusted texts.
3. Delete dialogs: VS Code wording for the permanent delete, Retry on a failed permanent delete,
   Cancel selected everywhere.
4. `scripts/bootstrap.sh` leaves the default toolchain alone; static check.
5. The raylib pin's message: names the update step.
6. Docs, gate, main merged.

## Steps

- [x] 0. Worktree, symlinks, `.lake` clones (root, manual, proofs).
- [x] 1. Links (`092082dd`): `Tree.walkEntry` / `walkCapped` / `insideReal`, `ConfigDir.realPath?`,
      `Search.replaceOnDisk root` (checks before load and before write), `Cmd.replaceInFiles` carries
      the root. `IDEIL_FX8_ONLY=1` checks pass; FX5's 14 checks pass.
- [x] 2a. Web path (`3a1d7483`): `WebLocation.unsafeChar` + invisible set; fuzz oracle and four
      regression cases (found on the old code by the extended oracle).
- [x] 2b. Pixel chrome (`59a5d860`): `Screen.safeText` at Render's text op, the window title, the
      detached web window title; `UiMetrics` measures as drawn. Goldens 12/12 at 0 px.
- [x] 3. Delete dialogs (`a8aa3a4b`): VS Code wording (observed in the pinned copy's message table
      and delete function), `treeDeleteFailedDialog` with Retry, Cancel selected; scenarios 93,
      FX5_delete_link updated, FX8_delete_retry new; M2Mouse and targets_mouse.txt coordinates.
- [x] 4. Bootstrap (`64e64022`): no `elan default`; rule G in toolchain-suites-check.py.
- [x] 5. raylib (`e3abb368`): the refusal names the update step; provenance.sh checks it.
- [x] 6. Docs: decision file, BUGS QA10-FX801..806, FEATURES rows, coverage, guide (Files, Search,
      Editing), architecture (Project, Term, GuiWeb), API pages.
- [x] 7. Main merged (77 commits; Gui.lean and BUGS.md conflicts kept both sides). TR12 had landed
      proofs about the old `walkEntry`: `walkEntry` rewritten without early returns (same behaviour)
      and `proofs/IdeilProofs/Project/Tree.lean` restated (`walkEntry_descend`, `walkEntry_follow`,
      `walkEntry_list`, `insideReal_iff`); proofs-check PASS. Build, own tests, static checks pass.
