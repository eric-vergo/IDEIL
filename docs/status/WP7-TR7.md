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

- [x] 1. Model (`d0731524`)
- [x] 2. Reducer (`d0731524`)
- [x] 3. Banner, cells and pixels (`d0731524`, `3687943a`)
- [x] 4. Tests: `LeanTests/TrustPrompt.lean` (in `ideil-gui-test`: 3362 passed, 0 failed); scenario
      `112_trust_prompt` OK; `t1b.sh trust` PASS (`tr6_trust_restricted` 17 expects, `tr7_trust_answer` 12,
      `tr6_trust_trusted` 3, `tr7_trust_site` 11). Decision 68 before / after: `allowed .restricted
      (.io (.serveSite d))` is `true` on `f948af8f` (exit 1), `false` on the branch (exit 0).
- [x] 5. Docs: FEATURES, coverage map, guide (Files: Workspace Trust; Environment), architecture
      (Project), SECURITY S-1, BUGS, QA-GUI, TR6 decision default 1, decision file, API pages,
      Command Reference. `feature-coverage` PASS, `docs-coverage` PASS, style PASS.
- [x] 6. Gate and merge: main merged three times (last `9d3a6883`); build `--wfail` with every test
      executable; `qa.sh --quick` QA PASS (1036 s; engine-unit passed on its retry alone, under
      load). An earlier run failed only the `fuzz` stage's web-location target, a main issue that
      FX1 fixed (passes on main `9d3a6883` and after the merge). After the merge: `ideil-gui-test`
      3385 passed, scenario 112 OK, `t1b.sh trust` PASS.

Not run (end-of-round batch): `accept.sh`, the golden suite, the other `t1b.sh` flows, the full pty
suite beyond the quick gate's.
