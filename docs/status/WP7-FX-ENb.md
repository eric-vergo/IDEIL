# WP7-FX-ENb status: engine fixes, second half

Branch `wt-fx-enb` in `../IDEIL-wt-fx-enb`, from `9dc814c1`. Model: Opus. Preconditions FX-ENa, EN4,
EN6, FX14: merged (`/tmp/ideil-merged/`). Records: `/tmp/ideil-qa/QA-EN-result.json`,
`/tmp/ideil-qa/PASS-QA-EN.md`, `/tmp/ideil-review/RV-EN-result.json`. Scratch: `/tmp/fx-enb-*`.

## Plan (brief order)

1. QA10-QAEN-01: a killed or crashed worker recovers (one re-send, rate-limited); a real import
   failure keeps EN4's stop; a stopped document is never shown as checked.
2. A6/B2, A5, A12, A13, B3, FX-ENa's note: the crash state machine.
3. QA10-QAEN-07: the pool check's ` L` test.
4. QA10-QAEN-02: labels one project behind.
5. Outline on the plain route under load.
6. QA10-QAEN-03: trust prompt on toolchain sources.
7. A7/B9: bounded writes.
8. A15: validated edits.
9. Smaller ones (A14, A11/B10, B6, B8, QAEN-04, -05, -06, B11, B12).

## Steps

- [x] 0. Worktree, links, build directories cloned (leantex at the pinned revision in all three).
      Reproduced: lanes oldtclsp 27/2, oldtc48 22/1, beam436 27/1 (the recovery check; the pool
      check); scenario 95 failed 6 of 8 runs with 12 busy loops beside it.
- [x] 1. QAEN-01: `External.Stop` (running, probing, stopped), `probeStopped` (waitForDiagnostics,
      2 s), `sendAgain`, crash loop rule (60 s), `EngineStatus.stopped`, bridge label
      `✗ stopped` and goals note. Lanes oldtclsp 29/0, oldtc48 23/0, beam436 28/0, oldtcstop 18/0;
      `--worker-stop`; GUI flow `worker_kill` (both) passed.
- [x] 2. A6/B2 (`Nav.blameCrash`, per document, two strikes, back on after an edit), A5 (fatal
      never dropped), A12, A13, B3 (guard in `callDoc`), route-missing note.
- [x] 3. QAEN-07: the check was wrong (` L` matched `Lean server`): `hasProgressTag`.
- [x] 4. QAEN-02: 4c waits for the switch op; `--external-routes` (lane beam436) 6/0 (2/6 with the
      guard removed).
- [x] 5. Outline: the data was right; a two-row message covered the side bar's last row. Wrapped
      message rows now start right of the side bar. Scenario 95 8/8 under the same load.
- [x] 6. QAEN-03: `Trust.toolchainSource`; `ToolchainSources` checks; GUI flow `toolchain_back`.
- [x] 7. A7/B9: `Link.writingSince`, `Link.watchWrites` (10 s), quit kills a stuck write; the
      reader's late exit report after a restart is dropped. `deafServer` checks.

- [x] 8. A15: `Nav.editsFor` (deduplicated, in the text, no overlap, else refused), the answer's
      version must be current; `completionEditFits`. `--external` 183/0.
- [x] 9. QAEN-04 (`RunNav`: the refusal stays), QAEN-05 confirmed closed by FX-ENa (both spellings
      `route plain`, `elan's override for /private/tmp/fx-enb-ovrp`), QAEN-06
      (`SharedRuntime.launchReason`), A14 (`treeRssKb`, one `/bin/ps`), A11/B10 (`Pool.coversIn`),
      B6 (engine CLI asks the server; misc lane rows), B8 (`callDocWith` returns the asked
      document; `sendAgain` takes the text with the version), B11 (docstrings), B12 (no `while` in
      `remapTypes`, `hoverMarkdown` total). The misc lane's dead-server row put a fake `lean` on
      PATH, which IDEiL no longer runs since FX-ENa (it failed on main): now a scratch toolchain.
- [x] 10. BUGS rows (block FX-ENb), decision file `docs/decisions/WP7-FX-ENb-stopped-worker.md`,
      ledger row, Non-Lean chapter regenerated, API pages regenerated.

- [x] 11. Main (`31a5740b`) merged without conflicts. `lake build --wfail` (default targets) and
      ideil-gui, ideil-engine, ideil-engine-lib, ideil-engine-rt, ideil-test, ideil-gui-test,
      ideil-engine-test, ideil-fuzz, ideil-rt-test, ideil-product, ideil-gui-product: ok. Again:
      `--worker-stop` 14/0, `--external` 185/0, `--document-pool` 30/0, `--shared-runtime` 23/0
      (3 runs; the late-exit-report check made the supervised fallback fail, now the external
      engine's only), `ideil-test` 1082/0; lanes oldtclsp 29/0, oldtc48 23/0, beam436 34/0,
      oldtcstop 18/0, misc 35/0; pty scenarios 130/130, test_other_toolchains, test_engine_ui OK;
      GUI flows (hidden, under the lock) worker_kill, toolchain_back, other_toolchain,
      nav_external: exit 0; static checks (style, brand, purity, layer, local_headers,
      trust-suites, toolchain-suites, gui-flow-check, api-coverage): PASS.

## Measured

- Memory sampling, 20 samples (timing lock, load 6.9, 754 processes): the old way (a `pgrep -P`
  per process of a server with two workers and one `ps`) 1.18 s wall, 0.31 s CPU; one
  `/bin/ps -ax` 0.26 s wall, 0.24 s CPU. With 20 open files the old way runs 21 `pgrep` and a `ps`
  per sample; now always one process.
- Scenario 95 with 12 to 14 busy loops beside it (load 17 to 33): 6 of 8 and 2 of 8 runs failed
  before, 8 of 8 passed after.

## Not done

- B12's third part: refusals keyed by display names (`State.engineRefusal?` against
  `Limits.ownEngineOnly`) and `Limits.unavailableText?` classifying errors by a text prefix stay;
  an inductive key across the UI core and the engine layer is a larger change.
- B8's version race: `sendAgain` and `updateText` allocate versions from one counter but record
  them in two steps; a re-send racing an edit can still reach the server after it (left as it was).

## Notes for the overseer

- Stale engine binaries break the suites after `EngineStatus` changes (a new field): build
  `ideil-engine ideil-engine-lib ideil-engine-rt` with the test executables before running them.
- On main the engine suite's misc lane failed `dead-server handling: exit 0` (FX-ENa runs IDEiL's
  own `lean` by full path, the row relied on PATH); fixed here.

## Docs to write

- Guide, "Toolchains and Engines" (`manual/Manual/Guide/Lean.lean` line 585): a killed or crashed
  file worker is started again by itself (once per text within a minute; the file is checked
  again); a worker that crashes again right away, or one whose imports could not be built, stops:
  the engine item says `external ✗ stopped [v4.34.1 · Lean server]`, the infoview "The worker for
  this file stopped: no goals until the file is edited or the engine restarts", and one note
  (`… stopped with a fatal error (see the file's first error); a build or Restart Engine starts it
  again`, or `… crashed again after it was started again (likely a stack overflow or a bug in
  Lean); an edit or Restart Engine starts it again`), also for a file that stopped in the
  background, when it is shown. A request that crashes the worker twice for the same text
  switches its feature off **for that file** until it is edited or the engine restarts: "Hover is
  off for this file until it is edited or the engine restarts: it crashed the Lean v4.34.1 worker
  for this file". The line "that feature is switched off until the engine restarts" is wrong now.
- Guide, Troubleshooting (`manual/Manual/Guide/Troubleshooting.lean` line 45): the stopped worker
  entry: add the crash-loop note and the `✗ stopped` label; an edit also starts it again.
- Guide (navigation / workspace trust): Go to Definition into Lean's own sources (an installed
  toolchain's `src/`, by real path) opens the file read-only and asks no trust question; Go Back
  works at once.
- Guide, terminal UI: a long message wraps onto up to three rows over the editor, right of the
  side bar (the side bar's last rows stay visible).
- Architecture, Engine (`manual/Manual/Architecture/Engine.lean` lines 604-612): replace the
  stopped-worker paragraph: `External.Stop` (`running`, `probing`, `stopped crash`),
  `reportStopped` (a `fatalError` progress or a `workerCrashed`/`workerExited` answer; older
  versions dropped), `probeStopped` (`textDocument/waitForDiagnostics`, `stopProbeMs` 2000),
  `sendAgain`, `crashLoopMs` 60000, `DocInfo.crashResentAt`, `stopNoted`; `EngineStatus.stopped`;
  `callDoc` answers `failed stoppedReason` at once for a stopped document (Beam's requests too);
  `callDocWith` returns the document a request was asked for; a `fatalError` progress is never
  rate-limited (`fatalProgress`). `Nav.blameCrash` (per document and method, two strikes,
  `crashOff`/`crashStrikes` keyed by URI, cleared by `forgetCrashes` on an edit or close), `askWith`.
  `Limits.workerCrashLoop`, `Limits.crashedOn`'s new wording. On route `missing` the server's
  messages name IDEiL's own server (`Config.toolchain` empty), the tag still the project's
  toolchain. Bounded writes: `Client.Link.writingSince`, `Link.watchWrites`, `writeDeadlineMs`
  (10 s), `External.Config.writeDeadlineMs`, `stoppedReadingNote`; `External.shutdown` kills a
  server whose frame is being written; `Client.endOfOutput` re-checks that its child is current
  after waiting for the exit code. Memory: `External.treeRssKb`, one `/bin/ps -ax` per sample.
  `Nav.editsFor` (now `Option`, takes the raw text), `lspRangeIn`, `completionEditFits`.
  `Pool.coversIn` (nested projects). Bridge: `Local.stopped`, `stoppedGoalsNote`, `stoppedErr`;
  poll step 4c runs only after the switch op.
- Architecture, Project or Trust: `Ideil.Project.Trust.toolchainSource`; `subjectsOf` gives no
  subject for a toolchain's own source.
- Architecture, Engine (shared runtime): `SharedRuntime.launchReason` (the library's file name and
  the loader's reason in the fallback message).
- Command reference for `ideil-engine` (EngineMain's docstring is current): with
  `--engine external` only `--decl-status`, `--audit`, `--hover-goal` print `unavailable`; the
  others ask the server; a feature the server lacks prints `unavailable: <why>`.
- Architecture, Overview (`manual/Manual/Architecture/Overview.lean` line 64): the external
  engine's memory sampling uses `ps` only (the `pgrep` there is the supervised watchdog's tree;
  check before changing).
- Architecture, Testing: `ideil-engine-test --worker-stop` (`LeanTests/WorkerStop.lean`: the fake
  server's documents, the deaf server, the process-table memory, IDEiL's own server on a missing
  toolchain), `--external-routes DIR DIR` (lane beam436), `LeanTests/ToolchainSources.lean`; GUI
  flows `worker_kill` (`tests/gui/worker_kill_check.txt`, `worker_kill_goals.txt`) and
  `toolchain_back` (`tests/gui/toolchain_back.txt`) in `scripts/gui-smoke.sh`; the misc lane's
  dead-server row through a scratch toolchain; the external CLI rows.
- FEATURES rows (Engine): "a killed file worker on the external engine is started again and the
  file checked again" (test: lanes oldtclsp/oldtc48/beam436 `recovered: …`, GUI flow
  `worker_kill`); "a stopped file is never shown as checked" (`WorkerStop`, GUI flow
  `worker_kill_check`); "a crash switches a feature off only for its own file, until an edit"
  (`misbehaving server: …`); "each tab shows its own project's route, kernel item and banner"
  (`--external-routes`); "Go to Definition into Lean's sources asks no trust question"
  (`ToolchainSources`, `toolchain_back`); "a server that stops reading is stopped and reported"
  (`deaf server: …`).
