# Night log, round 2 (resume point)

Read `docs/PLAN-2.md` (the contract), then `docs/plan2/{core,engine,editor}.md` (designs), then
`docs/status/WP2-*.md`, then `git log --oneline -30`. Orchestration protocol as in `docs/PLAN.md`
(two Opus slots in worktrees, acceptance on the merged tree, push after every merge, decision files,
40-min heartbeat). Worktree agents: symlink `vendor/lean4lean` and `tests/harness/node_modules`,
`git merge --ff-only claude/ideil-research-scope-az6yia` first, `source scripts/env.sh`.

Baseline at start: `081dde5` (round 1 complete, IDEIL.app bundled). qa.sh now also runs
`ideil-gui-test` and `purity-check`.

## Timeline (America/New_York)

- 2026-10-25 15:02  Phase 0: PLAN-2, plan2 designs, qa.sh stages, log started. Dispatching WP-A (slot A) and WP-L1 (slot B).
- 2026-10-25 15:11  WP-L1 merged (4744508): lexer + LexCache + overlay; unit 74/0, gui 18/0, purity PASS, 10k lines 26 ms. Dispatching WP-E1 (slot B). WP-A still running (slot A).
- 2026-10-25 15:21  WP-A merged (eec137c): Event model, shared App loop/Platform, c/ideil_gui_input.c; merged tree unit 100/0, gui 28/0, purity PASS, pty 85 OK. Dispatching WP-B (slot A). WP-E1 running (slot B).
- 2026-10-25 15:23  WP-E1 merged (44d44bb): Types additions, Requests/Goals, hoverAt, goalsStructuredAt, CLI modes; engine 72/0, unit 100/0, gui 28/0, purity PASS. Deviations: WP2-E1-state-location, WP2-E1-goal-diff (marks follow Lean's diffInteractiveGoals). Dispatching WP-E2 (slot B). WP-B running (slot A).
- 2026-10-25 15:38  WP-E2 merged (077f125): SrcPath, definitionAt (Init + lakeproj + Mathlib targets), referencesAt, renameAt, symbols; engine 86/0 (with Mathlib), unit 100/0, gui 28/0, purity PASS. Dispatching WP-E3 (slot B). WP-B running (slot A).
- 2026-10-25 15:43  WP-B merged (355bb1d): Layout/Focus/Theme/truecolour/overlay plumbing; unit 133/0, gui 30/0, purity PASS, pty 86 OK. Dispatching WP-C (slot A). WP-E3 running (slot B).
- 2026-10-25 15:48  WP-E3 merged (0bc9a01): semanticTokens, completionsAt with client ranking (WP2-E3-completion); engine 94/0, unit 133/0, gui 30/0, purity PASS. All engine packages done. Dispatching WP-D (slot B, pulled ahead of P3 to avoid a drawEditorRow collision with WP-C). WP-C running (slot A).
- 2026-10-25 16:03  WP-D merged (92dd63d): wide chars, QA1-13 fixed; unit 144/0, gui 31/0, purity PASS, pty 87 OK. Dispatching P2a (abbrev table + pure state machine, split from P2; slot B). WP-C running (slot A).
- 2026-10-25 16:10  P2a merged (dd551f4): abbreviation table (1865 entries) + Abbrev state machine + abbrev-sync qa stage; unit 161/0, gui 31/0. Slot B idle until WP-C lands (its main commit 5cb5ad7 exists; acceptance running).
- 2026-10-25 16:18  WP-C merged (7ca4a3d; conflicts with D/P2a resolved by hand): tabs, selection, clipboard, undo grouping, engine follows tab, eval guard warn; unit 204/0, gui 38/0, purity PASS, pty 92 OK, engine 93/0, gui-smoke PASS. Dispatching P1 (slot A) and P3 (slot B).
- 2026-10-25 16:53  P1 merged (adda7c0): Commands/KeyMap/QuickPick/Fuzzy, Ctrl-H fix; P3 merged (1a45ce4; conflicts resolved): highlighting, bracket match, semantic overlay; unit 264/0, gui 43/0, purity PASS, pty 98 OK, engine 93/0, gui-smoke PASS. Dispatching P2b (slot A) and P4 (slot B).
- 2026-10-25 17:29  P4 merged (0495533): find/replace, panel tabs, F8 nav, nav stack; P2b merged (6d4860f; conflicts resolved): indent/comment/line ops/abbrev wiring; unit 339/0, gui 47/0, purity PASS, pty 108 OK, engine 93/0, gui-smoke PASS. Dispatching P5 (slot A) and P6 (slot B).
- 2026-10-25 17:58  P5 merged (6444ce0): Infoview; P6 merged (a9caa8f; conflicts resolved): file tree, quick open, recent files; unit 396/0, gui 52/0, purity PASS, pty 113 OK, engine 93/0, gui-smoke PASS. Dispatching P7 (slot A) and P8 (slot B).
- 2026-10-25 18:34  P8 merged (c60b16e): HiDPI, zoom, shim split, recovery, Launch; P7 merged (fd9d7c5): definition/hover/refs/rename/outline/completion. ALL 16 FEATURE PACKAGES MERGED. Tree: unit 443/0, gui 78/0, purity PASS, pty 119 OK, engine 94/0 (Mathlib), gui-smoke PASS, bundle-app PASS. App reinstalled. Dispatching Q1 (QA round 3, slot A, no worktree).
- 2026-10-25 18:57  Q1 done (9fe1f2e): 35 scenarios, 17 bugs QA5-01..17 (6 P2, no P0/P1), soak 71k keys no crash but RSS to 3 GB (QA5-17). Dispatching F1a (GUI/engine fixes, slot A) and F1b (UI fixes, slot B) in worktrees.
- 2026-10-25 19:12  User verified by hand in IDEIL.app: tabs, file tree, go to definition work; the window close button on a dirty buffer shows the confirm prompt (yellow message) instead of quitting (P8 open issue closed).
- 2026-10-25 19:41  F1a merged (cf8068f): hover motion, read-only library targets, glyphs/atlas, zoom reflow, import cap (QA5-17 mitigated); F1b merged (3d29353): all UI bugs incl. QA4-01..03, restore-from-recovery. Tree: unit 478/0, gui 87/0, purity PASS, pty 126 OK, engine 94/0, gui-smoke PASS, bundle PASS. App reinstalled. Dispatching R (final regression + report).
- 2026-10-25 20:15  ROUND 2 COMPLETE at 20:15. R final regression on 5dccc3d: qa.sh `QA PASS (full, 280s)` (unit 478/0, gui 87/0, purity PASS, abbrev-sync up to date, pty `Ran 126 tests` OK skipped=2); engine 94/0 (Mathlib); purity-check PASS; bundle-app --dmg --install OK (app 177 MB, dmg 55 MB, /Applications/IDEIL.app reinstalled); mac-smoke `MAC SMOKE FAIL (1 failed)`: every step PASS except mathlib-check, whose engine-CLI checks pass but whose TUI steps still send round 1's C-g/C-b (now go to line / sidebar); tests/pty/test_mathlib.py (run by hand) fails 2/2 on the Home toggle. Both are stale test scripts, not product failures; not fixed (R is docs only). Report: docs/NIGHT-REPORT-2.md; QA2-07 marked fixed in BUGS.md (P8 recovery copy).
- 2026-10-25 20:17  Close-out: mathlib-check.sh and test_mathlib.py updated to round-2 keys (F9/F7/Home); MATHLIB CHECK PASS both engines; test_mathlib 2/2 OK. Heartbeat cron deleted. ROUND 2 CLOSED. HEAD pushed.
