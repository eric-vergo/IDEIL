# WP7-FX13 status: GUI flows that cannot fail, and four harness gaps

Branch `wt-fx13` in `/Users/eric/Github/IDEIL-wt-fx13`, from main `2afb5fbd`. Model: Opus. Spec: the task brief
(no PLAN-7 block). Preconditions FX3, FX9, FX11, TX8, FX-TR2c merged (markers present). Scratch and logs
`/tmp/fx13-*`. Decision file: `docs/decisions/WP7-FX13-quit-dialog.md`. Bug rows QA10-FX1301 to FX1307.

## Steps

- [x] 0. The full `gui-smoke.sh` run starts: `golden_pane_math_mouse.txt` and `th12_slots_mouse.txt` type, so they
      are `golden_pane_math.txt` and `th12_slots.txt` now. The three failing flows:
      - `blueprint_build`: a STALE POSITION (QA10-FX1302): the press at cell (30, 29) aimed at the Build tab's old
        `[Cancel]` row; the button is in the panel's header now. The flow presses `@panel.button:Cancel` and
        `@status:blueprint`; its Blueprint: Open now opens a web tab (expected so).
      - `session`: STALE CHECK plus a PRODUCT DEFECT. The check looked for `sidebarWidth = 36` (cells); FE10 writes
        points (`sidebarWidthPt = 252`, `docs/decisions/WP7-FE10-terminal-sessions.md`). With the flow on named
        targets and expects, run 2 showed the side bar restored at 245 points instead of 252 (QA10-FX1301, fixed:
        the session is read before the first frame's geometry, the cells were derived at the terminal's cell and
        then taken as the truth; `applySessionPrefs` notes the cell it derived them at, `SessionPoints`' new check).
      - `point_layout`: STALE FIGURES from FE13b (decisions 78 and 85, `docs/decisions/WP7-FE13b-vscode-scrolling.md`):
        the infoview tile runs to the card's bottom (802, the row cut at rest), a sash drag is measured from the
        press point (700, not 702), the panel opens at a third of the launch window (241).
- [x] 1. Audit of every flow (below); `scripts/gui-flow-check.py` (stage `gui-flows` in `qa.sh`'s static checks).
- [x] 2. Quit with a dialog open: VS Code observed (decision file §1); the quit key ends every dialog
      (`State.keyEvent`, QA10-FX1304); the harness re-presses its confirmation (`Script.reconfirmFrames`).
- [x] 3. Dialogs missing from the hidden shots: a product defect, not the shot (QA10-FX1303): with the VS Code
      chrome off (gui-drive's default) the side bar's tree left a clip open, which cut everything drawn after it
      (tab strip, status bar, every overlay) on screen and in shots. Fixed in `PxSide.ops`; digest scene
      `dialog-chrome-off` (both digest files gained one row, no other row changed); regress flow `dialog_shot`
      (chrome off and on, ink in the dialog's box and the status bar).
- [x] 4. The frame loop's wake: `ideil_gui_wake_loop` (plain C, `c/ideil_gui_pace.c`), `EngineBridge.answerWake`
      called when a goals answer's goals differ from the last one; `Shell.answerFrame` (never held by `tickPlan`).
- [x] 5. `parity.sh --only`: meta.json `parts`; rows of parts not run are `not run` (selftest planted).
- [x] 6. Main merged (`06690a52`; t1b_books_refused, new on main, pressed a cell: converted); rebuilt with `--wfail`
      (default targets, ideil-test, ideil-gui-test, ideil-engine-test, ideil-fuzz, ideil-gui, ideil-product,
      ideil-gui-product, ideil); own tests again; under a gate slot one full `gui-smoke.sh` (84 jobs, 0 failed, no
      retry, no skip; load 6-8) and one full `gui-regress.sh` (9 flows PASS: golden watched by the owner's toggle, all
      goldens 0 px but v3_6_find 18 px, from main; dialog_shot box ink 35,641 with the chrome off and on, status bar
      11,233 / 14,602; idle_cpu 0.4 % editor and web tab, under the GUI lock).

## Measurements (timing lock, hidden instance, embedded engine, Goals.lean lines 4/5, 12 moves each)

| Case | Before | After | Load (1 min) |
|---|---|---|---|
| move from rest (1.5 s idle before each move): key to the swap of the goals | median 9.7 ms, max 20.1 | median 13.7 ms, max 21.4 | 4.7-8.0 |
| answer delayed 400 ms (`IDEIL_GOALS_DELAY_MS=400`) | median 508.8 ms, max 510.6 (answer to swap about 100 ms: held to 500 ms after the key's frame) | median 417.6 ms, max 425.8 (answer to swap about 5 ms) | 5-8 |
| idle CPU (feel runner `idle`, `idle-step`; A/B binaries alternated, 5 rounds) | median 0.6 / 0.6 % | median 0.5 / 0.5 % | 5-30 |

## The audit

Every flow under `tests/gui/` (140), the step lines of t1b.sh, gui-smoke.sh, gui-regress.sh, docs-shots.sh, v3-shots
and the parity and feel runners. Positions converted to named targets (new targets `pick.close:<k>`,
`gutter.mark:<line>`; target offsets `@<name> by <dx> <dy>`; new probe keys `image`, `scroll`, `cell`), an `expect`
after the actions each flow tests. Flows: qa_smoke, image, lang, markdown, input_picks, open_docs, menus,
palette_mru, quickpick, split, welcome, targets, dialogs, web_view, web_fail, web_tab, session (both), blueprint_build,
infoview_click, the Open URL row of a3_web (and of the t1b flows main has since moved to served pages), expects in
blueprint_fresh, split_blueprint, chrome_v3, v5_popups, v5_tabs, v5_zoom, v6_1x, v6_infoview, the regress glyph flows,
v2_dark2026, the docs flows (but docs_blueprint), the reference and manual-repro flows. The stub modules that pinned
the flows' cells (B1, B3, B4, B8, C1, C2, C3, C4, F3, FRound4, M1, M2, M3) check the named targets now
(`LeanTests/Support/Flow.lean`). Allow-listed: the feel runner's wheel positions (measured series), goal_hover (a
manual repro run by no runner).

Flows that turned out to test something broken: QA10-FX1305 (All messages press in the GUI infoview), QA10-FX1306
(the find widget past a narrow group), QA10-FX1307 (an input prompt not closed by a press on the status bar), all
open for FX14; each flow probes the step instead of expecting it.

## Docs to write

- Testing chapter / QA-GUI (scripted flows): `mouse <kind> @<name> by <dx> <dy>` and `move @<name> by <dx> <dy>` (an
  offset in points from the target's centre); new targets `pick.close:<k>` (a quick-pick row's ×) and
  `gutter.mark:<line>` (the diagnostic mark of a shown line, 1-based); new probe keys `image` (`fit`, `300%`),
  `scroll` (the focused editor's first shown line, 1-based), `cell` (the font cell in hundredths of a point); a
  `quit` step's Ctrl-Q confirmation repeats every 30 frames, at most 10 times.
- Testing chapter: `scripts/gui-flow-check.py` (stage `gui-flows` of `qa.sh`'s static checks): no window
  positions, an `expect` in every flow that acts, no run of spaces in an `expect` pattern (the parser joins words
  with one space), `*_mouse.txt` flows mouse-only; its allow-lists.
- Testing chapter: the test hook `IDEIL_GOALS_DELAY_MS` (hold the infoview's goals answer back; test build only);
  `scripts/parity.sh` rows of parts that did not run are `not run`; meta.json's `parts`; the VS Code harness session
  `quitdialog`.
- Guide (quitting): the quit key (Cmd-Q) with a dialog open closes the dialog unanswered and quits (with recovery
  copies at once, else through the quit question), as VS Code does with its native dialogs.
- Architecture, GUI chapter (frame loop): `ideil_gui_wake_loop` / `Raylib.rlWake`, `EngineBridge.answerWake` /
  `answerWoke`, `Shell.answerFrame`, `TickIn.answer` (a frame with an engine answer's new goals is never held by the
  background pacing).
- Architecture (sessions): `applySessionPrefs` notes the cell it derived the cells at also before the window is known.
- FEATURES rows whose test names changed: the row naming `golden_pane_math_mouse` (now `golden_pane_math`, line 1037
  of docs/FEATURES.md) and the row naming `th12_slots_mouse` (now `th12_slots`, line 973); feature-coverage reports
  both until the rows follow.
- FEATURES rows to add: the quit key from a dialog (`QuitFromDialog.run`); the frame loop's wake on an engine answer
  (`LeanTests.GoalTiming` wake checks, `FramePace` answer check); dialogs drawn with the VS Code chrome off
  (`GuiFlowHarness` clips, `gui-regress.sh --flow dialog_shot`).
- docs/status/WP7-TH12.md and docs/decisions/WP7-TH12-undrawn-slots.md name `th12_slots_mouse.txt` (now
  `th12_slots.txt`).
- Screenshots: none of the manual's shots were regenerated; the docs flows now wait on their states (the shots
  should be the same).
