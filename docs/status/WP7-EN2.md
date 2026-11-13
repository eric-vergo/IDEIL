# WP7-EN2 status: one LSP client for lean-beam (4.36+) and plain `lean --server` (older toolchains)

Branch `wt-en2` in `../IDEIL-wt-en2`, from `aa5ddaaf` (main with EN6). Model: Opus.
Specification: the task brief (PLAN-7 EN2 block, EN1's contract `docs/decisions/WP7-EN1-lean-beam.md` §7,
the owner's decision 75: older toolchains get the LSP engine too).

## Plan

1. `Ideil/Engine/Client.lean`: QA10-TR10-01 (`readLspBody` returns `none` on a stream that ends inside a
   header line); a framed reader over `Rt.IO.Fd` (header lines capped); fuzz case renamed, `knownOpen` gone.
2. `Ideil/Engine/External.lean`: the shared LSP client for both routes: spawn through `Ideil.Rt.IO.spawn`
   with Lake's environment; `call` (a deadline on every request, LSP error codes, one retry on
   ContentModified, recovery by re-sending the document after a request times out); several open
   documents (a switch back to an open file elaborates nothing); `closeDoc`.
3. `Ideil/Engine/Beam.lean`: the route (toolchain version, plugin path, server arguments), Beam's
   structured goals (`$/lean/goalsPrev`).
4. `Ideil/Project/Engines.lean`: routing (4.35.0 own engines; 4.36+ with the plugin: Beam; any other
   installed toolchain: plain server; no `lean-toolchain`: IDEiL's own toolchain by full path).
5. Tests: unit (routing, version parse, frame reader, structured goals, trust), engine-suite lanes on
   `beam436`, `oldtc` (4.34.1) and one old toolchain (4.8.0 or 4.3.0): diagnostics, goals, restart after
   a kill, a hung request ending at its deadline and recovering; elab-parity on beam436.
6. The pool join (EN6): external projects as one member per project.
7. Docs: decision file, Engine chapter, FEATURES, BUGS, HARDENING; api coverage; gate; main merged.

## Steps

- [x] 0. Worktree, symlinks, build directories cloned; main with EN6 fast-forwarded.
- [x] 1-4. Client (FrameReader, QA10-TR10-01), External (one client for both routes: `call` with a
      deadline, error codes, retry on contentModified, recovery by re-sending the document, several
      documents, `closeDoc`, memory), Beam (route, plugin, goalsPrev), routing in Engines.lean
      (`7308e11b`).
- [x] 5a. Lanes `beam436`, `oldtclsp`, `oldtc48` in `tests/engine/run.sh` (`77f1d0be`): 15 / 12 / 12
      passed. Found and fixed: Lean 4.8's watchdog exits when the answer to its
      `client/registerCapability` comes before `initialized` (requests before `initialized` are now
      answered right after it).
- [x] 5b. Evidence on the parent `aa5ddaaf` (throw-away worktree `../IDEIL-wt-en2-base`):
      `ideil-engine --engine external --diags` on the 4.8.0 fixture: "engine error: lean --server
      exited (exit code 1): Watchdog error: Cannot read LSP notification ... register_lean_watcher";
      the branch prints the type error. `ideil-fuzz --target lsp-frames` with the stored case renamed
      (not `open-`): parent `FUZZ FAIL (1 failed)`, branch `FUZZ PASS`.
- [x] 6. Pool join (`9318729c`): `poolSharing .external = perProject`, `Pool.covers`, switch
      re-points the project's engine, upkeep closes documents no tab holds; probe `--external-pool`
      in lane `oldtclsp`: 6 passed. `--document-pool` (EN6's checks) 22/0 after the change.
- [x] 7a. elab-parity on beam436 (`--kind external`, lean with the server's options), lock held, load
      11: Uses 0.31 s lean / 0.58 s IDEiL (1.87), Broken 1.76; a raw Beam server session 0.56 s
      median (IDEiL within 1.04 of it). Decision file says why (server-mode start, not elaboration).
- [x] 7b. Docs (`68d10b79`, `aa7cab76`): decision file, Engine + Project chapters, FEATURES (stub
      column), BUGS (QA10-TR10-01 fixed, QA10-EN2-01..03), HARDENING, PURITY row + chapter, API pages,
      style-enforced entry. Static gates: style, purity, layer, toolchain-suites, trust-suites,
      doc-check, api-coverage, feature-coverage PASS.
- [x] 8a. Full engine suite: `engine tests: 353 passed, 0 failed` (no lane retried; the 4.35 rows
      unchanged). First quick gate: every stage ok but `docs` (coverage rows for the new FEATURES
      rows missing; added, `docs-build.sh` alone PASS) and engine-unit (timeout under load, 440/0 on
      its retry).
- [x] 8b. Main (`f9f78c30`: FE2, BP9) merged (`9b85fa15`): one conflict in `scripts/elab-parity.sh`
      (FE2's `--server` and this package's `--kind` / `--lean-arg` both kept; `leansrv` gets the lean
      arguments too). Rebuilt with `--wfail` and every test executable; chapter and API pages current.
      Parity re-measured with `--server` (decision 55's yardstick): Uses 2.21, Broken 2.22, a 900-line
      module 1.22 (decision file). `qa.sh --quick`: `QA PASS (quick, 170s)`. Lanes after the merge:
      beam436 15/0, oldtclsp 18/0, oldtc48 12/0.

Scratch: the QA and suite logs `/tmp/en2-qa1.log`, `/tmp/en2-qa2.log`, `/tmp/en2-engine-suite.log`,
`/tmp/en2-lane2-*.log`; everything else removed (fixture copies, parent worktree).

## Landing round 1

- [x] Main `980cc6b8` (FE9) merged: conflicts in `docs/qa/BUGS.md` and `manual/coverage.tsv`, both
      append-only; both sides' blocks kept (EN2's, then FE9's). Purity chapter and API pages unchanged
      after regeneration. `lake build --wfail` with every executable: 949 jobs, ok.
- [x] Own tests after the merge: lanes beam436 15/0, oldtclsp 18/0, oldtc48 12/0; `ideil-fuzz --target
      lsp-frames` FUZZ PASS; unit 1073/0; engine-unit 440/0 (`--external` 63/0).
- [x] `qa.sh --quick` (slot held, load 27-32): every stage ok except `engine-unit=FAIL(124)` (its 120 s
      limit, also on the alone-retry at that load). Re-run alone inside a slot: 440/0 in 52 s (load 20).
      The external checks take 9.7 s of the stage.

Scratch: `/tmp/en2-qa3.log`, `/tmp/en2-lane3-*.log`, `/tmp/en2-unit3.log`, `/tmp/en2-eunit{3,4,5}.log`,
`/tmp/en2-build3.log`.

## Landing round 2

- [x] Main `a8f42d91` (TH3) merged (`1c5abe51`): conflicts in `docs/qa/BUGS.md` and `manual/coverage.tsv`,
      both append-only; both sides' blocks kept (EN2's, then TH3's). Purity chapter and API pages
      unchanged after regeneration. `lake build --wfail` with every executable: 956 jobs, ok.
- [x] Own tests after the merge: lanes beam436 15/0, oldtclsp 18/0, oldtc48 12/0; `ideil-fuzz --target
      lsp-frames` FUZZ PASS; unit 1073/0; engine-unit 440/0.
- [x] `qa.sh --quick` (slot held, load 20-31): `QA PASS (quick, 672s)`; gui-test (R6M2 frame timing) and
      engine-unit (B6 evalScratch) passed on their retries under load.

## Landing round 3

- [x] Main `f5344b1d` (BP3) merged (`8d38b116`): conflicts in `LeanTests/Engine.lean` (imports, the
      `main` docstring and its dispatch: `--external-suite`, `--external-pool` and `--auto-blueprint` all
      kept; the full run calls both groups), `lakefile.lean` and `docs/FEATURES.md` (both blocks kept,
      EN2's then BP3's). Purity chapter and API pages unchanged after regeneration. `lake build --wfail`
      with every executable: 967 jobs, ok.
- [x] Own tests after the merge: lanes beam436 15/0, oldtclsp 18/0, oldtc48 12/0; `ideil-fuzz --target
      lsp-frames` FUZZ PASS; `ideil-engine-test --external` 63/0.
- [x] `qa.sh --quick` (slot held, load 18-30): every stage ok (engine-unit on its retry) but
      `pty=FAIL(124)`: its 900 s limit, with `test_40_goto_definition` and
      `test_qa6_a10_big_paste_is_fast` failing in shards that took up to 796 s. Both alone: ok; the pty
      stage alone inside a slot (load 15-19): 254 tests OK (skipped=4) in 170 s.

Scratch: `/tmp/en2-qa5.log`, `/tmp/en2-lane4-*.log`, `/tmp/en2-build4.log`, `/tmp/en2-pty-retry.log`,
`/tmp/en2-pty-stage.log`, `/tmp/en2-pty-shards/`.
- [x] Main moved during the gate; `35828f73` (FE9b, TR9) merged cleanly. Overlap with this package's
      files: only shared ledgers (FEATURES, PURITY, BUGS, lakefile, coverage, NonLean chapter);
      generated files unchanged after regeneration. `lake build --wfail` with every executable (now
      including `ideil-product`, `ideil-gui-product`): 989 jobs, ok. Lanes beam436 15/0, oldtclsp
      18/0, oldtc48 12/0; fuzz lsp-frames PASS; `--external` 63/0; purity, feature-coverage,
      trust-suites, toolchain-suites PASS. Quick gate not repeated (no code overlap).
