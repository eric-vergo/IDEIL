# WP6-X1 status: test-run crash dumps (round 6) — INTERRUPTED (machine shutdown requested)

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

## Resume here
1. `git merge` main (wt-f1, wt-d2 merged by then; expect small conflicts at the top of `scripts/qa.sh`
   and `scripts/mac-menu-check.sh`: keep both lines).
2. `lake build`; `IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib scripts/qa.sh` (must end with
   `crashdump=ok`); `scripts/crashdump-check.sh run tests/engine/run.sh`; under the GUI lock
   `scripts/crashdump-check.sh run scripts/gui-smoke.sh`. Record the tails here and in the decision table.
3. Night-log line in `docs/NIGHT-LOG-6.md`.
4. Open question for the owner: should the product detach its own workers (TUI run inside VS Code's
   terminal inherits Crashpad)? Not done; would need product C.

## Dump files created by X1's experiments (for the overseer to clear with the owner)
All ~110 KB, Python `os.abort()` controls:
- `~/Library/Application Support/Code/Crashpad/completed/d1666c04-bc81-409f-9f5a-5ad9eabbd1f0.dmp`
- `~/Library/Application Support/Code/Crashpad/completed/527e6651-707c-4453-a15b-dae41a0cfe8a.dmp`
- `~/Library/Application Support/Code/Crashpad/completed/258b8280-d85f-49d7-9215-ef0cfc13a51b.dmp`
- `~/Library/Application Support/Code/Crashpad/pending/31e7ae89-05ba-4309-b32f-4c677eeb7890.dmp`
Not X1's (F-1's unprotected run in IDEIL-wt-f1, 07:29-07:36): `pending/1d6d820e-…` (2 GiB, ideil deep.lean),
`new/2be6c42e-…` (ideil-engine), `new/12a81c2c-…`, `new/31d1e9d6-…`, `new/1b56d52b-…` (lean deep.lean).
