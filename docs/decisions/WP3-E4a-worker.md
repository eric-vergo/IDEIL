# WP3-E4a: engine worker protocol and the supervised engine core

Status: accepted (E4a)

Design: docs/plan3/engine.md §5.1. This file records the probe result and where the
implementation had to choose or differs.

## SIGPIPE probe (first task)

`Rt.IO.spawn` of `/usr/bin/true` (macOS has no `/bin/true`) with piped stdin, `Child.wait`,
then `Fd.writeAll` of 6 bytes to its stdin, in a throwaway `lean_exe` linked like the IDE:

    child exited 0
    IO.Error: resource vanished (error code: 32, broken pipe)
    parent alive

The Lean runtime already ignores SIGPIPE, so a write to a dead worker comes back as an
`IO.Error` (EPIPE). **No `c/ideil_sig.c`**, no lakefile or PURITY change.
`Supervised.writeLine` catches the error, marks the connection dead and leaves the crash
message to the reader (EOF), which has the exit code. The worker does the same in the other
direction: a failed write to stdout (the parent died) exits 0.

## Protocol (`Ideil/Engine/Protocol.lean`)

- One JSON object per line (`Json.compress`); parent → child `{"id":n,"req":<Req>}`
  (`ReqMsg`), child → parent `{"id":n,"resp":<Resp>}` or `{"notify":<Notify>}` (`Msg`, with a
  hand-written `ToJson`/`FromJson`; everything else is `deriving ToJson, FromJson`).
- `Req` has one constructor per current `Engine` field except `status`, `diagnostics` (pushed)
  and `elabResult` (environments are never serialised; `Supervised.elabResult := pure none`).
  `goalsStructuredAt` carries `spans : Bool`, which the worker ignores until E2a adds the
  parameter to `Engine`.
- `WireTokens` flattens tokens to `[line, col, len, kindIdx]*`.
- **Deviation: `Notify.status` and `Notify.diagnostics` carry `seq`**, the number of
  mutations (`openDoc`, `update`, `restart`) the worker had applied when it read the state.
  The parent counts the mutations it sent on each connection and drops older pushes.
  Without it, a `busy = false` pushed for the previous version could arrive after the parent
  set `busy := true` on `update`, and the UI would show idle while the new version is still
  elaborating (External filters `fileProgress` by document version for the same reason). The
  worker reads `seq`, status and diagnostics, then `seq` again, and pushes nothing that round
  if a mutation slipped in between.
- The worker pushes changes from a 50 ms poller (diagnostics at most every 100 ms while
  busy) **and, forced, right before every response**, under the same stdout mutex. So when
  `waitIdle` answers `true`, the parent's mirrors already hold the final diagnostics and
  `busy = false`. That ordering is what makes the CLI outputs byte-identical to embedded.
- `Types.lean`: `deriving Lean.ToJson, Lean.FromJson` on every type the protocol carries
  (E1a's `deriving instance … for Pos, Range, Severity` line is gone). `EngineStatus` also
  gained `BEq` (the worker compares it with the last push) and `note? : Option String := none`.

## Worker (`Ideil/Engine/Worker.lean`, `ideil-engine --serve`)

- `Worker.Args` / `parseArgs` / `Args.toList`: `--search-path`, `--dynlib`, `--src-root`
  (repeatable), `--skip-kernel-tc`, `--interp`, `--goal-timeout MS`. The parent resolves the
  Lake project once (`createSupervised`, same code as `createEmbedded`), so the worker never
  runs Lake itself.
- Mutations run inline on the reader thread (in order); queries run in dedicated tasks.
- Process exit and the pid are passed in from `EngineMain` (`IO.Process.exit`/`getPID`), so the
  module stays off the purity grep. `Worker.serve` exits on `shutdown` (after the answer), on
  stdin EOF (the parent died: no orphan workers) and on `IDEIL_FAULT=worker-exit-on-goals`
  (exit 3 on the first `goalsAt`).
- The CLI's supervised worker gets no `--interp`, the same as the CLI's embedded engine, which
  leaves `interpDisplay` off. `createSupervised (interp := true)` is the editor's default.

## Supervised (`Ideil/Engine/Supervised.lean`)

Structure as in `External.lean`: `Conn {gen, child, stdin, alive, seq, exitCode, stderrDone,
hasDoc}`, `State` with `pending` promises, `writeLock`, mirrors (`busy`, `progressLine`,
`workerError`, `diags`), `stderrTail` (last 20 lines), `lastError`, `note`, `rssMb`; reader,
stderr and waiter tasks per connection. `request`/`await`: a timeout drops the promise, and
a late answer is ignored. Query timeout: `2 × goalTimeout + 2 s` (the embedded engine can
wait once for the processor hand-off and once for the request). `waitIdle t`: `t + 2 s`.

- Reader EOF on the current connection: waits ≤ 1 s for the exit code and the end of stderr,
  then `lastError := "worker exited (exit code N): <stderr tail>"`, `busy := false`, fails
  every pending request (their fields answer the default).
- `status.lastError` = the supervisor's own error, else the worker's. Label
  `supervised (pid N)` plus ` rss=NM` once the watchdog measured it. `note?` is one-shot:
  `status` returns it once and clears it.
- **Respawn = memory reclaim.** `restart`, header changes and the watchdog kill the worker,
  start a new one and replay the current document (`openDoc`, then `update` to the current
  version if it is not 0, so `Tokens.version`/`DeclStatuses.version` keep matching the
  editor's version). **Addition:** an `openDoc` on a worker that already has a document
  respawns as well, because a fresh processor imports again in-process (tab switch, project
  rebuild; WP2-F1a lists both as leak sources). The first `openDoc` uses the worker that
  `create` started.
- Header policy: `IDEIL_WORKER_RESPAWN_ON_HEADER` (default on, `0` disables). It compares
  `Protocol.importKey`: the header's words (`module`, `prelude`, `public`/`private`/`meta`,
  `import`, `all`, module names on each `import` line) with comments and layout dropped. A
  comment or whitespace edit in the header does not respawn.
- RSS watchdog: `IDEIL_WORKER_RSS_POLL_MS` (default 3000; `0` disables the task),
  `ps -o rss= -p <pid>` through `Rt.IO.run` (2 s timeout); above `IDEIL_WORKER_MAX_RSS_MB`
  (default 4096) and idle → respawn with `note? := "worker restarted at N MB"`. Superseded by
  F-2 (`WP3-F2-fixes.md`): growth over a per-worker baseline, never during a request,
  rate-limited, plus the stuck-worker rule. All mutations
  go through `mutLock`, because the watchdog respawns from its own thread.
- Worker executable: `IDEIL_WORKER_EXE`, else `ideil-engine` next to `IO.appPath`, else on
  `PATH`; none → `findWorker` throws (and `createSupervised` with it). A spawn failure inside
  `create` throws too; later spawn failures (restart) go to `lastError`.
- `shutdown`: `Req.shutdown`, wait ≤ 2 s for the answer, detach, wait ≤ 2 s for the exit,
  then SIGKILL; the watchdog stops.

## CLI and tests

- `ideil-engine --engine supervised` works in every mode that `embedded` does (diags, goals,
  scenario and all feature modes); `--check`/`--kernel-check`/`--export` stay embedded (they
  need `elabResult`, see below). `ideil-engine` is now a `@[default_target]`.
- `tests/engine/run.sh`: diags/goals/scenario loops run `embedded supervised external`;
  supervised is checked against `.expected` and against embedded. The feature section
  (hover, goals2, def, refs, complete, rename, symbols, tokens, decl-status) runs embedded and
  supervised, checking each against `.expected` and against each other. The Lake project
  section runs supervised too (diags, goals, and `--def` across modules compared with
  embedded). New checks: the worker crash test (`IDEIL_FAULT=worker-exit-on-goals` → exit 2,
  `worker exited (exit code 3)`) and a missing worker (`IDEIL_WORKER_EXE` pointing at nothing
  → exit 2).
- `LeanTests/Engine.lean`: JSON round trips for every `Req`, `Resp`, `Notify` constructor
  (bare and in `ReqMsg`/`Msg`), `WireTokens ↔ Tokens`, `importKey` (comments, layout,
  `public import`, `import all`, several modules on one line, the first command ending the
  header).

## Left for E4b (and later packages)

- **Fields not forwarded yet**: `kernelCheck`, `verify` (do not exist yet; E4b adds them to
  `Engine`, `Embedded`, `Req` (`kernelCheck`, `verify checker timeoutMs`), `Resp` (`kernel`,
  `verdict`), `Worker.query` and `Supervised`); `auditDecls` (E1b, not merged when E4a
  finished: `Req.auditDecls`, `Resp.audit`); `hoverGoalTerm` (E2b), `codeActionsAt` (E3); the
  `spans` argument of `goalsStructuredAt` (E2a: pass it through in `Worker.query` and in
  `Supervised`). Each is one `Req`, one `Resp`, one `Worker.query` case and one `Supervised`
  line.
- The bridge: `EngineKind.supervised` is UI-side (`Ideil/UI/EngineBridge.lean`), so E4b adds
  the kind, `createEngine .supervised → Project.createSupervised (skipKernelTC := …)`, the
  fallback to embedded when `createSupervised` throws, the guard rules, `status.note?` →
  message, and the default switch in both mains.
- Bundling: `scripts/bundle-app.sh` must copy `ideil-engine` into `Contents/MacOS` (that is
  where `findWorker` looks first, next to `IO.appPath`); `mac-smoke.sh` should check it.
- `--header-cycles` memory check and the pty scenarios 46/47.
