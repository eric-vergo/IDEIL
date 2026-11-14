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
- [ ] 7. Panel toolbar at 700 x 450 pt.
- [ ] 8. (a) recovery copies of a missing root; (c) Stop Trusting. (b) tested in TrustFixes.
- [ ] 9. Gate, merge.
