# WP6-X1: test-run crash dumps filled the disk

## What happened
2026-11-08..11: `~/Library/Application Support/Code/Crashpad/{new,pending}` grew to 589 GiB (465 dumps of
1-2 GiB) while agents ran the suites from VS Code terminals; the disk filled.

## Mechanism (measured)
- A process under a VS Code terminal has task exception ports `EXC_CRASH|EXC_RESOURCE` (mask `0xc00`) set
  to VS Code's Crashpad handler (behaviour `0x80000003`). A launchd job (`launchctl submit`) has only
  `EXC_RESOURCE|EXC_CORPSE_NOTIFY` (`0x2800`) to the system handler. Task exception ports survive fork and
  exec, so every test child inherits Crashpad.
- Any child that dies with a crashing signal (SIGABRT, SIGSEGV, ...) gets a minidump. Size follows the
  process: a `python3 -c 'os.abort()'` dump is ~110 KB; an `ideil`/`lean` that aborted in the deep-recursion
  fixture (stack of ~1.29 M interpreter frames) is 2 GiB (2147437264 bytes, the cap). SIGTERM/SIGKILL (the
  engines' and `timeout -k`'s kills) and pipe closes produce no dump.

## Root cause of the aborts
The fault fixture `tests/fixtures/faults/deep_recursion.lean` (`#eval deep 100000000`). Lean v4.35.0's IR
interpreter throws `lean::throwable` "deep recursion was detected at 'interpreter'" from
`lean::ir::interpreter::check_system()` in an elaboration task thread; nothing catches it, libc++abi calls
`std::terminate` → `abort()` (known since WP-08, `docs/decisions/WP-08-eval-guard.md`). Evidence:
- all 64 `lean` / `ideil` / `ideil-engine` `.ips` reports in `~/Library/Logs/DiagnosticReports` since Nov 8
  have this one stack (`__cxa_throw` ← `check_system` ← `eval_body` … ← `lean_eval_const` ←
  `elabEvalCoreUnsafe`), lifetimes 2-3 s; parents Python (pty), `ideil`, `lean` (server → worker), launchd
  (orphaned workers);
- reproduced: `lean deep_recursion.lean` and `ideil-engine --engine embedded --diags` exit 134 with that
  message; every other `#eval` fixture exits 0;
- the dumps written during F-1's unprotected `qa.sh` (07:29-07:36) all name `deep.lean` in their strings
  (`ideil` 2 GiB, `ideil-engine`, 3 × `lean`).
Users: the suites that open the fixture are `tests/pty/test_crash.py` (embedded, guard-external and
supervised overflow tests), scenarios `QA1-01` / `QA1-05`, and `tests/engine/run.sh` (supervised overflow).
GUI suites do not open it (F-1's concurrent `gui-smoke` added no dumps). ReportCrash is rate-limited per
executable per day, so `.ips` counts understate the crash rate; Crashpad is not limited.

## Real users
No abort in normal operation: a `lean --server` with a busy interpreted `#eval` (`tests/fixtures/slow.lean`)
given didChange / didClose / shutdown+exit / stdin EOF exits 0/1 with no abort on stderr (the deep fixture
as control does abort); the engines stop workers with SIGTERM/SIGKILL, which never dumps. A user's
`#eval` with runaway recursion aborts the worker (supervised default: "worker exited: stack overflow"),
upstream behaviour, unchanged. Started from Finder / Dock there is no Crashpad, only a ~40 KB `.ips`.
Open: the TUI `ideil` run inside VS Code's terminal would inherit Crashpad for its workers too.
No product change made.

## What was changed (test tooling only)
- `scripts/crashpad_off.py`: `task_set_exception_ports(self, CRASH|RESOURCE|GUARD, MACH_PORT_NULL,
  EXCEPTION_DEFAULT, THREAD_STATE_NONE)` via ctypes, then `exec`; `--status`. Verified: three aborts under
  it → 0 dumps, 3 `.ips`; control without it → 1 dump.
- `scripts/crashpad-off.sh`, sourced first by the test entry scripts: re-execs the script once under the
  helper (`IDEIL_CRASHPAD_OFF=1`; `IDEIL_CRASHPAD_KEEP=1` opts out). `tests/pty/harness_py.py` calls
  `crashpad_off.detach()` itself.
- `scripts/crashdump-check.sh` (snapshot / compare / run / status / selftest): read-only; a new dump fails
  when its strings name this checkout (PWD, executable, `IDEIL_CRASHDUMP_ROOT`); keyed by file name so
  Crashpad's new→pending→completed moves are not new. `qa.sh` stages `crashdump-selftest` and `crashdump`.

## Measured
| suite | before (unprotected) | after |
|---|---|---|
| `qa.sh` pty stage (F-1's run, 2026-11-11 07:29-07:36) | 5 dumps seen (1 × 2 GiB complete, 4 left in `new/`) | full `qa.sh` 2026-11-11 (694 s, pty Ran 225 OK): `crashdump=ok`, 0 new dumps |
| `tests/engine/run.sh` | 1 supervised-worker abort per run (by code) | 300 passed, 0 new dumps |
| `gui-smoke.sh` | 0 (F-1's concurrent run) | PASS, 0 new dumps (also gui-regress, bundle-app --test, mac-menu-check, mac-smoke: 0) |
| `tests/pty/test_crash.py` alone (11 tests, harness_py detach only) | 3-5 aborts per run (by code) | OK, 0 new dumps |
