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

- [ ] 0.
