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

## Notes for the overseer

## Docs to write
