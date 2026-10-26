# Night log, round 3 (resume point)

Read `docs/PLAN-3.md` (the contract), then `docs/plan3/{ui,engine,terminal}.md` (designs), then
`docs/status/WP3-*.md`, then `git log --oneline -30`. Protocol as round 2 (`docs/PLAN-2.md`): two Opus
slots in worktrees, acceptance on the merged tree, push after every merge, decision files, 40-min
heartbeat. **Manual QA passes run solo** (no new dispatch while a QA or fix pass runs). Worktree agents:
symlink `vendor/lean4lean` and `tests/harness/node_modules`, `git merge --ff-only
claude/ideil-research-scope-az6yia` first, `source scripts/env.sh`.

Baseline at start: `610d802` (round 2 complete). Test project: /Users/eric/Documents/GitHub/Rokicki-s-Constant
(user bumping it to v4.35.0; Mathlib cache fetched by the orchestrator when it is).

## Timeline (America/New_York)

- 2026-10-25 21:27  Phase 0: PLAN-3, plan3 designs, log started.
- 2026-10-25 21:33  Phase 0 committed; dispatching U1 (slot A) and E1a (slot B). Rokicki still on v4.34.1: Mathlib fetch deferred until the user bumps it.
- 2026-10-25 22:00  E1a merged (584fc57): tags, declStatus, accomplished, ideil-engine-test; U1 merged (e54f0e8): deco layer, Theme.gui, box borders. Tree: unit 480/0, gui 92/0, engine-unit 25/0, engine 106/0, purity PASS, pty 127 OK, gui-smoke PASS. App rebuilt for the user to check the lines on screen. Dispatching E4a (slot A) and E1b (slot B).
- 2026-10-25 22:08  User verified U1 on screen in IDEIL.app: pane lines and the rounded active tab look right (the open issue in WP3-U1-decorations.md is closed).
- 2026-10-25 22:11  Plan amended per the user: QA-0 (GUI QA tooling: full-window IDEIL_GUI_SHOT, IDEIL_GUI_SCRIPT driver, mac-window-shot.sh, docs/QA-GUI.md) added before QA-1. User asked to grant Screen Recording + Accessibility to the terminal app.
- 2026-10-25 22:14  Screen Recording granted to Terminal and verified from this session (screencapture -x works, 3456x2234, no restart needed): agents can capture the real window and the menu bar. Accessibility still to confirm when a real click is needed.
- 2026-10-25 22:17  Accessibility granted to Terminal and verified (System Events menu queries work). PLAN-3 amended: QA-0 adds scripts/mac-drive.sh (real clicks/keys/menu clicks via osascript, window capture); QA passes drive the real app with real input and read real captures.
- 2026-10-25 22:19  PLAN-3 amended per the user: QA-A (full existing-feature pass with real input) + F-A inserted right after QA-0, before further coding dispatch.
- 2026-10-25 22:37  E1b merged (87a81be): kernel merge, decl-status push, progressLine, audit; E4a merged (e36cc18): protocol, worker, Supervised. Tree: unit 498/0, gui 92/0, engine-unit 127/0, engine 190/0 (3 engines), kernel 7/0, purity PASS, pty 127 OK. Dispatching QA-0 (slot A, tooling) and E4b (slot B); QA-A runs solo after both merge.
- 2026-10-25 23:16  E4b merged (9eb12bd): supervised default, kernel via engine, worker bundled (header cycles: parent 49 MB flat vs 2.8 GB embedded); QA-0 merged (40e9dc7): full-window shots, script driver, mac-drive.sh real input. Tree: unit 498/0, gui 98/0, engine-unit 157/0, engine 191/0, kernel 11/0, purity PASS, pty 148 OK, gui-smoke PASS, bundle PASS. App reinstalled. SOLO: dispatching QA-A (every existing feature, real input); no other dispatch until QA-A and F-A are done.
- 2026-10-25 23:52  QA-A done (cd28bcb): 46 app + 24 TUI scenarios, 14 bugs QA6-A01..14 (4 P1: dropped chars >16/frame, Cmd-H hides app, F12 raylib screenshot, foreign toolchain not routed external). SOLO: dispatching F-A.
- 2026-10-25 23:57  User ask: infoview coverage (dropdowns). Finding: a left press in the infoview only focuses the pane; toggles are keyboard-only. Added U11 (infoview mouse interactions, slot B right after F-A) + a mandatory infoview checklist for QA-1..3/Q to PLAN-3.
- 2026-10-26 00:45  F-A merged (c4623d6): all 14 QA6-A bugs fixed + 2 usability items; raylib now linked statically (GLFW char ring + F12 intercept), foreign toolchain → external, 2 MB paste 30 s → 0.36 s, glyph fallback, gui-regress.sh. Acceptance on merged tree: unit 499, stub 118, engine-unit 157, pty 151 OK, engine 191, kernel 11, purity/smoke/regress/bundle PASS. Solo rule lifted: dispatching U3 (A) and U11 (B).
- 2026-10-26 01:16  U11 merged (292ef68): click toggles infoview sections/cases, message rows jump to the diagnostic, Left/Right fold, pointing hand; scenario 60, gui-regress infoview_click, 17 unit checks; verified in the real app. Acceptance: unit 518, stub 120, engine-unit 157, pty 152 OK, purity/smoke/regress/bundle PASS. Dispatching T2 (B). U3 (A) running since 00:45.
- 2026-10-26 01:41  U3+U3b merged (7f7e623): native menu bar (IDEIL/File/Edit/View/Go/Window), activation, single-binary IDEIL (launcher folded into c/ideil_gui_cocoa.m), macOS min 26.0 (static raylib floor), mac-menu-check PASS incl. menu Save and Quit. Acceptance: unit 518, stub 133, engine-unit 157, pty 152 OK, smoke/regress/bundle/menu-check/mac-smoke PASS. Dispatching U2 (A); T2 reported done (aadf692), merging next.
- 2026-10-26 01:48  T2 merged (8104317): Ideil/Term/Vt.lean (0 partial), 15 fixtures (pyte oracle + hand) x chunk sizes 1/7/64/4096/whole, 1 MB feed 63-73 ms, fuzz vs pyte traced all diffs to pyte bugs. Acceptance: unit 639, stub 133, engine-unit 157, purity PASS, fixtures regen identical, pty 152 OK. Dispatching T1 (B). U2 (A) running since 01:41.
- 2026-10-26 02:21  U2 merged (56f732f; Unit.lean append conflict with T2 resolved, both kept) and T1 merged (798a321): context menus in every region + Shift-F10 + harness click; pty shim (76 lines, master O_NONBLOCK: macOS blocks writes despite POLLOUT), Pty binding, Encode table reusing T2 TermModes, Cmd bit 27, TUI poll readInput. Acceptance on merged tree: unit 690, stub 139, engine-unit 157, purity PASS, pty 153 OK, smoke/regress/bundle PASS. Dispatching U10a (A) and T3 (B).
