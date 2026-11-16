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
| test isolation fixes | `LeanTests/SplitEditor.lean`, `LeanTests/Engine.lean` (fixed temp paths), `tests/pty/test_crash.py` (respawn test at a 1 s watchdog poll) |
| docs | `docs/QA-GUI.md`, `docs/PLAN-6.md`, `docs/PURITY.md` rows, `docs/FEATURES.md` row, `manual/Manual/Guide/Environment.lean`, `manual/Manual/NonLean.lean` (generated) |

## Classification (decision file has the reasons)
- **Lock-free**: everything scripted — gui-smoke (45 flows + 10 t1b flows), gui-regress (6 checks + golden),
  golden.sh, v3-shots.sh, gui-drive.sh; qa.sh stages; pty; engine; docs-build; bundle assembly; mathlib-check
  (own lock `/tmp/ideil-mathlib.lock`: shared project); mac-smoke's environment / TUI steps.
- **GUI lock** (`scripts/gui-lock.sh run`): mac-menu-check, lights-check, a3_firstclick, a4_live, mac_tap,
  mac_qa6_a04_a08, idle_cpu, bundle-app --test's two launches, every mac-drive.sh stretch, `GUI_FOREGROUND=1` runs.

## Equivalence (old serial run on main `0ba0aff` vs new)
| suite | result |
|---|---|
| pty | 225 of 225 per-test outcomes identical (`Ran 225 tests`, `OK`) |
| engine | `301 passed, 0 failed` both |
| gui-smoke | same 179 shot names; 28 byte-identical, 170 of 176 differ only where two new runs also differ (random temp names), 6 show unasserted async state; t1b expect counts identical in every run |
| gui-regress probes | identical numbers (qa6_a12 1300→2, infoview 6953→0, the eight v2 colour shares) |
| goldens | new 0 px × 9 in every run; old foreground run 2 FAIL (split-button hover pill) |
| deliberate breakage | a3_find expect, golden mutation, scenario 02, axiom.diags.expected: each named with its log, exit 1 |

## Timings (M2 Ultra; other agents running throughout)
| | old | new |
|---|---|---|
| qa.sh (full, with pty) | 676 s | 273 s (trial); as accept's qa part (no pty, no docs) 115 s |
| pty | 520 s | 119–129 s |
| engine | 338 s | 120–196 s |
| gui-smoke | 741 s | 68 s alone, 155 s inside accept |
| gui-regress | 206 s | 70–76 s |
| full acceptance | ≈ 45–60 min + lock queue | accept.sh alone: 324 s of work (phase 2 196 s, tail 112 s under the lock) + lock wait |
| three worktrees at once | — | phase 2 812–818 s each (3 × 196 = 588 s back to back); whole runs 1084 / 1200 / 1449 s incl. 151 / 251 / 508 s lock wait |

CPU: old suites 0.5–0.9 cores on average; accept alone ~65 % of 24 cores busy in phase 2; three at once 80 %.

## Recommended settings
`IDEIL_TEST_SLOTS` is machine-wide (default 12 = cores / 2), so it is the same number for 1, 3 or 6 agents: the
slots split the machine between them. `IDEIL_TEST_JOBS` (per suite, default 8): 8 with 1 agent; leave 8 with 3
or 6 (a suite only ever runs as many jobs as it gets slots). Open: three agents at once took 1.4× the
back-to-back time (812 s vs 588 s; 44 % system CPU): slots = 8 may give more throughput under contention; not
measured.

## Interference and isolation (found and fixed)
- three-worktree run: two `mac-menu-check` failures — it pinned "the newest ideil-gui", another worktree's
  background instance; now it pins the launchd-parented process of its own bundle, and `mac-drive.sh`'s default
  pid skips background instances (`ps -E`). Rerun under the lock: menu-check PASS (5 of 5 steps).
- frontmost evidence redone with `lsappinfo front` (the first watcher's NSWorkspace value is stale in JXA): background
  runs never took the front, also not from a frontmost test app (351 of 351 samples).
- test binaries: two fixed temp paths (C4, Engine) and a fixed-port race with an inverted check (B7) fixed; three
  copies running `ideil-test`, `ideil-gui-test`, `ideil-engine-test` and the pty suite all at once: 1076/0, 2958/0,
  349/0 in each copy, pty OK in each.
- `test_crash.py`: the respawn test at a 1 s watchdog poll with derived limits (4.6 s of 12 s; was 14.5 s of 15),
  `check_signal` waits on a condition, the eval-guard's `lean` no longer waits for elan's network lookup; the file
  runs as a serial post-pass after the pty shards (34 s).

## Flakes seen under load (each passed when run once more alone, and each was reported as such)
`test_fa…big_paste_is_fast` (4 s limit), `FA_QA6-A06_check_badge_tab_switch` (all three copies in the concurrency
proof: back on a.lean the badge shows `check: -` instead of the cached `con-leche ✓` — a state difference under
load, not slowness; open for a fix package), `test_b8…viewer_jump_back`, `t1b_noper` (graph page within 20 s), the
engine watchdog lane (the stuck rule needs ≥ 80 % of a core), lights-check's AXPress full screen (window index).

## Open
- slots: three agents at once ran 1.4× slower than back to back; try `IDEIL_TEST_SLOTS=8` under contention.
- the stuck-worker rule never fires on a saturated machine (product, not changed).
- the GUI lock queue is still long while other worktrees run the old serial suites under it (this package's final
  run waited for older holders); it shrinks as packages merge main.
- `v6_pages` tooltip: 0 of 12 background failures; the foreground cause (real pointer events) not established.
- extra worktrees `IDEIL-wt-x3-base` (main `0ba0aff`, the old-way runs) and `IDEIL-wt-x3-c1..c3` (concurrency
  runs; their `.lake/accept/` logs are cited) can be removed.

## Final acceptance (2026-11-11 21:47–22:18, `9680e28` = main `75e2c8b` merged + X3; later commits are docs only)
`bash scripts/accept.sh`: **ACCEPT PASS (13 checks)**, no retry needed — build, qa (`QA PASS (full, 81s)`), pty
(`Ran 225 tests`, `OK`, 138 s), engine (`301 passed, 0 failed`, 176 s), docs-bundle, gui-smoke (190 s), gui-regress
(goldens PASS, 72 s), mac-free, bundle-test, menu-check, mac-locked, idle-cpu, crashdump (0 new dumps). Wall 1855 s, of
which 1500 s waiting for the GUI lock behind another package's serial mac-smoke; work ≈ 6 min; lock held 111 s.
Logs: `.lake/accept/20261111-214657/`.
