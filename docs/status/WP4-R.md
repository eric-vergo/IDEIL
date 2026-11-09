# WP4-R: final regression + report (round 4)

Agent: Opus (`model: opus`), solo on the main checkout, 2026-11-09 13:45–. Base `274ecb4` (F-V + night log).
Logs: `/tmp/r/logs/*.log` (summary `/tmp/r/logs/summary.txt`), `.lake/qa/` for qa.sh stages.
Permissions at the start (probed 13:45): Automation, Accessibility and **Screen Recording granted**
(`screencapture -x /tmp/r/probe.png` exit 0 after the user's VS Code relaunch; an earlier probe at 13:44 in the
pre-restart session failed with `could not create image from display`).

## Final regression (all on `274ecb4`, product code unchanged)

| # | Command | Result | Tail |
|---|---|---|---|
| 1 | `lake build --wfail && lake build --wfail ideil-test ideil-gui-test ideil-engine-test` | PASS | `Build completed successfully (368 jobs).` / `Build completed successfully (446 jobs).` |
| 2 | `bash scripts/qa.sh` (full, 436 s) | PASS | `QA PASS (full, 436s): build=ok unit-build=ok unit=ok gui-test-build=ok gui-test=ok gui-test-home=ok purity=ok engine-unit-build=ok engine-unit=ok abbrev-sync=ok pty=ok` (`unit: 1073 passed, 0 failed`; `gui stub: 1762 passed, 0 failed`; `engine-unit: 303 passed, 0 failed`; `Ran 208 tests in 417.636s` / `OK (skipped=4)`: the four Mathlib pty tests, run in row 3b) |
| 3 | `bash tests/engine/run.sh` (embedded, supervised, external) | PASS | `engine tests: 289 passed, 0 failed`; header cycles supervised `parentRss=50` ×6, six worker pids, `workerRss` 383–384; embedded `parentRss` 794 → 2822 MB |
| 3b | the same + pty Mathlib tests with `IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib` (after mathlib-check created `Check/*.lean`) | PASS | `engine tests: 290 passed, 0 failed` (the Mathlib `--def` target now runs: 289 + 1); pty `test_mathlib` (embedded, external, watchdog) + `test_fr4 … test_qa7_405_switch_keeps_mathlib_worker`: `Ran 4 tests in 42.074s` / `OK` (external Basic open-to-idle 1.80 s, app RSS 62 MB) |
| 4 | `bash scripts/purity-check.sh` | PASS | `purity-check: PASS` (19 files under `c/`, all < 100 lines; `ideil_gui_web.m` 99, `ideil_gui_open.m` 82, `ideil_gui_image.c` 58) |
| 5 | `bash scripts/home-leak-check.sh` × 3 | PASS | `nothing written under HOME by ./.lake/build/bin/ideil-test (exit 0)`, `… ideil-gui-test (exit 0)`, `… ideil-engine-test (exit 0)` |
| 6 | `bash scripts/gui-smoke.sh` (1332 s) | PASS | `gui-smoke: PASS (exit 0; window shots …)`, 108 shots (table below) |
| 7 | `bash scripts/gui-regress.sh` (335 s) | PASS | `infoview_click: goal-row ink 5319 before the click, 0 after` / `idle-cpu: ideil-gui used 20 ms of CPU in 10 s idle (0 %)` / `idle-cpu: PASS` / `gui-regress: PASS` |
| 8 | `bash scripts/mac-smoke.sh` (1421 s) | PASS | `MAC SMOKE PASS`: environment PASS (1 warning: `playwright not resolvable`, the local `--no-save` install), `lake build --wfail` 368 jobs, TUI 3 s `engine idle (✓)`, native `20/20 functions match`, rt-test `IDENTICAL`, gui-smoke PASS (1332 s), `bundle-app --test` OK (22 s), bundle ships `ideil-engine`, mathlib-check PASS (52.7 s); shots restored by the script |
| 9 | `IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib bash scripts/mathlib-check.sh --reuse-preflight` (47 s) | PASS | `embedded: PASS   external: PASS` / `MATHLIB CHECK PASS`; TUI open-to-idle embedded Basic 2.8 s 890 MB, Heavy 4.0 s 2174 MB; external Basic 1.9 s 1204 MB, Heavy 3.1 s 2525 MB; goals=yes; deterministic tier 7/7 PASS (con-leche accepted 5 declarations, 84 ms). `docs/qa/deps/shots/*.txt` restored with `git checkout` |
| 10 | `bash scripts/mac-menu-check.sh` (dist app, 11 s) | PASS | `menus: PASS (Apple, IDEIL, File, Edit, View, Go, Lean, Git, Blueprint, Terminal, Window)`, `frontmost: PASS`, **`sidebar: PASS (/tmp/ideil-menu-shots/sidebar-before.png -> …/sidebar-after.png)`** (first real PASS since F-V's QA7-504: both PNGs are real window captures, the after shot has no sidebar), `save: PASS (File > Save wrote the typed Z (try 1))`, `quit: PASS` / `mac-menu-check: PASS` |
| 11 | `bash scripts/bundle-app.sh --dmg --install` | PASS | `== codesign (-)` / `…/dist/IDEIL.app/Contents/MacOS/IDEIL: replacing existing signature` / `…/dist/IDEIL.app: replacing existing signature` / `360M …/dist/IDEIL.app` / `== hdiutil …/dist/IDEIL-0.0.1-arm64.dmg` / `111M` (116,894,203 bytes) / `== installed /Applications/IDEIL.app` / `bundle-app: OK …/dist/IDEIL.app`. `/Applications/IDEIL.app/Contents/MacOS`: `IDEIL` 196,791,312 bytes, `ideil-engine` 180,918,864 bytes (14:55); `codesign --verify --deep` OK (ad hoc, `io.github.eric-vergo.ideil`); `diff -rq` against `dist/IDEIL.app`: identical. Then `bash scripts/mac-menu-check.sh /Applications/IDEIL.app`: `menus: PASS (Apple, IDEIL, File, Edit, View, Go, Lean, Git, Blueprint, Terminal, Window)`, `frontmost`, `sidebar`, `save`, `quit` PASS / `mac-menu-check: PASS` |
| 12 | language bar (bytes of tracked `.lean .c .h .m` outside the `.gitattributes` vendored paths) | ≥ 90 % | Lean 97.4 %, C 1.9 % (incl. headers), Objective-C 0.8 % |

gui-smoke scripts and shot counts (22 scripts, 108 shots): `qa_smoke` 2, `quickpick_mouse` 5, `image_mouse` 2,
`lang_mouse` 2, `welcome_mouse` 7, `palette_mru_mouse` 4, `markdown_mouse` 5, `session_mouse_1` + `_2` 1 + 3
(gui-session-check), `split_mouse` 9, `theme_mouse` 8 (`tm_*`), `web_view_mouse` 3, `blueprint_build_mouse` 6,
`open_docs_mouse` 3, `scratchpad_mouse` 5, `dialogs_mouse` 6, `blueprint_reader_mouse` 5, `work_queue_mouse` 3,
`sorry_tracker_mouse` 3, `targets_mouse` 15, `menus_mouse` 7, `input_picks_mouse` 4. Spot-read: `menus_lean`
(Lean submenu with keys, `Scratchpad` last), `sidebar-after` (mac-menu-check).

No regression failed; no `QA7-6xx` row filed.

## Capture addendum (Screen Recording)

Done: `docs/qa/round5/VERIFY.md` §Addendum (R). Hand pointer on 13 targets (hand on every clickable one, I-beam on
text, arrow on tree rows and empty areas), the web window on the served Rokicki site by real clicks: index, KaTeX math
on `Rokickis-constant/`, the d3 graph on `Dependency-Graph/`, `◀` back; Build and Serve → serving in 18 s.
VERIFY rows 6h and 12c → pass. Instance 52788 quit by Cmd-Q, nothing left.

## Docs

`docs/NIGHT-REPORT-4.md` (new); `docs/HANDOFF.md` "Round 4 complete (2026-11-09)" replaces "Round 4 in progress"
(with the `~/.config/ideil/` table: config, recent, projects, theme.conf, commands, sessions (realpath keying),
scratch); `docs/MAC-APP.md` config section (projects, commands, sessions); `docs/QA-GUI.md` (round-4 grants, the
scripted-GUI and shot-clock modes, permission probes); `docs/THEMES.md` already had W5's mouse section (no change).
Report sections (b), (c)/(d)/mouse parity, (e) and (g)/(h) were drafted by three Opus helper agents (read-only on the
repo; key map and menus generated from `KeyMap.lean` / `MenuTree.lean` by script) and checked and assembled by R.

## Left for the orchestrator / user

- Not pushed (per brief). PLAN-4's R row also lists "memory, delete the heartbeat cron": orchestrator items.
- `~/.config/ideil/scratch` (from Q) still there for the user to remove; `config` / `recent` untouched.
