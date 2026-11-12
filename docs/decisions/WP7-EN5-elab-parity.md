# WP7-EN5: elaboration parity with plain `lean`

Status: accepted (round 7, package EN5). Finding SCALE-PNT-1 of `docs/research/round7/SCALE-PNT.md`.

Machine: M2 Ultra (`Mac14,14`), 24 cores (16 performance, 8 efficiency), 64 GB, shared with four
other agents' suites throughout; the one-minute load average is printed beside every timing. Test
project: an APFS copy of `/tmp/pnt7` (PrimeNumberTheoremAnd at `938912b`, toolchain 4.35.0).
Measurement script: `scripts/elab-parity.sh` (interleaved runs under the machine-wide timing lock).

## What was changed

1. **`Elab.async` is on by default** (`Embedded.elabOpts`), as in Lean's language server and in
   `lean`. `IDEIL_ELAB_ASYNC=0` turns it off (the single-threaded order of WP-02).
2. **The two Lake runs of a file's search path run side by side** (`Project.computeSearchPath`:
   `lake --no-build setup-file` and `lake env printenv LEAN_SRC_PATH`).
3. **One code action, not two, for an unused variable**: with asynchronous elaboration the linter's
   hint (`[apply] _m`) also reaches the toolchain's `Try this` provider; IDEiL keeps its own
   "Prefix unused variable" action and drops the toolchain's identical edit (`sameAsUnusedFix`).
4. `scripts/elab-parity.sh`, the M11 measurement (reference files, medians, spread, user and system
   time, RSS, diagnostic positions, `--gate`).

## Why WP-02 turned it off, and what became of that reason

WP-02 chose `Elab.async := false` "for deterministic snapshot trees and message order". With
asynchronous elaboration a declaration's proof, its kernel check and Lean's silent
`goalsAccomplished` message run as tasks that are logged as extra children of the command's
snapshot (`Core.State.snapshotTasks`), so the reporter's preorder walk meets their messages after
the messages of later commands, and in an order that depends on scheduling. Two things make this
harmless now:

- the engine sorts diagnostics by position (then message) before anyone reads them
  (`sortDiagnostics`, both in `Engine.diagnostics` and when a version is done), so the order the
  walk meets them in is never visible;
- the walk itself waits on every child, so `done` still means "every task of this version
  finished" and the result is the same set of messages every time.

Reproduction and check: the engine suite (308 checks, every fixture in embedded and supervised
mode) ran three times in a row with asynchronous elaboration on: 308 passed each time; ten runs
each of `--diags`, `--decl-status` and `--symbols` on four fixtures gave one output per query
(byte-identical). The one real difference was content, not order: the toolchain's extra
`Try this: _m` code action (item 3 above). Positions follow `lean`: a kernel error is reported on
the declaration (`5:1-5:30` in WP3-E1a's example) as by `lean` and `lean --server`, where the
synchronous engine said `5:9-5:15`; the reference files' diagnostics match `lean`'s exactly (below).

## Where the gap was, and where the rest is

(Measurements: see the tables below.)
