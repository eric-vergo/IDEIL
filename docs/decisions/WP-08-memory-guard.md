# WP-08: memory guard for the embedded engine (QA1-02)

## Measurements (macOS, Apple Silicon, 24 GB, Lean 4.35.0, this branch)
Files generated like the QA repro (every 5th line `theorem tN : N + 1 = N+1 := rfl`, the
others `def dN : Nat := N`), opened with `IDEIL_ENGINE=embedded IDEIL_EMBEDDED_MAX_LINES=0`.
We sampled the RSS of the `ideil` process every second until the label showed `embedded ✓`
(script: a `harness_py.App` loop calling `proc_rss`).

| Declarations | Time to idle | Peak RSS |
|---|---|---|
| 5,000 | 4.1 s | 0.98 GB |
| 10,000 | 5.1 s | 2.0 GB |
| 50,000 (QA round 1, Linux) | OOM-killed at ~100 s | 12.6 GB and growing |

The growth is linear, at about **200 KB per declaration**, and it is all held by the snapshot
tree. Each command snapshot keeps its info tree, message log and command state for
incrementality and goal lookup. This is the same code as the language server: QA measured the
same growth in `lean --worker` (12.8 GB). Plain `lean` needs 3.0 GB for 50k (about 60 KB per
declaration) because it drops each command's state. No edits were involved, so this is not a
leak of old versions. Making the snapshots smaller means changing toolchain internals, which is
out of scope.

## What
`Main.guardEngine`: when the effective engine is `embedded` and the file has more than
`IDEIL_EMBEDDED_MAX_LINES` lines (default **10,000**, about 2 GB; `0` disables), IDEIL opens
it with the external engine and says so on the message line
(`N lines > IDEIL_EMBEDDED_MAX_LINES=10000: using the external engine`).

## Why this and not an RSS threshold
* A line count is known before anything is allocated. An RSS watchdog would have to stop an
  in-process elaboration that cannot be cancelled reliably (see WP-08-eval-guard.md), and the
  memory would not come back anyway.
* The external engine does not make a 50k file fit. But when its worker is OOM-killed, the
  editor survives. The crash is now reported (`external ✗`, `Lean worker crashed`, QA1-05), and
  the buffer is safe. That meets the acceptance criterion "the editor must survive".
* The task suggested a default of 20,000. We chose 10,000 because 20k would be about 4 GB in the
  editor's own process, which is too much to risk the user's unsaved work on.

## Consequences
* Files over 10k lines get no lean4lean route and no on-save con-leche check
  (`check: n/a (external)`).
* The check runs once at open. A file that grows past the limit while it is edited stays
  embedded.
* A 50k-declaration file still uses about 13 GB, now inside `lean --worker`. A real fix (snapshot
  pruning, or `lean` batch mode for huge files) is open work.
* Test: `tests/pty/test_crash.py::test_line_guard_uses_external`.
