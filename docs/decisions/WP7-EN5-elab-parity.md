# WP7-EN5: elaboration parity with plain `lean`

Status: accepted (round 7, package EN5); the 1.1x target is not reached, see the last section. Finding SCALE-PNT-1 of `docs/research/round7/SCALE-PNT.md`.

Machine: M2 Ultra (`Mac14,14`), 24 cores (16 performance, 8 efficiency), 64 GB, shared with four
other agents' suites throughout; the one-minute load average is printed beside every timing. Test
project: an APFS copy of `/tmp/pnt7` (PrimeNumberTheoremAnd at `938912b`, toolchain 4.35.0).
Measurement script: `scripts/elab-parity.sh` (interleaved runs under the machine-wide timing lock).

## The yardstick (owner's decision 55)

The 1.1x target is measured against `lean` run as the language server runs it, which is what VS
Code does, not against plain command-line `lean`. `scripts/elab-parity.sh` therefore takes `lake
env lean -Dinternal.cmdlineSnapshots=false -DElab.inServer=true`, with the project's own options
(`setup-file`'s `options`, which the server and, since EN7, the engine elaborate with), as the
baseline of its ratios and of `--gate`, and reports plain `lean` as a second column
(`docs/decisions/WP7-EN7-worker-memory.md`). The tables below were taken before that change, against
plain `lean` without the project's options; the `lean-srv` row of the first table is the
server-mode figure.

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

### The parts of the gap on `Wiener.lean`

Each row is a median of interleaved, locked runs on the same copy (`/usr/bin/time -l`, the engine's
figures include its worker and its Lake runs). `lean-srv` is `lake env lean
-Dinternal.cmdlineSnapshots=false -DElab.inServer=true`: the command line with the two options the
language server (and so VS Code) elaborates with.

| Run (Wiener, 4,391 lines) | wall | user | sys | RSS |
|---|---|---|---|---|
| `lake env lean` | 8.69 s | 33.8 s | 5.5 s | 2.30 GB |
| `lean -Dinternal.cmdlineSnapshots=false` | 10.16 s | 37.1 s | 7.7 s | 2.90 GB |
| `lean -DElab.inServer=true` | 9.59 s | 34.9 s | 6.1 s | 2.48 GB |
| `lean-srv` (both) | 10.46 s | 37.1 s | 8.7 s | 3.09 GB |
| engine before (`Elab.async` off) | 30.39 s | 33.0 s (user + sys) | 5.4 s | 3.07 GB |
| engine after | 11.80 s | 39.4 s | 13.7 s | 3.09 GB |

(three runs each for the `lean` variants, `/tmp/en5-modes-wiener.txt`, load 8-10; five pairs for
the engine, `scripts/elab-parity.sh`, load 5.6-6.9.)

1. **`Elab.async` off: 2.6x of the 3.5x.** The synchronous engine used less CPU than `lean`
   (33 s against 39 s) and took 3.5x as long: one thread for everything. With it on, the worker
   uses as much CPU as `lean-srv` (45 s user + sys in the worker alone, sampled with `ps` at the end
   of a run; the CLI parent 0.1 s).
2. **The language server's own options: about 1.2x.** `internal.cmdlineSnapshots` (on for `lean`
   only) drops the per-tactic snapshots that make an edit inside a proof re-elaborate from that
   tactic, keeps no syntax or parser state per command (so the next version cannot reuse it), and
   discards each command's full state after it; `Elab.inServer` makes the elaborator log
   `goalsAccomplished` per theorem (the "proof complete" marks of the declaration status) and
   import with the server's rules. Together +1.8 s wall, +3.2 s sys (more retained objects freed
   from other threads: `lean_del_core_other` and `__psynch_mutexwait` are the hottest frames in both
   `lean` and the worker, `sample` of `ZetaAppendix`), +0.8 GB. IDEiL needs both: the snapshots for
   incremental re-elaboration, goals and hover; `goalsAccomplished` for the declaration status.
3. **The Lake lookup: about +0.9 s per worker start.** The engine asks Lake for the file's search
   path with `lake --no-build setup-file` (1.9 s wall, 1.4 s user, 2.6 s sys on this project) and
   `lake env printenv LEAN_SRC_PATH` (1.0 s); `lake env lean` pays one `lake env` (1.0 s). The two
   ran one after the other (2.9 s); they now run side by side (1.9 s).
4. **Nothing else measurable.** Worker start (`ideil-engine --version`: 20 ms, 3,000 page
   reclaims), the reporter, the 50 ms status poller and the pipe (the CLI parent used 0.08 s of CPU
   for a whole run) are below the noise. The import of the header takes as long in the worker as in
   `lean -Dprofiler=true` (2.2-2.4 s against 1.7-2.5 s on `ZetaConj`, load above 20).

Thread pool, task priorities, allocation: both start Lean's task manager with its default size
(the executable's generated `main` calls `lean_init_task_manager()`; both peak at 28-31 threads on
`Wiener.lean`), the elaboration tasks are
created by Lean itself with its default priorities in both, and the allocator is the same runtime
(statically linked into `ideil-engine`, `libleanshared` for `lean`). The `.olean` files are mapped,
not read, in both (`vmmap`: 17,019 and 17,025 mapped regions).

## What remains, and why it is not removed here

What is left over `lean` is the language server's way of elaborating (item 2) and one Lake run
(item 3). Neither can go without a decision the owner makes (asked in the hand-back, not decided
here):

- **Server-mode snapshots** are what makes typing inside a proof re-elaborate from the edited
  tactic and what keeps goals and hover available; `lean` throws them away because it never
  answers a request. VS Code's Lean server pays the same price, so against VS Code the engine is
  at parity on elaboration itself; against `lean` it cannot be without giving up incremental
  re-elaboration (an edit anywhere would re-elaborate the file from its first command).
- **`Elab.inServer`** (about +0.9 s on `Wiener.lean`, three runs, `lean -DElab.inServer=true`
  against `lean`): IDEiL could drop it and decide "proof complete" itself from the diagnostics and
  `sorry` markers of each declaration (what Lean's own task checks), at the cost of `#eval` and
  initializer rules in `module` files that differ from the server's. A behaviour change in two
  places; not made.
- **The Lake lookup** (+0.9 s per worker start): `setup-file` is the call that tells "imports not
  built" from "built" and lists the project's precompiled libraries. Faster alternatives: a lookup
  cache on disk (keyed by the lakefile and manifest stamps, as the in-process cache already is), so
  only a project's first worker pays it; or `lake env printenv LEAN_PATH` first (1.0 s) with
  `setup-file` in the background for the warning and the libraries. Both live in
  `Ideil/Project/Setup.lean`, which this package does not own.

`IDEIL_ELAB_ASYNC=0` keeps the single-threaded order for anyone who needs it; no test needs it today.

## Campaign 1 (2026-11-12, before the power cut; raw files lost with `/tmp`)

Medians of five interleaved pairs per file, `scripts/elab-parity.sh`; "before" is `ae46c73d`
(`Elab.async` off, sequential Lake runs), "after" this branch at `750cb7b2`. The load was high and
uneven (one-minute average in brackets); the pair ratio is the median of lean k / engine k.

| File | lean | engine before | ratio | lean | engine after | ratio (pairs) | load after |
|---|---|---|---|---|---|---|---|
| Wiener | 8.70 s | 30.39 s | 3.49 | 9.44 s | 11.80 s | 1.25 (1.25) | 5.6-6.9 |
| ZetaAppendix | 18.95 s | 61.66 s | 3.25 | 32.88 s | 49.82 s | 1.52 (1.15) | 25-35 |
| Erdos392 | 19.28 s | 50.24 s | 2.61 | 20.38 s | 27.02 s | 1.33 (1.09) | 17-30 |

Diagnostics: the same positions as `lean` in every run (ZetaAppendix 16 errors). Worker RSS after:
Wiener 3.09 GB (lean 2.30), ZetaAppendix 4.00 GB (lean 2.87), Erdos392 4.58 GB (lean 4.10).

## Campaign 2 (2026-11-12, after the reboot; raw runs in `docs/research/round7/en5/`)

Same method; "before" `ae46c73d`, "after" this branch at `3f8877e4` (main `bfbf3a99` merged). Load
range over the ten runs of each file in the last column.

| File | lean | engine before | ratio (pairs) | lean | engine after | ratio (pairs) | user + sys after | load |
|---|---|---|---|---|---|---|---|---|
| Wiener | 9.46 s | 28.27 s | 2.99 (2.94) | 9.85 s | 12.31 s | 1.25 (1.10) | 1.17 | 3.2-8.9 |
| ZetaAppendix | 18.44 s | 58.16 s | 3.15 (3.22) | 21.49 s | 21.31 s | 0.99 (0.98) | 0.91 | 2.5-9.3 |
| Erdos392 | 22.13 s | 49.94 s | 2.26 (2.24) | 21.84 s | 26.95 s | 1.23 (1.23) | 1.17 | 8.5-20.9 |

Diagnostics at the same positions as `lean` in every run (ZetaAppendix 16 errors, the others
none). Peak RSS after: Wiener 3.09 GB (lean 2.30), ZetaAppendix 4.01 GB (2.86), Erdos392 4.58 GB
(4.10): EN7's subject. `lean`'s own system time on ZetaAppendix varied from 51 s to 97 s between the
two campaigns at similar load, so the 0.99 there is partly a slow `lean`; campaign 1's pair ratio
(1.15) is the more cautious reading.

Smaller reference files: `ZetaConj.lean` (74 lines) after 4.23 s against `lean` 2.99 s, ratio 1.41
(pairs 1.46, load 7.7-13.2); SCALE-PNT measured 1.77 before. The rest of a small file's gap is the
fixed cost of a worker start: the Lake lookup (+0.9 s) and the server-mode import
(`Elab.inServer`). `StripBounds.lean`, `CH2_part1.lean` and the Rokicki files (`/tmp/rok5`) were not
re-measured after the power cut: the machine ran at a load of 60-90 on 24 cores from then on (a
3-second file took 100-145 s), so the end-of-round batch measures them on a quiet machine with
`scripts/elab-parity.sh`.

## Acceptance against the package's targets

| Target | Result |
|---|---|
| Wiener, Erdos392, ZetaAppendix within 1.1x of `lean` | not met: 1.25 / 1.23 / 0.99-1.15 (pair ratios 1.10 / 1.23 / 0.98-1.15) |
| ZetaConj, StripBounds, CH2_part1 within 1.2x | ZetaConj not met (1.41); the other two not re-measured |
| user + sys within 1.3x on ZetaAppendix | met (0.91 in campaign 2; 1.52 in campaign 1 at load 25-35) |
| the same diagnostics at the same positions | met on every file and run (ZetaAppendix 16 errors) |
| engine and stub suites green | met (engine suite 308/308 three times; unit, stub, pty in `qa.sh`) |

What would close the rest is listed under "What remains"; each needs the owner's decision.
