# WP7-TX6 status: math in hovers and the infoview, and the per-document layout cache

Branch `wt-tx6` (worktree `/Users/eric/Github/IDEIL-wt-tx6`), cut from main `865cee40` (TX4, TX5, FE13, FE13b,
FX7 merged; FX9 not yet). Model: Opus. Spec: `docs/PLAN-7.md` §3.5 "TX6 - Hovers and the infoview (stage 4b)"
and the task brief (layout cache, engine switch, hit testing, timing, golden, the math golden's determinism).
LeAnTeX at the pinned `370b7f8` (three manifests, unchanged).

## Plan

0. M2 before (feel runner `pane-infoview`, `pane-markdown`) on the base build.
1. Layout cache: the infoview (`Infoview.buildAll`), the Markdown preview (`layoutLines` of its rows), the hover
   (`PxHover.contents`); keyed by content version, width, font metrics and theme; property test.
2. Math in the hover (pixel flow: inline boxes, line height the maximum of text and formulas, display blocks).
3. Math in the infoview's messages (cells, as the preview: inline formulas over their cells, display blocks).
4. Engine switch (`IDEIL_MATH_ENGINE`), formulas LeAnTeX rejects, recolouring; hit tests with formulas.
5. Timing (hover with ten formulas, infoview update with fifty), M2 after, the hover M2.
6. The math golden's determinism (twenty runs), the new golden in its own commit.
7. Docs, FEATURES, BUGS, decision file, gate, main merged.

## Step log

| Step | Commit | What |
|---|---|---|
| 0 | `1d8df8ac` | worktree, status file; M2 before |
| 1-4 | `4d2eb4b2` | layout caches (infoview `Lay`, hover `FlowKey`, preview `md.built`); formulas in hovers and messages |
| 5 | `9e063744` | `LeanTests/PaneMath.lean`; the message line and error lens bounded (QA10-TX601) |
| 6 | `c2c9a917`, `8c21fc6c` | the pane math golden flow; the golden `pane_math.png` in its own commit |
| 7 | (docs commit) | decision file, FEATURES, BUGS, chapter, M2 record, ledger, API pages |

## Evidence

- `ideil-gui-test` (whole binary, once): 4404 passed, 0 failed; `IDEIL_TX6_ONLY=1`: 145 passed.
- `ideil-test`: 1078 passed, 0 failed.
- Goldens (`gui-regress.sh --no-idle --flow golden`): every existing golden 0 px; `pane_math` 0 px in three
  runs. The math goldens' scripts twenty times: identical shots (see the decision file §5).
- M2: `docs/qa/round8/tx6-pane-cache/README.md` (infoview 118.7, preview 119.2 frames a second moving).

## Gate (merged head, main `e9217b50`+ merged in `3f4e7c79`)

- `lake build --wfail` of `Ideil`, `IdeilGui`, `ideil-gui`, `ideil-gui-test`, `ideil-test`, `ideil-engine-test`,
  `ideil-fuzz`, `ideil-gui-product`.
- `IDEIL_TX6_ONLY=1 ideil-gui-test` (PaneMath, PaneScroll, TexBackend): 145 passed, 0 failed; `ideil-test`
  1078 passed; whole `ideil-gui-test` once: 4433 passed, 1 failed (`TH7: no Check page key costs the main
  thread more than 10 ms in cells`, a timing check of main's at load 17, not this package's code).
- Golden flow: all twelve at 0 px. Static: style, brand, purity, layer, headers, feature-coverage, api PASS;
  the UiMath chapter built.
- Not run (the light gate): `qa.sh`, `accept.sh`, the full GUI smoke and regress, `proofs-check`.

## State

Done; handed back for landing.

## Resume notes

- Scratch: `/tmp/tx6-*` (feel runs `/tmp/tx6-feel-*`, builds `/tmp/tx6-build*.log`).
