# WP6-X1 status: test-run crash dumps (round 6) — done (finished by package T0+X1, 2026-11-11)

Branch `wt-x1` (worktree `/Users/eric/Github/IDEIL-wt-x1`), cut from `689695e`. Decision:
`docs/decisions/WP6-X1-crash-dumps.md` (mechanism, root cause, evidence).

## Established
- Mechanism: VS Code's Crashpad sets the task's EXC_CRASH|EXC_RESOURCE exception ports; inherited across
  fork/exec by every test child. Resetting them to MACH_PORT_NULL (scripts/crashpad_off.py) stops the
  dumps; ReportCrash still writes its small `.ips`.
- Root cause: `tests/fixtures/faults/deep_recursion.lean` aborts lean / ideil / ideil-engine (Lean 4.35
  interpreter's uncaught "deep recursion" throwable → abort); those dumps are 2 GiB each.
- Real users: no abort in normal operation (close / change / exit / EOF / kills); no product fix needed.

## Acceptance so far
| run | result |
|---|---|
| `scripts/crashdump-check.sh selftest` | 6 passed, 0 failed |
| `scripts/crashdump-check.sh run tests/engine/run.sh` | 300 passed, 0 failed; 0 new dumps |
| `scripts/crashdump-check.sh run python3 -m unittest discover -s tests/pty -p test_crash.py` | 11 OK; 0 new dumps |
| brand-check, purity-check, feature-coverage | PASS |

## Final acceptance (2026-11-11 11:38–12:40, package T0+X1, Opus)
Tree: `wt-x1` after `git merge` of main `2536560` (`e6a2cd6`, merged without conflicts) + T0's display change
(`cf581f0`, `docs/status/WP6-T0.md`). 1x display (2560 x 1440). Crash dumps counted by
`scripts/crashdump-check.sh` around each run, and by a file list of `~/Library/Application Support/Code/Crashpad`
before (11:01: 170 `.dmp`) and after (12:37: the same 170 names).

| run | result | new dumps |
|---|---|---|
| `IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib scripts/qa.sh` (full, 694 s) | **QA FAIL on `theme-sync` only**: build, unit, gui-test, gui-test-home, purity, brand-selftest, brand, crashdump-selftest, engine-unit, abbrev-sync, menu-check-guard, feature-coverage, pty (Ran 225, OK, skipped=3), docs (12 pages) ok; **`crashdump=ok`**. `theme-sync`: the installed VS Code is now 1.146.0 and the generator cannot read it (`ValueError: unknown variable nt.white`; WP6-T0 "Open"), not related to X1 | 0 |
| `scripts/crashdump-check.sh run tests/engine/run.sh` (355 s) | 300 passed, 0 failed (`mathlib --def` SKIP: no `IDEIL_MATHLIB_DIR`, as in X1's run) | 0 |
| `scripts/crashdump-check.sh run scripts/gui-smoke.sh` (GUI lock, 717 s) | PASS | 0 |
| `gui-regress.sh` (164 s) | PASS; goldens 9 / 9 at 0 px (2x offscreen frame, WP6-T0) | 0 |
| `bundle-app.sh --test` (47 s) | OK (worker PASS) | 0 |
| `mac-menu-check.sh` | first two runs FAIL (menus, frontmost, sidebar: the menu bar was not there 4 s after `open`; save and quit passed); fixed in the script (wait for the menu bar, up to 20 s more): **PASS**, menu bar after 7.5 s | 0, 0, 0 |
| `mac-smoke.sh` (878 s) | **MAC SMOKE PASS** (environment, build, TUI, native-test 20/20, rt-test IDENTICAL, gui-smoke, bundle, lights-check, worker in the bundle, mathlib-check) | 0 |
| `tests/gui/t1b.sh … noper` alone | PASS (`t1b_web_noper`: 20 expects incl. verso's `[data-verso-theme-toggle]`) | 0 |

No crash-dump file was created by any of these runs. Not created by these runs either, but new in
`~/Library/Logs/DiagnosticReports` today: `chrome_crashpad_handler-2026-11-11-1055262.ips`, `…-110558.ips`
(VS Code's own handler; the first is from before this package started).

## Dump files created by X1's experiments (for the overseer to clear with the owner)
All ~110 KB, Python `os.abort()` controls:
- `~/Library/Application Support/Code/Crashpad/completed/d1666c04-bc81-409f-9f5a-5ad9eabbd1f0.dmp`
- `~/Library/Application Support/Code/Crashpad/completed/527e6651-707c-4453-a15b-dae41a0cfe8a.dmp`
- `~/Library/Application Support/Code/Crashpad/completed/258b8280-d85f-49d7-9215-ef0cfc13a51b.dmp`
- `~/Library/Application Support/Code/Crashpad/pending/31e7ae89-05ba-4309-b32f-4c677eeb7890.dmp`
Not X1's (F-1's unprotected run in IDEIL-wt-f1, 07:29-07:36): `pending/1d6d820e-…` (2 GiB, ideil deep.lean),
`new/2be6c42e-…` (ideil-engine), `new/12a81c2c-…`, `new/31d1e9d6-…`, `new/1b56d52b-…` (lean deep.lean).

## Open
- For the owner: should the product detach its own workers (a TUI run inside VS Code's terminal inherits
  Crashpad)? Not done; it would need product C.
