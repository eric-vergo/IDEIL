# WP4-FV status: fixes for the real-input verification V (QA7-501..505)

Done (solo, main checkout, branch `claude/ideil-research-scope-az6yia`; fixes + tests `977bd87`, docs in
the following commit). Decision file: `docs/decisions/WP4-FV-fixes.md`. Rows: `docs/qa/BUGS.md` "Round 4:
real-input verification (V)" and the consolidated QA7 table, all 5 updated.

## Rows

| Row | Result |
|---|---|
| QA7-502 (P2) | fixed, option (a) (decision): measured that an engine restart (Ctrl-R, the most a watchdog could do) does not stop the in-process growth (6.3 → 13.1 GB in the 1.1 s after it); the app's embedded engine refuses `#eval`, `#eval!`, `run_cmd`, `run_elab`, `run_meta`, `#guard` in the scratchpad at once with `#eval is not available with the embedded engine (use the default supervised engine); #check/#print/#reduce work` (`Engine.guardEmbeddedScratch` in `EngineBridge.createEngine .embedded`); the engine CLI and the supervised worker unchanged |
| QA7-501 (P3) | fixed: the session file is keyed on the root's real path (`Session.canonical`), `loadFrom` accepts another spelling of the same folder; nothing migrated; PURITY row `Ideil/Project/Session.lean` 1 |
| QA7-503 (P3) | not reproduced: the middle press already takes C4's refocus + re-dispatch path; the reducer, a `gui-drive.sh` script and a real Quartz button-2 click on `dist/IDEIL.app` (G2 focused, G1's `b.lean` closed) all work; pinned by `FVRound4` |
| QA7-504 (P3, tooling) | fixed: a missing or empty shot is `sidebar: SKIP (… <files> missing or empty …)`, never PASS |
| QA7-505 (P3) | fixed (decision): the chrome bar's file label and tab counter take a slot fixed per layout (`View.chromeNameSlot`, engine label reserved at 36 cells); the label, counter, `Ln …` and the engine item's start no longer move with the engine text |

Tests: `LeanTests/SessionFolderRegressions.lean` (lib `FVR4Tests`, run by `ideil-gui-test`: 501 keys / save-load across
spellings, 502 guard, 503 three-tab and one-tab-per-group cases, 505 at 120/140/160 × three engine texts);
`embeddedScratchGuardTests` in `LeanTests/Engine.lean` (5); `tests/pty/test_fvr4.py` (501: `/tmp/…` →
`/private/tmp/…` relaunch restores the tabs, one session file); `tests/pty/test_b6.py` (embedded runaway
refused, RSS 414192 → 414480 kB, `#check`, Ctrl-R, `#reduce`; the `#eval` rows on the supervised engine);
W2 / F-1 session tests write under the canonical key; `gui-smoke`'s scratchpad script on the supervised
engine.

## Real checks

| Check | Result |
|---|---|
| QA7-502 before the fix (TUI pty, `IDEIL_ENGINE=embedded`, preflight `PreflightMathlib.lean`, `ps -o rss=`) | idle 826 MB → 2127, 3500, 4869, 6268 MB; Ctrl-R at 1.19 s → 8233, 9892, 11536, 13085 MB at 2.28 s; my guard killed the app |
| QA7-502 after | `✗ #eval is not available with the embedded engine (use the default supervised engine); #check/#print/#reduce work`; 826 → 827 MB over 6 s, `embedded ✓` |
| QA7-503, real input | `dist/IDEIL.app` (shot clock, `/tmp/fv` config), a.lean + b.lean, View ▸ Split Editor Right, click in G2, Quartz other-mouse button 2 on G1's `b.lean`: closed, G1 focused (shots `/tmp/fv/s1/0014.png`, `0023.png`); app quit by IDEIL ▸ Quit IDEIL, no process left |
| QA7-504 | `bash scripts/mac-menu-check.sh`: `sidebar: SKIP (menu click ok, but no window shot: /tmp/ideil-menu-shots/sidebar-before.png, /tmp/ideil-menu-shots/sidebar-after.png missing or empty; grant Screen Recording to prove the change)`, `save: PASS`, `quit: PASS`, `mac-menu-check: PASS` |

## Acceptance

On `977bd87` (the docs commit changes no code):

| Check | Tail |
|---|---|
| `IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib bash scripts/qa.sh` | `QA PASS (full, 479s): build=ok unit-build=ok unit=ok gui-test-build=ok gui-test=ok gui-test-home=ok purity=ok engine-unit-build=ok engine-unit=ok abbrev-sync=ok pty=ok` |
| `lake build --wfail` / test targets | `Build completed successfully (368 jobs)`; 257 / 440 / 356 jobs |
| `ideil-test` / `ideil-gui-test` / `ideil-engine-test` | `unit: 1073 passed, 0 failed` / `gui stub: 1762 passed, 0 failed` / `engine-unit: 303 passed, 0 failed` |
| `purity-check.sh` | `purity-check: PASS` |
| home-leak-check ×3 | `nothing written under HOME by …` (exit 0) for each |
| pty (in qa.sh) | `Ran 208 tests in 428.796s` `OK (skipped=3)` |
| `bash tests/engine/run.sh` | `engine tests: 289 passed, 0 failed` |
| `bash scripts/gui-smoke.sh` | `gui-smoke: PASS (exit 0; window shots …)` (scratchpad_result: `› #eval 2 + 2`, `✓ 4`, `supervised ✓`) |
| `bash scripts/gui-regress.sh` | `idle-cpu: ideil-gui used 20 ms of CPU in 10 s idle (0 %)`, `idle-cpu: PASS`, `gui-regress: PASS` (re-run after the session restart) |
| `bash scripts/bundle-app.sh --test` (re-run after the restart) | `worker: PASS (ideil-engine --engine supervised from …/dist/IDEIL.app/Contents/MacOS)`, `bundle-app: OK /Users/eric/Github/IDEIL/dist/IDEIL.app` |
| `bash scripts/mac-menu-check.sh` (re-run after the restart) | `menus: PASS (…)`, `frontmost: PASS`, `sidebar: SKIP (…)`, `save: PASS`, `quit: PASS`, `mac-menu-check: PASS` |

## Open

QA7-503's original miss is unexplained (a cell on the strip's first column is the sidebar border's;
or the press and release fell between two input polls). QA7-505: the kernel / check label lengths still
take part in the slot; the plain terminal bar keeps its pre-FV rule. A pre-FV session saved under a
non-canonical spelling is not found any more (not migrated, by the brief).
