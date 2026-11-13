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
