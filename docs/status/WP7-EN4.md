# WP7-EN4 status: projects on other toolchains — hardening, messages, elan's default

Branch `wt-en4` in `/Users/eric/Github/IDEIL-wt-en4`, from `6ad62635`. Model: Opus.
Specification: the task brief (PLAN-7 EN4 block as replaced by the owner's decisions 75 and 88), EN2's and
EN3's hand-backs (`docs/status/WP7-EN2.md`, `WP7-EN3.md`, `docs/decisions/WP7-EN3-navigation.md`).

## Plan

1. Wording in one place (`Ideil/Engine/External/Limits.lean`): `serverLacks`, `needsOwnEngine`, `needsBeam`,
   `ownEngineOnly` name the project's toolchain; the status-bar tag (route and toolchain), the one-time
   banner, the kernel and check labels, a crashed worker. The UI core cannot import the engine layer: the
   bridge hands the refusals to the UI state (audit, hover in the goals).
2. Decision 88: a Lake project with no `lean-toolchain` takes the toolchain elan would use for that folder
   (`ELAN_TOOLCHAIN`, a directory override, a `lean-toolchain` above, the default; channels resolved to the
   newest installed release), read only; not IDEiL's version: the external route; no default or not
   installed: one message, no engine, no build.
3. Bridge: the status tag names the route and the toolchain; a one-time banner per project and run; the
   refusals; no engine when the toolchain is unresolved.
4. Hardening against a fake server: a request the server lacks, a server that exits on a request, a worker
   that crashes on a request (the request is switched off with a note until the engine restarts), a request
   that never answers (its deadline).
5. Tests: unit (wording, elan resolution with a scratch `ELAN_HOME`: default = IDEiL's, another installed,
   none), fake-server checks, engine lanes on 4.34.1 / 4.8.0 / 4.3.0, a pty check, one hidden GUI flow.
6. Docs: guide section "Toolchains and engines", Engine chapter, FEATURES rows + coverage, decision file,
   BUGS rows; api coverage; light gate; main merged.

## Steps

- [x] 0. Worktree, symlinks, build directories cloned.
- [x] 1. Limits wording; UI refusals through the bridge (`engineRefusals`); kernel/check labels.
- [x] 2. `Ideil/Project/ElanToolchain.lean`, `Workspace.origin`, route `unresolved`, builds refuse.
- [x] 3. Bridge: route tag, one-time banner, no engine without a toolchain.
- [x] 4. Hardening: a stopped worker (`fatalError`, also on failed imports: 4.34.1, 4.8.0, 4.3.0), a crash
      during a request, a request never answered, a server exiting on a request.
- [x] 5. Tests: `LeanTests/OtherToolchains.lean` (in `--external`: 116/0), lanes `elandefault` 16/0 and
      `oldtcstop` 18/0, `tests/pty/test_other_toolchains.py` 2 OK, GUI flow `other_toolchain` (hidden) exit 0;
      unit 1078/0, gui stub 4589/0, test_project 14 OK, test_engine_ui (external) 8 OK, scenario 45 OK,
      test_kernel external OK.
- [x] 6. Docs: guide "Toolchains and Engines" (`toolchains`), troubleshooting, Engine/Project/UiEditing
      chapters, FEATURES (EN4 block), coverage, BUGS (QA10-EN4-01, -02), decision file, PURITY rows, API.
- [x] 7. Main `6384f623` merged (`9b22b870`): one conflict, the flow list of `scripts/gui-smoke.sh` (main's list
      plus `other_toolchain`); generated files unchanged. `lake build --wfail` and every test and product
      executable: ok. Again: `--external` 116/0, unit 1078/0, gui stub 4696/0, lanes elandefault 16/0 and
      oldtcstop 18/0, pty (mine, test_project, kernel external, scenario 45) 18 OK, GUI flow exit 0, static
      checks PASS, changed manual modules built.
