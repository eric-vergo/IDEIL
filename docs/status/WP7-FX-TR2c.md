# WP7-FX-TR2c status: fixes from the Trust 2 QA pass

Branch `wt-fx-tr2c` in `../IDEIL-wt-fx-tr2c`, from `62907642`. Model: Opus. Preconditions FX-TR2a,
FX-TR2b: merged (`/tmp/ideil-merged/`). Record: `/tmp/ideil-qa/QA-TR2-result.json`,
`/tmp/ideil-qa/PASS-QA-TR2.md`, scripts `/tmp/qatr2-scripts/`.

## Plan

0. The launch code on a real test bundle (`bundle-app.sh --flavour test`): stub `ELAN_HOME`, the
   folder's and the parent's `lean-toolchain`, the terminal panel's `PATH` and `lean --version`
   while the prompt is up; hidden flows in `tests/gui/t1b.sh`.
1. QA10-QATR2-02: `IDEIL_TOOLCHAIN`, `IDEIL_GUI_NO_DIALOGS`, `IDEIL_WEB_TEST_URL` (and
   `IDEIL_DOCS_BASE`) as test hooks; the decision on `LEAN_SYSROOT`, `IDEIL_DOCS`, `IDEIL_SOURCE`.
2. QA10-QATR2-03: the banner's own foreground (banner pair), declared for the theme designer's
   Check page, at least 4.5:1 in every shipped preset.
3. QA10-QATR2-04: the trust chokepoint at every start of a process for a folder (restarts).
4. QA10-QATR2-05: one marked set for names and editor text.
5. QA10-QATR2-06: the close request with recovery off while the trust prompt is up.
6. QA10-QATR2-07: `t1b.sh trust` repaired; the worker filters of the other flows.
7. QA10-QATR2-08: the panel toolbar over the Search tab at 700 x 450 pt.
8. (a) recovery copies of a missing root; (b) the banner's Trust... after a menu command closed the
   prompt; (c) Manage Trust... with Stop Trusting.
9. Light gate; main merged; Docs to write.

## Steps

- [x] 0. Real test bundle (`/tmp/fx-tr2c-bundle`, built from `62907642`), hidden, stub `ELAN_HOME`
      (repro `/tmp/fx-tr2c-repro/run.sh`): folder's toolchain, parent's toolchain, none: no stub
      call, no child but the app; terminal panel: PATH has no folder-selected entry; with IDEiL's
      toolchain installed `lean --version` runs IDEiL's own lean; without it the user's typed
      `lean` reaches `$ELAN_HOME/bin/lean` in the folder (the user's command, as in any terminal).
      `t1b.sh launch-elan` now: folder, parent, terminal runs; strict (no call anywhere);
      `IDEIL_BUNDLE_APP` runs it on a real bundle. PASS on the stand-in.
- [x] 5. Close request: a dialog without a `Ctrl-Q` answer closes first (`closeRequestDialog`);
      the launch-elan flow's `quit` reproduced the timeout before the fix.
- [x] 6. `t1b.sh trust`: worker filter takes `ideil-engine-rt`; Blueprint Build in restricted
      mode asks again (the stale expect replaced). PASS (19, 12, 3, 11 expects).
- [x] 3. Engine trust gate (`engineGate`) at every worker/server start (Supervised, External),
      restart, `openDoc` and `update`; the bridge's restart path goes restricted; Restart Engine
      re-checks the banner's subjects. `tests/pty/test_trust_restart.py` 2/2 (supervised,
      embedded; the embedded one also caught the reload-from-disk path).
- [x] 2. Banner: VS Code's banner pair (list active selection), readable fallback; ≥ 4.5:1 in all
      eight presets (`LeanTests/TrustFixes.lean`).
- [x] 4. Marked set: U+00AD, U+034F, U+115F, U+1160, U+17B4/5, U+180E, U+2028/9, U+3164, U+FFA0,
      tags; C0/DEL as control pictures (tab a blank); width table; byte scanner; WebPolicy and
      ThemeFile use the one set; proofs restated (`isFlagged_iff`, `controlShown_safe`,
      `safeChar_blank`), proofs-check PASS, generated chapter regenerated.
- [x] 1. Hooks: `toolchain`, `guiNoDialogs`, `webTestUrl`, `webExternal`, `docsBase`;
      product-check static PASS (28 names), selftest PASS.
- [x] 7. Panel: tabs that would reach the toolbar are left out, the active one kept
      (`PxPanel.pills`, `toolbarLeft`); tested at 700 x 450 pt on six tabs.
- [x] 8. (a) a window without a folder restores the copies of roots that are gone
      (`Recovery.orphan?`); (b) a menu command closes the prompt, the banner's Trust… reopens it
      (tested); (c) Manage Trust… on a trusted folder: records, Stop Trusting
      (`AppJob.revokeTrust`, `AppMsg.trustRevoked`, `DialogAction.revokeTrust`); unit tests and
      `test_trust_restart.test_stop_trusting`.
- [x] Real test bundle rebuilt with the fixes: `IDEIL_BUNDLE_APP=/tmp/fx-tr2c-bundle/IDEiL.app
      t1b.sh launch-elan` PASS.
- [x] 9. Main (`82cd5d4f`, FX-BP) merged (conflict in `docs/qa/BUGS.md`: both blocks kept). Light
      gate after the merge: `lake build --wfail` (ideil, ideil-gui, ideil-engine, ideil-test,
      ideil-gui-test, ideil-engine-test, ideil-fuzz, ideil-product, ideil-gui-product) PASS;
      `IDEIL_FXTR2C_ONLY=1 ideil-gui-test` 379/0; `ideil-test` 1081/0; fuzz seed 7 PASS (48
      targets); pty `test_trust_restart` 3/3, scenarios 112, 113 OK; `t1b.sh trust launch-elan`
      PASS; style, brand, purity, layer, local_headers, trust-suites, toolchain-suites, walk-check,
      product-check static (+selftest), proofs-check: PASS. Before the merge also: pty
      `test_hot_exit`, `test_crash`, `test_unsaved_work` 39/0, `test_engine_ui` 23/0, scenario 69;
      t1b recover, recover-off, hotexit, hotexit-quit, bidi, trust-fsmonitor PASS; the real test
      bundle under `launch-elan` PASS. Banner contrast per preset: Dark 2026 9.9, Dark Modern /
      Dark+ / Dark 16 12.0, Light+ 6.1, Light 2026 11.2, IDEiL Dark 11.3, IDEiL Light 12.0 (: 1).

## Decision

`docs/decisions/WP7-FX-TR2c-trust-fixes.md` (defaults pending the owner's review there).

## Docs to write

- Guide, Workspace trust (`manual/Manual/Guide/*Trust*` or the trust section): `Workspace: Manage
  Trust…` on a trusted folder opens a dialog "Workspace Trust" listing the folder ("Trusted: Lean,
  Lake, Git and the blueprint site are on for", the subject and path), "The trusted folder(s) that
  cover it:" with each record (a parent folder's included), buttons **Stop Trusting** and **Close**
  (Close selected). Stop Trusting removes those records; message "Stopped trusting <name>:
  restricted mode"; the banner shows, no prompt; the site stops, a running build is cancelled, the
  engine stops. On failure: "Could not remove the trust: no trust file is set, or it cannot be
  written". On a restricted folder Manage Trust… still opens the prompt.
- Guide, Workspace trust: trust is asked again at every start of an engine process, at Restart
  Engine and automatic restarts, and for every text an engine elaborates, by the folder's real path
  at that moment: a trusted folder replaced by a link to an untrusted one is in restricted mode from
  then on (the prompt names the link's target).
- Guide, Workspace trust: Blueprint ▸ Build in restricted mode, on a project without a blueprint of
  its own, opens the trust prompt (the site is generated from the build) instead of a Build panel
  message.
- Guide, the window's close button with recovery copies off (`IDEIL_RECOVERY=off`): a dialog
  without a Ctrl-Q answer (the trust prompt, a delete question) closes unanswered and the app quits
  (asking first only for unsaved buffers).
- Guide, the restricted-mode banner: its colours are the list selection's (VS Code's banner
  defaults), readable in every theme; screenshots of the banner in light themes are stale.
- Guide, Explorer / names (and the TR14 section on invisible characters): the marked set now also
  has U+00AD, U+034F, U+115F, U+1160, U+17B4, U+17B5, U+180E, U+2028, U+2029, U+3164, U+FFA0,
  U+E0000–U+E007F (shown `▯`, counted in the Problems row); C0 controls and DEL show as Control
  Pictures (`␇`, `␛`, `␡`) in names, titles, the editor and the terminal UI's cells; a tab is a
  blank. The terminal title: a control shows as its picture (FX-TR2b's "as a space" is out of date).
- Guide, Environment (`manual/Manual/Guide/Environment.lean`): `IDEIL_TOOLCHAIN`,
  `IDEIL_GUI_NO_DIALOGS`, `IDEIL_WEB_TEST_URL`, `IDEIL_WEB_EXTERNAL`, `IDEIL_DOCS_BASE` are
  test-build hooks the shipped app ignores (the kernel check runs IDEiL's own toolchain's
  checkers); `LEAN_SYSROOT`, `IDEIL_DOCS`, `IDEIL_SOURCE`, `ELAN_HOME` stay (the decision file says
  why). SECURITY S-12's list of variables still honoured: drop `IDEIL_TOOLCHAIN`.
- Guide, recovery: a start without a folder (the app opened from the Dock or Finder) restores the
  unsaved copies of files whose folder no longer exists, with the usual notice.
- Guide, the panel: in a narrow window the tabs that would reach the toolbar are not shown (the
  active one is); VS Code's overflow menu is not there.
- Architecture, UI / trust (`Architecture/*` trust section): `EngineBridge.engineGate` (asked by
  `createEngine`, the wrapped `openDoc`/`update`/`restart`, `Supervised.State.gate`,
  `External.Config.gate`); the bridge's restart path turns restricted and closes the workspace's
  pool members; `TrustSubject.records`, `Project.Trust.recordsFor`; `AppJob.revokeTrust`,
  `AppMsg.trustRevoked`, `DialogAction.revokeTrust`, `TrustPrompt.manageDialog`,
  `State.trustRevokedMsg`; `State.closeRequestDialog`.
- Architecture, Core / Term: `Invisible.kind?` (the set), `Invisible.controlShown`, the byte check's
  lead bytes (`C2 CD D8 E1 E2 E3 EF F3`), `Screen.safeChar`; the width table's split ranges
  (U+034F, U+115F, U+3164 one cell). Proved: `isFlagged_iff` (new set), `controlShown_safe`,
  `safeChar_blank` (the generated "Proved Properties" chapter and `manual/proved.tsv` were
  regenerated by `proofs-check.sh --update`).
- Architecture, Gui / panel: `PxPanel.allPills`, `pills` (fit), `toolbarLeft`; `PxTrust.colors`,
  `minContrast`.
- Architecture, Project / recovery: `Recovery.orphan?`, `loadFor` with `root = ""`.
- Architecture, Rt: `TestHooks.Hook.toolchain`, `guiNoDialogs`, `webTestUrl`, `webExternal`,
  `docsBase`; `Kernel.Verify.checkerPath` reads the hook.
- FEATURES rows: Stop Trusting (`TrustFixes: manage: …`, `test_trust_restart.test_stop_trusting`);
  trust asked at every engine start (`test_trust_restart`); the banner readable in every preset
  (`TrustFixes: banner: …`); names show markers and control pictures (`TrustFixes: names: …`);
  the close request quits from a dialog (`TrustFixes: close request …`); copies of a folder that is
  gone (`TrustFixes: orphan copies: …`); the panel's tabs and toolbar (`TrustFixes: panel at 700 x
  450 …`); the start-up runs nothing of elan before trust, folder, parent and terminal
  (`tests/gui/t1b.sh launch-elan`).
- API pages (`bash scripts/api-coverage.sh --update`): new public declarations
  `Invisible.controlShown`, `PxTrust.colors`, `PxTrust.minContrast`, `PxPanel.allPills`,
  `PxPanel.toolbarLeft`, `EngineBridge.engineGate`, `Recovery.orphan?`, `Project.Trust.recordsFor`,
  `TrustPrompt.manageTitle`, `stopLabel`, `records`, `manageBody`, `manageDialog`,
  `State.trustRevokedMsg`, `State.closeRequestDialog`, `TrustSubject.records`, the five `Hook`
  constructors, `AppJob.revokeTrust`, `AppMsg.trustRevoked`, `DialogAction.revokeTrust`; changed
  signatures `PxPanel.pills` (a layout argument), `Project.createSupervised`, `createExternal`,
  `startWorker`, `Engine.Supervised.create` (a `gate` argument); `IdeilProofs.Core.Invisible.
  controlShown_safe`, `IdeilProofs.Term.Screen.safeChar_blank`.
