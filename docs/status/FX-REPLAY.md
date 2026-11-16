# FX-REPLAY: the kernel replay with bounded memory

Round 8, batch FX-REPLAY. Worktree `IDEIL-wt-r8-replay`, branch `wt-r8-replay`, from main `7f14ba43`.
Decision record: `docs/decisions/WP8-FX-REPLAY-bounded-replay.md`.

## The fork

Branch `fix/bounded-kernel-replay` from `v4.35.0` (`c6d8f2be`), three commits (`ce2cf440` the runner and its
tests, `737c6cf8` its manual, `1308be5e` checkers in the generator's process group), pushed to `origin`;
pull request #12 of `eric-vergo/verso-blueprint`.

- `Informal.Stats.replayBuildRuns` / `replayBuild` (`src/VersoBlueprint/Stats/RunReplay.lean`): one
  `leanchecker -v M` per module, imports first; `buildShadow` (the search path on which a module with children
  is the only module of the project the checker finds by name); `defaultReplayJobs`, `defaultMemoryLimit`,
  `processMemory?`, `physicalMemory?`, `processorCount?`; `VERSO_BLUEPRINT_KERNEL_REPLAY_JOBS`,
  `VERSO_BLUEPRINT_KERNEL_REPLAY_MEMORY_MB`; progress lines `Kernel replay: …` on the standard error.
- `Replay.Outcome.overMemory`, `Result.memoryLimit`, `Result.stoppedModule` (statistics schema version 5).
- Tests: `tests/VersoBlueprintTests/BlueprintKernelReplay.lean` (the parsers and defaults; a tree with a root
  and a middle module replayed exactly once each, alone, with one and two processes; an honest root over a
  forged child; the shadow directory removed without touching the compiled files; stand-in checkers stopped
  over the memory limit and at the time limit), fixtures `tests/VersoBlueprintTests/ReplayFixtures`.

What `leanchecker`'s arguments do (Lean 4.35.0 and 4.36.0-rc2, `src/lean/LeanChecker.lean`, the same in both):
without `--fresh` each argument names every module on the search path whose name starts with it, component by
component (`Name.isPrefixOf`), found by walking every directory of the search path; all of them are replayed at
once as tasks of one process, each loading its own imports (only the first copy of a compiled file is mapped,
the others are read into memory). `--fresh` takes exactly one module and replays its whole import closure.

Run at the branch head (GNU coreutils and bash 5 first on `PATH`, `LAKE_RESTORE_ARTIFACTS=true`): `lake build`
1,424 jobs exit 0 (two earlier runs failed on compiled files of `verso` missing from the artifact cache restore,
see "Not verified"), `lake test` exit 0. Browser suite (the root checkout's venv, the worktree's packages seeded
into `project_template` and `tests/test_blueprints/preview_runtime_showcase`, `GIT_ALLOW_PROTOCOL=file`): 146
passed, 6 failed, 146 skipped; the six are the known baseline (slides static shell, two graph layout, docstring
Markdown, proof-uses panel, grouped uses alignment). The first two runs, before the seeding, had Lake try to
fetch LeAnTeX; the transport was refused, nothing was downloaded.

## IDEiL

- `Ideil/Project/CodeSite.lean`: `runGenerator` starts the generator in a process group of its own
  (`ownGroup`), ends it with everything it started (`killTree`) at the time limit and at Build: Cancel
  (`cancel`, `isCancelled`, `clearCancel`, `cancelledText`), passes each line to `onLine`, and adds the replay's
  outcome to the build message; `generate` threads `onLine`.
- `Ideil/Project/SiteGenerator.lean`: `replayPrefix`, `Output.replay?`, `drain`'s `onLine`, `replayNote`.
- `Ideil/UI/App/Jobs.lean`, `State/Cmd.lean` (`AppJob.codeSiteCancel`), `AppMsg.lean` (`codeSiteProgress`),
  `Update.lean`, `TrustPolicy.lean`, `RunCodeSite.lean` (`codeSiteCancelRunning`, `codeSiteProgressMsg`).
- Tests: `LeanTests/CodeSiteUi.lean`, `LeanTests/SiteGenerator.lean` (a stand-in generator whose child is
  ended by Cancel), `LeanTests/WorkspaceTrust.lean`.
- Docs: the manual's Blueprint page, `docs/review/round8/proved-packet/SITES.md` (what runs, the reason, the
  cost, the limits), `docs/FEATURES.md`, the decision record.

## Measured

`/usr/bin/footprint` of the checker processes, summed over those running at once and sampled every second
(a short peak between two samples can be missed); the M2 Ultra, 64 GiB, 24 cores; 1-minute load at start and
end. Rokicki and Noperthedron: `lake exe vbp build` (compiled generator). The example port and the Prime
Number Theorem copy: the same runner called by an interpreted driver with the generator's defaults (its wall
time includes the interpreter's hashing of the compiled files; the replay time does not).

Before (one `leanchecker` for all modules; a guard stopped a process past 40 GB):

| Project | Modules | Result | Peak footprint | Load |
|---|---|---|---|---|
| Rokicki, first and cached | 15 | stopped by the guard after 18 to 21 s | 43.9 / 44.7 GB (lower bounds) | 2.7 to 4.7 |
| Noperthedron, first and cached | 15 | stopped after 39 to 40 s | 46.6 / 54.7 GB (lower bounds) | 3.6 to 10.3 |
| the example port | 3 | finished, 6.5 s | 4.1 GB | 6.5 to 6.8 |
| Prime Number Theorem copy | 104 | stopped after 13 s | 49.1 GB (lower bound) | 5.9 to 8.6 |

After (one process per module, four at once, 4,096 MiB each):

| Project | Modules replayed | Replay time | Site build / driver wall | Peak, all checkers | Peak, one checker | Generator's own | Load |
|---|---|---|---|---|---|---|---|
| Rokicki, first | 15 | 23 s | 132 s | 1.02 GB | 0.58 GB | 1.00 GB | 2.9 to 3.0 |
| Rokicki, cached | 0 | none | 22 s | 0 | 0 | 1.00 GB | 2.5 to 2.2 |
| Noperthedron, first | 62 | 66 s | 102 s | 2.26 GB | 1.69 GB | 0.80 GB | 2.2 to 5.1 |
| Noperthedron, cached | 0 | none | 18 s | 0 | 0 | 3.83 GB | 5.0 to 4.5 |
| the example port, first | 3 | 3 s | 24 s | 0.13 GB | 0.04 GB | 0.12 GB | 3.1 to 3.2 |
| the example port, cached | 0 | none | 21 s | 0 | 0 | 0.12 GB | 3.0 to 3.1 |
| Prime Number Theorem copy, first | 104 | 99 s | 419 s | 1.08 GB | 0.38 GB | 0.12 GB | 3.0 to 5.5 |
| Prime Number Theorem copy, cached | 0 | none | 316 s | 0 | 0 | 0.13 GB | 4.8 to 2.4 |
| Prime Number Theorem copy, one at a time | 104 | 262 s | 577 s | 0.38 GB | 0.38 GB | 0.12 GB | 2.2 to 3.1 |

Every replay was accepted; swap stayed at 0 MB. The "before" module counts are what the measurement counted
under the old runner's prefixes, not the set it covered (the same set: the asked-for modules and the project's
modules they import); they are not comparable with "after".

## Defaults taken, pending the owner's review

The six of `docs/decisions/WP8-FX-REPLAY-bounded-replay.md`.
