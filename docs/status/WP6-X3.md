# WP6-X3 status: the acceptance suites run in parallel (round 6) — done

Branch `wt-x3` (worktree `/Users/eric/Github/IDEIL-wt-x3`), cut from main `0ba0aff`; main merged twice (C1 + D3a at
`8603de1`, F-2 at `4e40c3a`). Decision: `docs/decisions/WP6-X3-parallel-tests.md` (classification, the background
instance, isolation, runners, slots, timings, findings). From now on agents run **`bash scripts/accept.sh`**
(`docs/QA-GUI.md` "Reading accept.sh"; `docs/PLAN-6.md` "Common acceptance").

## What changed
| piece | where |
|---|---|
| background GUI instance (`IDEIL_GUI_BACKGROUND=1`): never active, windows off-screen, private pasteboard, no App Nap | `c/ideil_gui_bg.m`, `c/ideil_gui_menu.m`, `lakefile.lean` |
| job runner with machine-wide slots (`IDEIL_TEST_JOBS`, `IDEIL_TEST_SLOTS`) | `scripts/par.py` |
| gui-smoke (45 flows + 10 t1b flows), gui-regress (7 flows), golden's runs at once; `--serial`, `--foreground`, `--flow`, `--list` | `scripts/gui-smoke.sh`, `scripts/gui-regress.sh`, `tests/gui/golden.sh` |
| pty suite in shards, same verbose / `Ran` / `OK` lines, retry alone | `tests/pty/run_par.py` |
| engine suite in 33 lanes (13 fixtures, 7 feature modes, 13 sections) + `post`; `--serial` | `tests/engine/run.sh` |
| qa.sh: builds first, the 16 test stages at once; `--serial`, `--no-pty`, `--no-docs` | `scripts/qa.sh` |
| GUI lock tool (owner record, stale detection, bounded wait, re-entrant; same directory) | `scripts/gui-lock.sh` |
| result stamps on the working tree's content; mac-smoke reuses gui-smoke / bundle test | `scripts/tree-stamp.sh`, `scripts/mac-smoke.sh` (`--part free|locked`), `scripts/bundle-app.sh` (`--test-only`; launches under the lock) |
| one entry point | `scripts/accept.sh` |
| per-checkout default output dirs; v3-shots watchdog fix | `gui-drive.sh`, `v3-shots.sh`, `golden.sh`, `gui-session-check.sh` |
| test isolation fixes | `LeanTests/C4Split.lean`, `LeanTests/Engine.lean` (fixed temp paths), `tests/pty/test_crash.py` (respawn test at a 1 s watchdog poll) |
| docs | `docs/QA-GUI.md`, `docs/PLAN-6.md`, `docs/PURITY.md` rows, `docs/FEATURES.md` row, `manual/Manual/Guide/Environment.lean`, `manual/Manual/NonLean.lean` (generated) |

RESULTS_PLACEHOLDER
