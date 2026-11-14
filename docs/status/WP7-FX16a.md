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
- [ ] 3. Golden `v3_6_find` re-baselined (own commit).
- [ ] 4. Whole suites once under a gate slot; each failure classified.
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
- [ ] 10. API pages regenerated; light gate; main merged.

## Docs to write

(filled at the end)
