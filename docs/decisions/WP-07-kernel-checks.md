# WP-07: kernel checks, deviations and choices

## Engine hook: `Engine.elabResult`
The `Engine` record gained `elabResult : IO (Option ElabResult)`, with default `pure none`. It holds the header environment and each command's environment, in order. The embedded engine reads it from its snapshot chain (`firstCmdSnap` … `nextCmdSnap?`, `resultSnap.cmdState.env`) once the reporter has finished the version. The external engine keeps the default.

Both checks run on this one hook:
- The verified check uses the final environment.
- The kernel route walks the per-command environments.

Edit to a file outside the listed set: `Ideil/Engine/Types.lean`, because the hook belongs on the engine record.

## External engine: no fallback
The external engine reports `check: n/a (external)` and `kernel: cpp (external)`. I did not add the in-process `Lean.Elab.Frontend.process` fallback, because it would elaborate the file a second time. WP-08/09 can add it behind a flag.

## Export: smaller exporter state
`LeanExport.dumpEnv` starts from `LeanExport.State`'s defaults, which preallocate a 10-million-entry `visitedExprs` map (sized for library-wide exports). That costs about 0.4 s per call. `Verify.dumpConstants` runs the same steps as `dumpEnv`: `initState`, `dumpMetadata`, then `dumpConstant` per name, resetting `noMDataExprs` before each. It starts from small maps instead. For ok.lean the export went from 410–510 ms to 36–45 ms; the output has the same size (39,439 bytes).

The exported names are the stage-2 constants of the final environment, which is everything the file added, auxiliaries included. `dumpConstant` adds their dependency closure, and nothing else is exported.

## Check scheduling
- **Ctrl-S** sets `checkWanted`. The check starts on the first `poll` where the engine is idle, no edit is pending, and no check is running. Waiting for that state means the saved text has actually been sent to the engine.
- **After open**, the first idle transition also schedules one check if the file has no errors.

## Kernel route: per version, per command, in one task
The task asked for a replay "after each command snapshot finishes". I replay after the whole version is elaborated instead. On every idle transition, one background task walks the per-command environments in order. For each command it replays the constants the mirror lacks through `Lean4Lean.Replay.replay`.

- **Why:** it reuses the one hook above, and it avoids racing the reporter.
- **Cost:** about 3 ms per command (see the WP-07 status), so a 300-command file takes under a second.
- **When lean4lean rejects a command:** the error is reported at the command's first line, and the mirror continues from the elaborator's environment after that command, so later commands are still checked.
- **Stale results:** a result whose op epoch is outdated is dropped, and an edit clears the lean4lean diagnostics.
- **Output:** lean4lean's own `println` (slow-declaration notes) is captured with `withIsolatedStreams`, which is thread-local, so it cannot reach the terminal.

Imported constants are not re-checked. The mirror starts from the imported environment, which comes from `.olean`s.

## Other choices
- **`ideil-engine --check` exit codes:** the checker's own code (0/1/2/3). A timeout exits 4, and a missing checker binary exits 3.
- **Extra CLI commands:** `ideil-engine --export FILE` prints the NDJSON, and the corrupted-export test uses it. `--kernel-check FILE` runs the lean4lean route.
- **Status-bar text:** the decline/reject reason drops con-leche's ` [at …] (--verified) t=…` tail and a leading `declined: `/`invalid: `, so it fits the status bar. For example: `check: declined: not implemented yet: use of the sorryAx axiom in value of bad`.
- **`leanchecker`** is the official kernel. It accepts axioms (`axiom evil : False` passes), and its verdict line carries no count, so the badge shows the number of exported file constants. Its "unknown constant" errors on a corrupted export are reported as rejected.
- **`test_engine_ui.py`:** `test_save_marks_check_pending` asserted the WP-03 placeholder `check: pending`. It now expects `check: n/a (external)` for the external engine, and pending, running or `con-leche ✓` for the embedded one. The file is outside my set, and this is a one-line behavioural update.
- **`scripts/bootstrap.sh`:** now pins the lean4lean clone to `67f63b0`, which the patch is made against.
