# WP7-FE17 status: the last scrolling surfaces, the panel height as VS Code, smooth scrolling

Branch `wt-fe17` (worktree `/Users/eric/Github/IDEIL-wt-fe17`), cut from main `d2393311` (FE13b, FE13, FE12,
FE6, LB3, FU1 merged). Model: Opus. Spec: the task brief (no block in `docs/PLAN-7.md`); the owner's decisions
83 (smooth scrolling: "Build it, off by default") and 85 ("Match VS Code in both"). Decision and observation
record: `docs/decisions/WP7-FE17-smooth-scrolling.md`; figures `docs/qa/round8/fe17-vscode/README.md`.

## Plan

1. The panel's automatic height: a third of the window taken once, at the first layout, and kept.
2. The build output and the Library page's list by points; the trace's `lp` for them and the completion list.
3. Observe VS Code's `editor.smoothScrolling` (session `smoothobs`); record it.
4. The setting, the palette command, the ease, frames while it runs, idle after.
5. Tests (stub; feel runner on and off; settings round trip; hidden GUI runs).
6. `scripts/parity.sh` M1 text x and M2 on the merged tree; docs, table of surfaces, gate, main merged.

## Step log

| Step | Commit | What |
|---|---|---|
| 0 | `3ee0537c` | worktree, status file |
| 1 | `333e83e4` | panel height taken once (`State.panelAutoPt`), PointLayout checks, guide |
| 2-4 | `8905baf3`, later | build output and Library by points; `SmoothScroll`, `RunSmooth`; the `smoothobs` session (run once, 3 runs inside, guard clean) |
| 4 | (setting commit) | `smoothScrolling` config key, View: Toggle Smooth Scrolling, frames while easing |
| 5 | (tests commits) | `LeanTests/SmoothScroll.lean`; the `IDEIL_FE17_ONLY=1` selector |
| 5 | (feel commit) | feel scenarios `pane-completion`, `pane-build`, `pane-library` (+ trackpad at 120 / 60 Hz), `wheel-smooth`, `wheel-smooth-off` |
| 6 | (docs commits) | guide, architecture, settings, command reference, FEATURES, BUGS, ledgers, THIRD-PARTY, API pages |
| 6 | (merge) | main `e9217b50` merged (FX9's `units%` main: the selector line kept beside `thSuites`) |
| 6 | `ff2a5cce` | goldens v3_3..v3_6 re-baselined (item 3 moves the panel), the seven others 0 px |
| 6 | `27b2d189` | parity gates on the merged tree (PASS), idle after an ease, the record |
| 6 | (merge) | main `769f5701` merged (TX6, LB2; both selectors kept in `LeanTests/Gui.lean`) |

## Evidence

- `IDEIL_FE17_ONLY=1 ideil-gui-test` on the merged head: 559 passed, 0 failed (Wheel, PointLayout, PixelScroll,
  PaneScroll, Library, FramePace, FrameTrace, SmoothScroll, R6B5aHit digests, ResizeScroll, PxEmbed, M3Menus,
  W2Session, SessionPoints, V5Polish, V7Polish). `IDEIL_TH_ONLY=1 IDEIL_TH_NO_TIMING=1`: 176 passed, 0 failed.
  `ideil-test`: 1078 passed, 0 failed (before the merge).
- Goldens (hidden): before the re-baseline v3_3..v3_6 differed (the panel's top), the seven others 0 px; after,
  all eleven 0 px.
- Feel runner and parity: `docs/qa/round8/fe17-vscode/README.md` (completion, build output, Library: 50 pt a notch,
  the swipe the same at 120 and 60 Hz; smooth on 12-13 frames a notch, off 1; idle after an ease 0.60 %, no frame
  after the last moving one; `parity.sh --only feel --gate`: PASS, M1 text x 0 pt, M2 rows pass).
- Hidden GUI flows: `t1b.sh library` PASS (24 expects); `gui-smoke.sh --flow` welcome, v5_popups, quickpick,
  v7_tree, split: exit 0. Goldens: all eleven 0 px after the re-baseline.
- On the last merged head: `lake build --wfail` and `ideil-gui-test ideil-test ideil-gui ideil-gui-product
  ideil-product`; `IDEIL_FE17_ONLY=1`: 559 passed, 0 failed; `IDEIL_TX6_ONLY=1`: 145 passed, 0 failed; style,
  brand, purity, layer, local headers, feature-coverage, api-coverage PASS; docs-coverage FAIL only on TX6's two
  rows (no `manual/coverage.tsv` line on main either).

## State

Done; handed back for landing.
