# WP7-TR7 status: trust prompt and banner; recent projects prompt on next open

Branch `wt-tr7` in `../IDEIL-wt-tr7`, from `f948af8f`. Model: Opus.

## Plan

1. Model: `Ideil/UI/TrustState.lean` (`Trust` moved down, `TrustInfo`, `TrustView`); `Effect.site`
   (decision 68: restricted mode serves and shows no site built in the folder); jobs `checkTrust`,
   `grantTrust`, answers `trustChecked`, `trustGranted`; the chokepoint refuses `serveSite`.
2. Reducer: `Ideil/UI/RunTrust.lean`: the check on every new workspace root and active Lean file
   (`trustKick`, only with trust on), the dialog (Trust / Stay restricted) naming the subject (Lake
   root, repository top, loose file), the grant (`.docSwitched` re-runs the bridge's start path, git
   refresh), the command `Workspace: Trust This Folder…`, the site entry points leading to the
   dialog.
3. Banner: a row under the title bar in both UIs while the active context is restricted, with Trust
   and a close action.
4. Tests: in-process (`LeanTests/TrustPrompt.lean`), pty scenario, GUI flow (`t1b.sh trust`:
   prompt answered by mouse; restricted serves no site; trusted does).
5. Docs: FEATURES, SECURITY S-1, TR6 decision file default 1, guide, architecture, decision file.
6. Gate: build `--wfail`, own tests, `qa.sh --quick`; main merged.

## Steps

- [ ] 1. Model
- [ ] 2. Reducer
- [ ] 3. Banner
- [ ] 4. Tests
- [ ] 5. Docs
- [ ] 6. Gate and merge
