# WP7-FX-ENa status: fixes from the Engine review, first half

Branch `wt-fx-ena` in `../IDEIL-wt-fx-ena`, from `2afb5fbd`. Model: Opus. Preconditions EN4, EN9,
FX-TR2c: merged (`/tmp/ideil-merged/`). Record: `/tmp/ideil-review/RV-EN-result.json`, `RV-EN-A.md`,
`RV-EN-B.md`, `RV-EN-verdicts.md`. Scratch: `/tmp/fx-ena-repro/` (runner `run.sh`: scratch HOME, network
denied with the reviewers' sandbox profile). Decision file: `docs/decisions/WP7-FX-ENa-project-toolchain.md`.
Bug rows: `docs/qa/BUGS.md`, block FX-ENa (QA10-RVEN-A1, B1, A4, A2, A3, A9, A10, B4, A16).

## Plan

1. A1 with B7: Lake never runs under a toolchain other than the project's. Route `missing` starts IDEiL's
   server where no lakefile is; `lakeFor` refuses on a toolchain problem; every other start checked.
2. B1: every external server gets its toolchain's environment (Lean's and Lake's variables cleared, set
   for that toolchain); Lake runs too.
3. A4: IDEiL's own `lean` by full path on route `own`, whatever the origin.
4. A2: one bounded reader for small control files in `Ideil.Rt.IO` (regular files only, decided without
   following a link, no blocking open, a cap); used for `lean-toolchain`, the lakefile probes, elan's
   settings; the trust check asks for the root only.
5. A3, A9, A10/B5: the project's own `lean-toolchain` resolved as elan does (short form, channel), one
   resolver; one `elanHome`; elan's overrides and parent files looked up along the real path.
6. B4: the shared-runtime worker starts without DYLD_ variables; the launcher refuses them.
7. A16: the engine suite's lanes name the toolchain by full path.
8. Tests; light gate; main merged; Docs to write.

## Reproduced (before any change, worktree build at `2afb5fbd`)

- A1: copy of `tests/fixtures/oldtc` with `leanprover/lean4:v4.99.0`: `--toolchain-route` gives `route
  missing`, `lake .../v4.35.0/bin/lake`; `ideil-engine --engine external` on a file importing
  `Oldtc.Outline` wrote `.lake/build/lib/lean/Oldtc/Outline.olean` with the header `olean 4.35.0`.
- A3: `v4.34.1`, `leanprover/lean4:stable`, `v4.35.0` each give `route missing` and "not installed".
- A2: a FIFO as the parent folder's `lean-toolchain` of a project without one: `--toolchain-route`
  printed nothing in 8 s (killed).
- B1: `LEAN_SYSROOT=<4.35.0>` and the 4.34.1 fixture: the only diagnostic is "incompatible header" and
  `Outline.olean` has the header `olean 4.35.0`.

After the fix, the same runs: A1 no `.lake` at all, the import error `unknown module prefix 'Oldtc'` and
the new warning; A3 routes `plain`, `own`, `own`; A2 answers in 0.2 s (`unresolved`, "is not read"); B1
(with `LEAN_SYSROOT`, `LAKE`, `LEAN_WORKER_PATH` all at 4.35.0) the 4.34.1 type error and `olean 4.34.1`.

## Steps

- [x] 0. Worktree, links, build directories cloned; reproductions above.
- [x] 1. Code: `Rt.IO.readControl` (+ open kind 4 in `c/ideil_sys.c`); `Workspace.toolchainAt`,
      `find? (toolchain)`, `ToolchainOrigin.unreadable`/`notRead`, `toolchainEnv`; `ElanToolchain.resolve`,
      `resolveName`, real-path walk, bounded reads; `Setup.lakeFor` refusal, `lakeRunEnv`, bounded
      `includesPackage`, `engineWorkspace? (toolchain)`; `Trust` asks for the root only;
      `Engines.serverCwd`, `serverEnv`, `ownLean` (full path, no fallback), `missingWarning`;
      `Limits.outsideProject`, `notInstalled`; `SharedRuntime.loaderEnv` (worker, extractor, code-site
      generator); launcher refuses DYLD_; engine suite by full path.
- [x] 2. Tests: `LeanTests/ProjectToolchain.lean` (`ideil-engine-test --project-toolchain`, also in
      `--external` and the full run): 40/0. Engine lane `lakerule`: 12/0. `ExternalEngine` routing table
      updated (an empty or malformed file is `missing`). Nested lane adapted (the inherited `LAKE` is no
      longer passed on: the stand-in toolchain is now complete, with `lib`).
- [x] 3. Existing tests of the code changed: `--external` 160/0, `--lake-setup` 38/0,
      `--shared-runtime` 21/0; lanes nested 6/0, lakeproj 17/0, elandefault 16/0, oldtc 3/0, oldtc43 9/0,
      oldtcstop 18/0, plugins 3/0, runtime 5/0; oldtclsp 27/2, oldtc48 22/1, beam436 27/1 (the same
      failures with the base binary: see Notes); gui stub `IDEIL_FXENA_ONLY=1` 431/0; `ideil-rt-test`
      18/0; fuzz `toolchain` 2000 inputs ok; pty test_other_toolchains 2, test_project 14,
      test_engine_ui 23, test_trust_restart 3, test_f6_offline 4, test_kernel 14, test_f6_signals 9: OK;
      GUI flows (hidden) `gui-smoke --flow other_toolchain` exit 0, `t1b.sh badtc launch-elan` PASS.
- [x] 4. Static checks: style (enforced 0), brand, purity (ledger rows; Non-Lean chapter regenerated),
      layer, local_headers, toolchain-suites, trust-suites: PASS.
- [x] 5. BUGS rows, decision file.
- [x] 6. Main (`4bdc1d2c`, DOC5) merged without conflicts. `lake build --wfail` (default targets) and
      ideil-gui, ideil-engine, ideil-engine-lib, ideil-engine-rt, ideil-test, ideil-gui-test,
      ideil-engine-test, ideil-fuzz, ideil-rt-test, ideil-product, ideil-gui-product: ok. Again:
      `--project-toolchain` 40/0, `--external` 160/0, `--lake-setup` 38/0, `--shared-runtime` 21/0, gui
      stub `IDEIL_FXENA_ONLY=1` 431/0, rt 18/0, fuzz `toolchain` ok, lanes lakerule 12/0 and nested 6/0,
      pty test_other_toolchains and test_project OK, GUI flow other_toolchain exit 0; static checks PASS.

## Notes for the overseer

- Pre-existing on the base (`2afb5fbd`, the main checkout's `ideil-engine-test` from 00:56, run on fresh
  copies): `--external-suite` "recovered: checked again, the goal is back: idle true none" (oldtclsp,
  oldtc48, beam436: after the probe kills the file worker, the request answers none at once and nothing
  re-sends the document: EN4's stopped-worker state meets EN2's kill check) and `--external-pool`
  "pool: Back shows the first file's diagnostics again, without elaborating it" (`#[2]`). Not this
  package's code; they belong with the client lifecycle findings (FX-ENb).
- On route `missing` the stopped-worker note says "The Lean v4.99.0 worker … stopped" although IDEiL's
  4.35.0 runs the file (EN4's default 7 names the project's toolchain in the kernel and check items; the
  note follows it). A wording matter for FX-ENb or DOC.

## Docs to write

- Guide, "Toolchains and Engines" (`manual/Manual/Guide/Lean.lean`, around line 565): a project whose
  `lean-toolchain` names a toolchain that is not installed is checked by IDEiL's Lean 4.35.0 *outside the
  project*: imports from the project are not found, nothing of the project is built; the message is
  "toolchain vX is not installed (install it with `elan toolchain install vX`; IDEiL does not install
  toolchains): IDEiL checks this file with its own Lean 4.35.0 outside the project, so imports from the
  project are not found and nothing of the project is built". The same for an empty, malformed or
  unreadable `lean-toolchain` (the reason first). elan's short forms (`v4.34.1`) and channels (`stable`:
  the newest installed release) in a project's own `lean-toolchain` work as in a terminal.
- Guide, Troubleshooting (`manual/Manual/Guide/Troubleshooting.lean`): a `lean-toolchain` (or the
  lakefile, elan's `settings.toml`) that is a symbolic link, a FIFO, a device or larger than 4 KiB (64 KiB
  for elan's settings) is not read: "cannot resolve the toolchain of /x: /x/lean-toolchain is a symbolic
  link"; replace the link with a copy. IDEiL never runs a `lean`, `lake` or `elan` found on `PATH` for a
  project; IDEiL's toolchain not found: the external engine does not start (the message names what to
  install).
- Architecture, Engine (`manual/Manual/Architecture/Engine.lean` lines 485-493, the route list): route
  `own` runs IDEiL's `lean --server` by full path (`Ideil.Project.ownLean`), not `lean` from `PATH`; route
  `missing` (not installed, or a `lean-toolchain` that is empty, malformed or not read) runs it in `/`;
  add the rule "Lake never runs under another toolchain than the project's" with `serverCwd`,
  `serverEnv`, `Workspace.toolchainEnv` (the variables cleared: `LEAN_WORKER_PATH`, `LAKE`, `LAKE_HOME`,
  `LAKE_OVERRIDE_LEAN`, `LEAN`, `LEAN_GITHASH`, `LEAN_PATH`, `LEAN_SRC_PATH`; `LEAN_SYSROOT` set to the
  toolchain's root), and `Setup.lakeFor` refusing on `Workspace.toolchainProblem?`. The shared-runtime
  section (around line 747): the launcher starts without `DYLD_` variables
  (`Ideil.Engine.SharedRuntime.loaderEnv`) and refuses to run with one set (exit 70); the same for the
  code-site generator.
- Architecture, Project (`manual/Manual/Architecture/Project.lean`, "The toolchain", line 73):
  `find?` resolves the project's own `lean-toolchain` with `ElanToolchain.resolveName` (one resolver with
  elan's default); `find? (toolchain := false)` / `engineWorkspace? (toolchain := false)` for the trust
  check (`ToolchainOrigin.notRead`); `ToolchainOrigin.unreadable`; every control file read with
  `Ideil.Rt.IO.readControl`; elan's overrides and parent files along the real path.
- Architecture, Rt (`manual/Manual/Architecture/Rt.lean`): `Ideil.Rt.IO.readControl`, `ControlRead`,
  `controlFileMax`, `readControlText`, `Fd.openNoFollow` (the new open kind 4 of `c/ideil_sys.c`:
  `O_NONBLOCK | O_NOFOLLOW`).
- Architecture, Testing (`manual/Manual/Architecture/Testing.lean`): the engine suite's lane `lakerule`;
  `ideil-engine-test --project-toolchain`; the gui stub's `IDEIL_FXENA_ONLY=1`; the engine suite fails
  when the suite's toolchain is not installed.
- API pages: `manual/Manual/Api/Ideil/Project/Workspace.lean` line 63 names
  `Ideil.Project.elanHome`, which is gone (use `Ideil.Rt.elanHome?`); new public declarations to list:
  `Ideil.Rt.IO.readControl`, `readControlText`, `ControlRead`, `controlFileMax`, `Fd.openNoFollow`;
  `Ideil.Project.toolchainAt`, `lakefileProbeBytes`, `toolchainVars`, `toolchainEnv`, `toolchainEnvFor`,
  `ToolchainOrigin.unreadable`, `.notRead`; `Ideil.Project.ElanToolchain.resolve`, `installedIn`,
  `resolveName`, `settingsMax`, `readToolchainFile`; `Ideil.Project.manifestProbeBytes`, `lakeRunEnv`;
  `Ideil.Project.serverCwd`, `serverEnv`, `missingWarning` (and `ownLean`'s new type); 
  `Ideil.Engine.External.Limits.outsideProject`; `Ideil.Engine.SharedRuntime.loaderEnv`,
  `WorkerCmd.env`; then `bash scripts/api-coverage.sh --update`.
- FEATURES rows (Engine): "a project on a toolchain that is not installed is checked outside the project,
  nothing of it is built" (test: engine lane `lakerule`); "a project's `lean-toolchain` in elan's short
  form or naming a channel runs the toolchain elan would" (test: `ProjectToolchain: own lean-toolchain
  …`); "crafted control files (FIFO, link, huge) cannot stall the editor before trust" (test:
  `ProjectToolchain: find?: …`).
- The EN9 decision file (`docs/decisions/WP7-EN9-shared-runtime-worker.md`, section 2) says the launcher's
  loads read no DYLD_ variable: true now only because IDEiL starts it without them and it refuses them.
