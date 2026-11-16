# WP7-FX16a status: main green for acceptance, small Trust and web items

Branch `wt-fx16a` in `../IDEIL-wt-fx16a`, from `31a5740b`. Model: Opus. Preconditions FX-TR1, FX-TR2c,
FX-BP, FX13, FX14: merged (`/tmp/ideil-merged/`). Sources: QA-TR1 (`/tmp/ideil-qa/PASS-QA-TR1.md`,
`QA-TR1-result.json`, evidence `QA-TR1/`), BUGS rows RV-TR1-B7, QA10-DOC501, QA10-DOC502.
Decision: `docs/decisions/WP7-FX16a-small-trust-web.md`.

## Steps

- [x] 1. QA10-QATR1-01: reproduced (4 failures with `IDEIL_TEST_UNITS=F12Round5.run,R6D4Source.run`);
      F12Round5 registers the page's server as the blueprint site before each jump (`ownSite`),
      R6D4Source as the documentation server. 123/0 with WebLinkSource.
- [x] 2. `ideil-engine-test --auto-blueprint`: reproduced (47/1, "Restricted mode"); the plugins check
      writes the trust record into a scratch `IDEIL_HOME`'s `trust` file (the shipped engine's place)
      instead of `IDEIL_TRUST`. 48/0.
- [x] 3. Golden `v3_6_find` re-baselined in its own commit (`57986fbc`): `gui-regress.sh
      --update-goldens` under the GUI lock (watch on for golden; the watch driver ran the flow);
      only `v3_6_find.png` kept: the change is 18 px, a 1 × 18 px line at (70, 792–809) points, the
      stray caret. The four other rewritten goldens were put back (their differences lie in the
      masked status card). gui-regress PASS.
- [x] 4. Whole suites once under gate slot 1 (load 6–8): stub shards 1316 + 727 + 2059 + 1275 passed,
      0 failed; gui-timing 50/0; unit 1074/0; unit-timing 7/0; pty 310 tests OK (5 skipped: no
      `IDEIL_MATHLIB_DIR`, a planted-name race); fuzz PASS (48 targets, 94,000 inputs, seed 7);
      engine own-route lanes (fx:*, feat:*, rename … lakerule, post) all green but one row of `misc`
      (`FAIL dead-server handling: exit 0`, twice): the external engine no longer runs a `lean` from
      PATH (EN4, FX-ENb) — FX-ENb already rewrote that row on main (`aa12dd92`), so it goes with the
      merge; engine-unit 629/0; auto-blueprint 48/0. Not run: the external-engine lanes (beam436,
      oldtclsp, oldtc48, oldtc43, oldtcstop, elandefault) and `oldtc` (also the external route).
- [x] 5. QA10-QATR1-03: Lean-only (no Objective-C change): the `nav` arm sends a `mailto:` address
      to `webAskOutside` (the `open` arm's press gate and verdict) after showing the tab's page again;
      a later `fail` of it changes nothing. WebLinkSource +4 checks; new hidden flow
      `t1b.sh mailto` (plain link and `target=_blank` reach the opener, a script's does not) PASS.
- [x] 6. QA10-QATR1-05: `TrustView.subjects` (one subject per path) for Manage Trust and Stop
      Trusting's answer; TrustFixes +2 checks.
- [x] 7. QA10-QATR1-02: `State.scratchUnkept` / `quitNames`: with copies on but not writable the
      quit names "the Scratchpad's input" (alone when no tab is unsaved); `uncopied` names it when its
      copy is not current. UnsavedWork +9 checks; `tr15_hotexit_nocopy.txt` extended
      (`t1b.sh hotexit-quit` PASS); pty test_unsaved_work, test_hot_exit 18 OK.
- [x] 8. RV-TR1-B7: `ideil_gui_webview_flood` in `c/ideil_gui_testhooks.c` (stand-in in
      `c/ideil_gui_nohooks.c`), `rlWvFlood`, `Driver.flood`, step `web <id> flood <n> <link>`; the
      gate flow floods 100 lines then a press and a jump: PASS; with `bulk()` returning 0 it fails
      (`expect failed (step 30 …): message ~ G.flooded was not found`). T1bHarness +2 checks;
      product-check static PASS.
- [x] 9. QA10-DOC501 (`docs-shots.sh --list`, mouse-only flows skipped, flow gate check with
      self-test), QA10-DOC502 (docstring), the 64 KiB head (431 when its end arrived too;
      ServeHardening +2), the busy mark after a lost report (cleared; engine scratch lane +1, fails
      without the fix).
- [x] 10. API pages regenerated (`94232d72`); main (`91db8396`) merged (`83a453d3`; BUGS.md: both
      sides kept). Light gate after the merge: `lake build --wfail` (default targets) and `ideil
      ideil-gui ideil-test ideil-gui-test ideil-engine-test ideil-engine ideil-fuzz ideil-product
      ideil-gui-product` green; stub units F12Round5, R6D4Source, WebLinkSource, TrustFixes,
      TrustPrompt, T1bHarness, ServeHardening, DocsBooks, M1Dialogs, FAFixes, HotExit 491/0;
      `IDEIL_UNSAVED_ONLY` 47/0; `ideil-engine-test --scratch` 35/0, `--auto-blueprint` 48/0; engine
      lane misc 35/0; hidden flows `t1b.sh mailto gate hotexit-quit` PASS; pty test_unsaved_work,
      test_hot_exit 18 OK; style, brand, purity, layer, local_headers, trust-suites,
      toolchain-suites, gui-flow-check (+ self-test), product-check static PASS; api-coverage
      `--update` and purity-doc: no change after the merge.

## Notes

- The external-engine lanes and `oldtc` were not run (FX-ENb's). `misc`'s dead-server row failed on
  this branch before the merge and passes after it (FX-ENb's rewrite).
- Not in this package (FX16b): QA10-QATR1-04 (C1 controls in the GUI editor), QA10-QATR1-06 (hair
  space in names).
- The pty test the QA notes suggested for QA10-QATR1-05 (`ideil <proj> <proj>/A.lean`) is not added; the
  reducer checks in TrustFixes cover the dialog and the answer.

## Docs to write

- Guide, Files (`manual/Manual/Guide/Files.lean:311`, "The scratchpad's input line is never asked
  about"): now wrong. True now: while recovery copies are on but cannot be written, a quit names "the
  Scratchpad's input" after the unsaved tabs (`Unsaved changes in a.lean, the Scratchpad's input.`) and
  asks also when no tab is unsaved; the question for tabs without a copy names it the same way when its
  copy is not current. Not asked about: a page's code in the Scratchpad, or copies switched off by
  choice. Save All saves the tabs (the input cannot be saved) and stays; Discard quits.
- Guide, web tabs (the web tab section): a pressed `mailto:` link, also one with a target, opens in the
  mail application ("Opening mailto:… in the browser"); the tab shows its page again. A page script's
  `mailto:` navigation without a press does nothing and says nothing (it said "The page tried to load a
  mailto: address in the tab…").
- Guide, Files (Manage Trust, `Files.lean:111`): the dialog lists each folder once also when the root and
  the active file are in the same Lake project; Stop Trusting says "Stopped trusting proj: restricted
  mode".
- Architecture, sites (`manual/Manual/Architecture/Sites.lean:188`, the server's head limit): a head
  longer than 64 KiB (its blank line included) is answered 431 whether or not its end arrived;
  `Serve.answerHead`.
- Architecture, engine (the supervised engine's reader, near the line cap and
  `Supervised.lostMessagesDiag`): a line over the cap also ends the busy state (`busy`, `progressLine`
  cleared): the status it carried is lost with it.
- Architecture, web tabs: `State.webAskOutside` (the press gate and `WebScheme.verdict` for an address a
  page asks to open outside; used by the `open` arm and, for `mailto:`, by the `nav` arm); `fail` of a
  `mailto:` navigation changes nothing.
- Architecture, trust: `TrustView.subjects`, `TrustView.onePerPath` (one subject per path; the Manage
  Trust dialog and `trustRevokedMsg` use them).
- Architecture, quitting: `State.scratchInputName`, `State.scratchUnkept`, `State.quitNames`;
  `quitAsks` asks when `scratchUnkept`; `Files.uncopied` names the Scratchpad's input.
- Testing chapter / `docs/QA-GUI.md`: the step `web <id> flood <n> <link>` (test build only:
  `ideil_gui_webview_flood` in `c/ideil_gui_testhooks.c`, the product's stand-in in
  `c/ideil_gui_nohooks.c`; `Driver.flood`, `Raylib.rlWvFlood`): `n` lines a page can cause in bulk, then a
  press and a jump, in one native call; the `gate` flow ends with it. The new hidden flow `t1b.sh mailto`
  (`tests/gui/t1b_web_mailto.txt`, fixture `tests/fixtures/web/web-mailto.html`).
- Testing chapter / `docs/QA-GUI.md` (docs-shots): `bash scripts/docs-shots.sh --list` prints the scripts
  a run without names takes; `docs_*_mouse.txt` (gui-smoke's flows) are left out; the flow gate
  (`gui-flow-check.py`) checks it.
- FEATURES rows: "a pressed mailto: link opens in the mail application" — `LeanTests/WebLinkSource.lean`
  (B5 mailto checks), `tests/gui/t1b.sh mailto`; "the quit names the Scratchpad's input when no copy keeps
  it" — `LeanTests/UnsavedWork.lean` (quit checks), `tests/gui/tr15_hotexit_nocopy.txt`; "the web queue's
  flood cannot push out a press and a jump" — `tests/gui/t1b_web_gate.txt` (flood step),
  `LeanTests/GuiScriptHarness.lean`.
- Screenshots: none stale (the golden `v3_6_find` is a test reference, re-baselined).
