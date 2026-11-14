# WP7-EN4: projects on other toolchains — hardening, messages, elan's toolchain

Status: accepted (round 7, package EN4). Inputs: the owner's decisions 75 (older toolchains get the
language server's requests through plain `lean --server`, no "limited mode") and 88 (a Lake project with
no `lean-toolchain` uses elan's default, as VS Code and the command line do); EN2's client and routing
(`docs/decisions/WP7-EN2-lsp-client.md`), EN3's table of what each server answers
(`docs/decisions/WP7-EN3-navigation.md`).

## What was built

1. **The wording in one place** (`Ideil/Engine/External/Limits.lean`). Every message about a project on
   another toolchain names its Lean version and says what needs a project on Lean 4.35.0 (IDEiL's own
   engine: kernel check, Verify, declaration marks, the audit, hovers inside the goals) or lean-beam (4.36+:
   the scratchpad, structured goals): `serverLacks`, `needsOwnEngine`, `needsBeam`, `crashedOn`,
   `workerCrashed`, the kernel and check items (`kernelLabel`, `checkLabel`: `kernel: cpp (Lean v4.34.1)`,
   `check: n/a (Lean v4.34.1)`; unchanged `… (external)` on IDEiL's own toolchain), the status tag
   (`routeTag`: ` [v4.34.1 · Lean server]`, ` [v4.36.0-rc2 · lean-beam]`, ` [v4.99.0 not installed]`), the
   one-time message (`banner`) and the two "no toolchain" messages (`noToolchain`, `elanNotInstalled`).
2. **The UI core's refusals.** The UI core may not import the engine layer, so `RunDiff.auditUnavailable?`
   and `RunInfoview.hoverCmd` no longer decide by the engine label's text: the bridge hands the UI state the
   refusals of the active engine (`EngineUpdate.engineRefusals`, `State.engineRefusal?`), worded by
   `Limits.ownEngineRefusals` with the project's toolchain. `Comparator.needsEngine` is gone.
3. **Status bar and banner.** The engine item's tag names the toolchain and the route; the kernel and check
   items name the toolchain once the project is known; the guard (`guardEngine`) no longer repeats "differs
   from IDEiL's" on every switch, the bridge shows `Limits.banner` once per project and run
   (`Shared.bannerShown`).
4. **Decision 88.** `Ideil.Project.ElanToolchain` reads elan's choice for a folder: `ELAN_TOOLCHAIN`, then
   from the folder up an override of elan's settings or a `lean-toolchain` file, then `default_toolchain`; a
   name without origin is `leanprover/lean4`'s; a channel is the newest installed release of it.
   `Workspace.find?` fills `toolchain?` from it when the project has no file and records
   `Workspace.origin`; everything downstream (route, `foreignToolchain?`, `binDir` for builds,
   `toolchainProblem?`) follows. elan names nothing, or a toolchain that is not installed: route
   `unresolved`, `toolchainProblem?` refuses builds and Lake lookups, the bridge starts no engine
   (`Local.noToolchain`, `engine: - (no toolchain)`, one message).
5. **Hardening, request by request** against EN3's table and a fake server:
   * a request the server lacks: EN3's switch-off, unchanged (now naming the version);
   * a worker that stops (`fatalError`): measured on 4.34.1, 4.8.0 and 4.3.0 — every one reports a module
     whose imports do not build this way (EN3's "4.8.0 crashed on `exact?`" was this). Before: an engine
     error, a restart of the server, requests waiting for their deadline, goal requests re-sending the
     document (another `lake setup-file` each time), `waitIdle` never returning. Now: one note, no engine
     error, requests about that file answer nothing at once, `waitIdle` returns; a build (which restarts
     the engine after an import error) or Restart Engine starts it again (QA10-EN4-01);
   * a request during which the worker crashes: its feature off until the engine restarts (QA10-EN4-02);
   * a request never answered: its deadline (EN2), checked;
   * a server that exits on a request: the pending and the next requests answer at once and the exit is
     reported (checked); the bridge's one automatic restart is EN2's.

## Alternatives not taken

- **The messages in a pure module under `Ideil/Core/`**, imported by the UI core directly: it would have
  split the wording EN3 put in `Limits.lean` across two layers. The bridge passing the refusals keeps one
  place, and the UI core shows what the engine side says.
- **Changing `Workspace.toolchain?` only at the routing site** (a separate "effective toolchain" asked in
  `route`): the builds, the Lake lookups, the code-site and auto-blueprint paths read `toolchain?` too and
  would each need the same change; filling it in `find?` keeps them consistent with `lake build`.
- **Running `elan show` or `elan which lean`** to resolve the folder: it runs elan (which may go to the
  network for a channel) and the brief allows reading only.
- **Keeping the server restart on a stopped worker**: the server is fine, only the file's worker stopped;
  a restart ended every other open document's worker and, for an import failure, came back to the same
  state.
- **A crash switch-off that lasts for the project's whole session**: a crash that coincides with an
  automatic request would then switch off a feature for good; Restart Engine clears it.

## Defaults taken, pending the owner's review

1. **The banner is shown once per project per run** (not remembered across runs), as a notification;
   VS Code's Lean extension shows nothing comparable.
2. **The status tag's words**: `· Lean server` for the plain route, `· lean-beam` for Beam, `not installed`
   for a missing toolchain; no tag on IDEiL's own toolchain.
3. **A channel default (`stable`) is the newest installed release**, never resolved over the network; online
   elan would first install a newer release if one exists, so the two can differ until it is installed.
4. **`ELAN_TOOLCHAIN` is honoured first**, as elan does. The pty harness sets it for loose files, so a pty
   test of a project without `lean-toolchain` unsets it.
5. **A request that crashed the worker switches its feature off until Restart Engine**, with one message.
6. **No `lean-toolchain` and elan names a toolchain that is not installed: nothing starts** (decision 88),
   unlike a `lean-toolchain` naming a missing toolchain, which keeps EN2's fallback to IDEiL's Lean with a
   warning.
7. **The kernel and check items of a project on a missing toolchain name that toolchain**
   (`kernel: cpp (Lean v4.99.0)`) although IDEiL's own Lean runs it; the tag says `not installed`.

## Measured

Engine-suite lanes (`tests/engine/run.sh`, EN4 block), each passing: `elandefault` 16/0 (three scratch elan
homes on a project in `/tmp`; the 4.34.1 default's server reports the file's type error), `oldtcstop` 18/0
(4.34.1, 4.8.0, 4.3.0: a stopped worker said once, the code actions answered in 0 ms, no engine error).
Before the change the same probe on 4.8.0 waited 300 s for the file and 20 s for each request (its
deadline in the probe).

## Not verified

- Lean 4.36 with Beam on a project without `lean-toolchain` (the route is the same as a named one).
- A real worker crash caused by a request (the fake server covers it); a real `fatalError` from a stack
  overflow during elaboration.
- elan's own answer for a channel when online (IDEiL never asks).
