# WP2-F1a: embedded engine RSS growth in the soak (QA5-17)

## Measurements (macOS arm64, Lean 4.35.0, build of this branch)

**Soak, before the fix.** `node tests/harness/monkey.mjs --seconds 300 --seed 7 --file <copy of
tests/fixtures/lakeproj without .lake>/Lakeproj/B.lean`. RSS every 30 s, in MB:
57, 559, 560, 1371, 1374, 1376, 1377, 1382, 1388, 1794 (1796 at 300 s). This is the same
step pattern as QA round 3's 20-minute run (57 → 2983 MB). `vmmap -summary` at 1.4 GB showed
1.1 GB in `DefaultMallocZone` (10 262 allocations, 1 % fragmentation): the memory is held by
Lean, it is not malloc fragmentation. The process had 5 threads.

**Cause, isolated with the harness.** Open `B.lean` (its `import Lakeproj.A` fails because
the copy has no `.lake`), then alternately comment out and restore the import line (`--` at
line 1, then Del Del), waiting for `embedded ✓` each time:

| step | RSS |
|---|---|
| open (failing import) | 132 MB |
| header edit 1 (no imports: `Init`) | 552 MB |
| header edit 2 | 925 MB |
| header edit 3 | 1336 MB |
| header edit 4 | 1710 MB |
| header edit 5 | 2121 MB |
| header edit 6 | 2494 MB |
| 4 body edits after that | 2494 MB (no change) |

Each header change adds about 0.4 GB (one `Init` import), and the memory never comes back.
Edits below the header add nothing. The monkey types random text at random positions, so it
changes the `import` line now and then, and each change is a step in the RSS curve. Round 2's
soak ran on `big5k.lean`, which has no `import` line to damage. That is why it stayed at 199 MB.

Why: `Language.Lean.process` re-imports from scratch when the header changes. Imported
environments (the `.olean` data and the structures built from it) are never freed while the
process lives. The Lean language server avoids this by restarting the file worker process on
every header change. The embedded engine cannot do that, because it runs in the editor's own
process. The same applies to every fresh processor: a tab switch to another file
(`switchOp` → `openDoc`), Ctrl-R (restart), and a project build that reopens the document all
import again.

## What
* `Ideil.Engine.Embedded.importCount` counts header imports in this process (incremented in
  `setupImports`).
* `IDEIL_EMBEDDED_MAX_IMPORTS` (default **4**, `0` = no limit). Past it, `EngineBridge.poll`
  moves the current tab to the external engine (the existing tab-switch path: `switchWanted`
  with a message). `guardEngine` sends every tab opened later to the external engine too, with the
  message `Imports loaded N times (memory is not freed): using the external engine
  (IDEIL_EMBEDDED_MAX_IMPORTS)`. The external engine's `lean --worker` restarts on header
  changes, so it frees that memory.

The same experiment after the fix: 132 → 552 → 925 → 1336 → 1710 MB (the 5th import; the
switch happens), then 1710 MB through 4 more header edits and 4 body edits (`external ✓`). The
5-minute monkey soak after the fix gives the same curve as before: 57, 558, 559, 1371, 1373, 1376,
1378, 1384, 1389, 1796, 1798 MB. That run imports only about 4 times in 5 minutes, so it does not
reach the cap (the switch comes after import 5). In the 20-minute run the cap would hold RSS
near 2.1 GB, where it reached 3 GB before. A lower default (2-3) would hold it lower, but tab
switches would then reach the cap sooner. That trade-off is still open.

## Why not something smaller or better
* The memory already taken cannot be returned without restarting the process. A cap stops the
  growth. It cannot undo it.
* An RSS threshold would depend on the project: one Mathlib import is about 3 GB, `Init` is
  0.4 GB. A count is predictable and can be explained in one message line.
* Reusing a cached environment for an import list seen before would need changes inside
  `Language.Lean.process`'s header step (toolchain code), so it is out of scope here.

## Suspects checked and cleared
* Snapshot generations held by `Inflight`, the reporter task or `lastRun`: body edits do not
  grow RSS (above), so old snapshot trees are freed.
* `semTokens`, hover, definition and the kernel check: they did not show up in the body-edit
  runs either. During the soak the check is never asked for, because the monkey does not save.

## Consequences / open
* With 4 or more tab switches between embedded files in one session, later tabs use the
  external engine (no lean4lean route, no on-save check), and the message line says so. Raise
  `IDEIL_EMBEDDED_MAX_IMPORTS` to trade memory for features.
* The real fix (an import cache keyed by the import list, or running the embedded elaborator
  in a child process) is open work.
* No automated test yet. The two harness experiments above are the regression check.
