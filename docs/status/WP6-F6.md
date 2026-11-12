# WP6-F6 status: the QA-2 findings (QA9-601 … QA9-615, QA9-616) and home isolation

Branch `wt-f6` (worktree `/Users/eric/Github/IDEIL-wt-f6`), cut from main `614f1fb`; main `a5bbc3b`
(F-5) merged at `ef179a9`. Opus, no subagent. Never pushed or merged to main.

## Outcome

Every row fixed, each with a test; QA9-616 is F-5's observation (F1 went to the shell with the
terminal panel focused), reproduced with a scripted run and fixed. The incident of QA9-602 is
closed in the product and in the harness (`docs/decisions/WP6-F6-home-isolation.md`); the
owner's `~/.config/ideil/theme.conf` that QA wrote was neither read, changed nor removed.

| Row | Outcome | Commit | Test |
|---|---|---|---|
| QA9-601 freeze on a bad `lean-toolchain` | **fixed**: the loop reports an exception per event (stderr + status line) and goes on; both mains exit explicitly on any error (no `main` returning onto a waiting listener task); `Ideil.Rt.sysroot` replaces `Lean.findSysroot` (which ran elan's proxy in the project folder and threw); builds, resident builds and Lake lookups refuse a malformed or missing project toolchain with the reason (`Workspace.parseToolchain`, `toolchainProblem?`) | `22440f8` | t1b flows `badtc` (clean error, no build, app goes on) and `guard` (`IDEIL_FAULT=blueprint-throws`: reported, later menu items work, quits by itself); `R6F6Fixes` parser checks |
| QA9-602 real `theme.conf` written | **fixed**: one settings directory (`IDEIL_HOME`, else `IDEIL_CONFIG`'s folder, else `~/.config/ideil`), per-file variables still override; the editor's Save is Save Theme; scratch `HOME` + `CFFIXED_USER_HOME` for every launching script; the home guard in `accept.sh` | `d5b557d`, `b35dff6`, `92cd5ba`, `a7f5f42` | `R6F6Home`; `tests/pty/test_f6.py` (3); `home_guard.py selftest` (qa stage); planted-write proof below |
| QA9-603 loose file offline | **fixed**: IDEiL's own toolchain from elan's directory (no process), the external engine runs its `lean` by path for a loose file, the one lookup is bounded (2 s) and a failure names the missing toolchain | `22440f8`, `82993e8` | `tests/pty/test_f6_offline.py` (embedded, supervised, external with a never-answering fake `lean`/`elan` first on PATH; empty `ELAN_HOME` → message in < 15 s) |
| QA9-604 orphans | **fixed**: `c/ideil_signal.c` + `Ideil.Rt.Signal`: tracked children get SIGTERM (then SIGKILL) at exit and on the signal fallback; the worker no longer blocks on elan; the app's start-up runs no elan lookup outside a project. `kill -9`: no handler runs; the worker and `lean --server` end on end of input, a `lake` build runs to its end | `adcd1af` | `test_f6_signals.py` (quit, TERM, HUP, INT, KILL, slow elan); 40 × `kill -9` of the bundle at 0.1–2 s in a folder without `lean-toolchain`: 0 lookups or workers left |
| QA9-605 refs highlight | **fixed**: rows keep the whole line (the column counts from its start) | `832ef7e` | `R6F6Fixes` (QA's line) |
| QA9-606 gap after `₄` | **fixed**: the UI font's width table measures Greek, sub/superscripts, Lean operators | `f1b355b` | `R6F6Fixes` (QA's rows all measured) |
| QA9-607 goal width | **fixed**: the bridge passes the pane's width; each hypothesis / target printed at that width less its row's lead (`hypWidth`, `targetWidth`), the hover measures the same; a resize asks again | `bb1393a` | `LeanTests/Engine.lean` goalWidthTests (40 and 60 columns; fails on the old code) |
| QA9-608 settings on a signal | **fixed**: SIGTERM / SIGHUP / SIGINT → orderly quit (config, session, recovery copies written; exit 128 + signal); config was already written 2 s after a change | `adcd1af` | `test_f6_signals.py` (TERM, HUP, toggled just before); QA's `qa2_atomic.sh` 30 rounds on the fixed bundle: 0 cut files, 0 `.tmp`, config written on every SIGTERM round (`docs/qa/round7/f6/qa2_atomic_30.txt`) |
| QA9-609 recovery copy stays | **fixed**: Save / Save All remove `<file>.ideil-recover` whoever wrote it | `1d6bfdb` | `test_f6_signals.py` |
| QA9-610 `<Welcome>` file | **fixed by reading** (not reproduced): Overwrite / dialog [Save] could save any active tab; the save handler did not check the tab kind (a diff tab carries its file's path); `Document.save` wrote any path. Now `Document.save` refuses pseudo-names and the handlers save only writable text tabs | `e85e214` | `R6F6Fixes` (isFilePath; `<Welcome>` / `<Color Theme>` write nothing) |
| QA9-611 Ctrl- in mac messages | **fixed**: `KeyMap.keyName` / `keyNames` / `State.keyOf` from the shell's key map (follows F-5's map); mode-local keys through `shellLiteral` | `5e8ba64` | `R6F6Fixes` keyMessageTests; F2Fixes' pin check now follows the map |
| QA9-612 git failure line | **fixed**: `Git.failReason` | `1044d4f` | `R6F6Fixes` (QA's output) |
| QA9-613 `$TMPDIR` files | **fixed**: removed at every exit; stderr log only with `IDEIL_GUI_STDERR=log`; stale ones (exact names, > 1 day, process gone) removed at start | `7cb61e4` | `R6F6Fixes`; t1b flow `tmpfiles` |
| QA9-614 guide gaps | **fixed** (and the settings-directory rule documented) | `260ed6e` | the docs build |
| QA9-615 retry log | **fixed**: `<stage>.first.stderr.log` kept, `ok(retried; first run failed: …)` | `da02a6d` | qa stage `qa-retry-selftest` |
| QA9-616 F1 / Cmd chords in the terminal | **fixed**: the palette joins the pass-through set; a key the macOS menu bar took is a Cmd key | `e4cb6b9` | t1b flow `termkeys` |

Not done: F-5's other observation (F1 did nothing once right after the native Open panel was
closed with Esc) needs real input and was not attempted; no real-input run was made in this
package (all checks are scripted background instances, the pty harness or unit tests).

## Isolation: what is guaranteed

* Product: every per-user file follows the settings directory (table in `Ideil/Project/ConfigDir.lean`);
  `IDEIL_THEME=off` → the editor's Save writes nothing; WebKit's store is non-persistent with
  `IDEIL_CONFIG` or `IDEIL_HOME` set.
* Harness: `HOME` and `CFFIXED_USER_HOME` are `/tmp/ideil-home.<random>` for every launching script
  and the pty / Python QA suites (no off switch); `open -n` launches pass them with `--env`.
  Measured: `HOME` alone does not move `NSHomeDirectory` or the Caches folder; `CFFIXED_USER_HOME`
  does; neither moves NSUserDefaults (cfprefsd writes the real `~/Library/Preferences`).
* Guard: `accept.sh`'s `home-guard` row (only reads; names, sizes, mtimes, SHA-256 of
  `~/.config/ideil` and `~/Library/*/*ideil*`).
* **Planted-write proof**: scratch branch `f6-planted` (one commit on top of `b277a93`, never to be
  merged): `scripts/crashdump-check.sh compare` writes `$IDEIL_GUARD_HOME/.config/ideil/theme.conf`;
  `IDEIL_GUARD_HOME=/tmp/f6-fakehome bash scripts/accept.sh --only none` →
  `| home-guard | FAIL | … home-guard: FAIL (1 change under /tmp/f6-fakehome: /tmp/f6-fakehome/.config/ideil/theme.conf)`,
  `ACCEPT FAIL (1 of 3 checks failed: home-guard )` (`docs/qa/round7/f6/planted_home_guard.log`).
  The worktree was removed; the branch is left for inspection.

## Goldens and digests

`tests/b5/hit-digests.txt` `panel-terminal` regenerated (the terminal tab's hint now names the macOS
app's Toggle Terminal key from the key map; two identical runs before). No golden changed
(`gui-regress` PASS on every run).

## Acceptance (`bash scripts/accept.sh` at `9346b04`, main `a5bbc3b` merged)

| check | result | seconds | summary |
|---|---|---|---|
| build | PASS | 1 | Build completed successfully (574 jobs). Build completed successfully (816 jobs). |
| qa | PASS | 192 | QA PASS (full, 192s): … purity=ok … home-guard-selftest=ok qa-retry-selftest=ok docs-selftest=ok … style=ok doc-check=ok … layer=ok api=ok |
| pty | PASS | 139 | Ran 241 tests in 138.875s OK |
| engine | PASS | 189 | engine tests: 309 passed, 0 failed |
| docs-bundle | PASS | 78 | docs-build: PASS (362 pages, 107M) bundle-app: OK |
| gui-smoke | PASS | 176 | gui-smoke: PASS |
| gui-regress | PASS | 53 | golden: PASS gui-regress: PASS |
| mac-free | PASS | 65 | MAC SMOKE PASS |
| bundle-test | PASS | 34 | document: PASS argv: PASS worker: PASS |
| menu-check | PASS | 11 | mac-menu-check: PASS |
| mac-locked | PASS | 14 | MAC SMOKE PASS |
| idle-cpu | PASS | 51 | 10 ms of CPU in 10 s idle, editor (0 %); 10 ms, web tab in front (0 %) |
| crashdump | PASS | 5 | 0 new crash dumps from this checkout (13 before) |
| home-guard | PASS | 1 | home-guard: PASS (no change to 602 paths: ~/.config/ideil and ~/Library/*/*ideil* under /Users/eric) |

`accept: wall 355 s; GUI lock held 111 s, waited 0 s for it; IDEIL_TEST_JOBS=8` — `ACCEPT PASS (14 checks)`.
Earlier runs on this branch: `ACCEPT FAIL` on the purity gate (a docstring naming
`IO.Process.exit` in `Ideil/Rt/Signal.lean`), docs-coverage (the Rt chapter did not name the two
new modules) and stale API pages; each fixed, then the run above.

Gates on the final tree: `api-coverage.sh --strict` PASS, `style-check` (enforced) PASS,
`ideil-doc-check --enforce` PASS (0 undocumented in 361 modules), `layer-check` PASS (279 modules),
`feature-coverage` PASS, purity PASS. Check names against main `a5bbc3b` (`IDEIL_TEST_NAMES=1`):
`ideil-test` 1073 = 1073 (no new check; the two differing names carry timings / temp paths),
`ideil-gui-test` 3019 → 3052 (+33 F-6 checks, none removed), `ideil-engine-test` 352 → 354 (+2
goal-width checks); pty 228 → 241 (test_f6, test_f6_offline, test_f6_signals); t1b flows + `badtc`,
`guard`, `termkeys`, `tmpfiles`; qa stages + `home-guard-selftest`, `qa-retry-selftest`.

## For the owner

* `~/.config/ideil/theme.conf` (6,153 bytes, 2026-11-12 05:49:57) was written by QA-2's run; keep or
  delete it. The home guard's snapshot lists it, unchanged by every F-6 run.
* Finder launches no longer write a stderr log unless started with `IDEIL_GUI_STDERR=log`.
* F-5's "F1 did nothing after the Open panel was closed with Esc" needs a real-input check.
* The scratch branch `f6-planted` (the planted write) can be deleted.
