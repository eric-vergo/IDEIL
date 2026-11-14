# WP7-FX13 status: GUI flows that cannot fail, and four harness gaps

Branch `wt-fx13` in `/Users/eric/Github/IDEIL-wt-fx13`, from main `2afb5fbd`. Model: Opus. Spec: the task brief
(no PLAN-7 block). Preconditions FX3, FX9, FX11, TX8, FX-TR2c merged (markers present). Scratch and logs
`/tmp/fx13-*`.

## Plan

0. The full `gui-smoke.sh` run starts (the mouse-only check); `point_layout`, `session`, `blueprint_build`:
   stale expectation or product defect, each decided and fixed.
1. Audit every scripted GUI flow: raw positions to named targets, an `expect` after every tested action; a static
   check (allow-list with reasons) in `qa.sh`'s fast static checks.
2. Quit with a modal dialog open: the product's behaviour (VS Code observed by FE3), then the harness's `quit`.
3. Shots of the hidden instance show pixel dialogs; a golden or digest check with a dialog open.
4. A plain-C entry point that wakes the frame loop, called when an engine answer changes the screen; M7 before
   and after (from rest, and with an answer delayed by 400 ms); idle CPU unchanged.
5. `parity.sh --gate --only <part>`: rows of parts not selected are "not run", not failed.
6. One complete hidden run of `gui-smoke.sh` and `gui-regress.sh` under a gate slot; main merged; light gate.

## Steps

- [ ] 0.
- [ ] 1.
- [ ] 2.
- [ ] 3.
- [ ] 4.
- [ ] 5.
- [ ] 6.

## Findings

- `blueprint_build` step 9: the press at cell (30, 29) aimed at the Build tab's old `[Cancel]` row; the button is
  in the panel's header now (`panel.button:Cancel`), so the build was never cancelled (stale position, as
  QA10-FX302).
- `session`: the session file holds `sidebarWidthPt = 252` since FE10 (`fc2d0035`, sessions in points,
  `docs/decisions/WP7-FE10-terminal-sessions.md`); the check still looked for `sidebarWidth = 36` (stale).
- `point_layout` step 22: `tile:infoview` 802 points high, the flow expected 792: FE13b shows the partly visible
  row under the last whole row at rest (decision 78, `docs/decisions/WP7-FE13b-vscode-scrolling.md`), so the tile
  runs to the card's bottom border (stale).

## Docs to write

