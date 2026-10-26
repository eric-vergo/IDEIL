# WP3-E4b: kernel/verify behind the engine, supervised as the default engine

Status: accepted (E4b)

Design: docs/plan3/engine.md §5.2 (the plan names this file `WP3-E4-supervised.md`; the
package brief named it `WP3-E4b-supervised-default.md`, which is what exists). E4a's
decisions (protocol, worker, `Supervised`) are in `WP3-E4a-worker.md`.

## Kernel data and the two new engine fields

- `Ideil.Kernel.Route.{Mode, KernelError, Outcome}` and `Ideil.Kernel.Verify.{Checker,
  Outcome, Verdict}` moved into `Ideil/Engine/Types.lean` (an `-- E4b begin/end` block that
  closes `Ideil.Engine`, opens the two kernel namespaces, and reopens it before `Engine`).
  Same fully qualified names; `Route.lean`/`Verify.lean` keep every function (`Mode.name`,
  `Checker.parse?`, `check`, labels, ...). All derive `BEq, Inhabited, Repr, ToJson, FromJson`
  (`BEq` is new on `KernelError`, `Outcome`, `Verdict`).
- **Addition: `ToJson`/`FromJson UInt32`** (in `Types.lean`): the toolchain only has them for
  `UInt64`, and `Verdict.code : Option UInt32` crosses the wire. The JSON is the number;
  `FromJson` rejects values ≥ 2^32.
- `Engine.kernelCheck : IO (Option Kernel.Route.Outcome) := pure none`,
  `Engine.verify : Kernel.Verify.Checker → (timeoutMs : Nat) → IO (Option Kernel.Verify.Verdict)
  := fun _ _ => pure none`. `Embedded` implements both on its own `elabResult` (`none` while the
  version is not fully reported), so `Embedded.lean` imports `Ideil.Kernel.{Route,Verify}`.
- Engine field checklist: `Req.auditDecls | kernelCheck | verify checker timeoutMs`,
  `Resp.audit | kernel | verdict`, three `Worker.query` cases, three `Supervised` fields.
  `auditDecls` uses the query timeout (`2 × goal timeout + 2 s`); `kernelCheck` waits up to
  `IDEIL_WORKER_KERNEL_TIMEOUT_MS` (new, default 600000; the lean4lean replay of a big file is
  minutes), `verify` waits `timeoutMs` plus that (the export runs before the checker's own
  timeout starts). JSON round trips for every new constructor are in `LeanTests/Engine.lean`
  (including a `Name` with `«»`, `code = 2^32 - 1`, `failingDecl?`).

## Bridge

- `startCheck` → `eng.verify cfg.checker cfg.checkTimeoutMs`; `none` → `check: n/a (<kind>)`
  where `<kind>` is the tab's engine kind name (not `eng.status.label`: calling `status` from
  the check task would consume the one-shot `note?` meant for `poll`). It keeps E1b's
  `verdictAnswer.set`. Before E4b an embedded engine without an environment answered
  `check: error`; the check only starts on an idle engine, so this is a race-only change.
- `startRoute` → `eng.kernelCheck`. The kernel route, the on-open check and the `kernel:
  lean4lean ⟳` badge now run for every engine except `external` (they were `== .embedded`).
  The worker is started with `--skip-kernel-tc` when `cfg.kernel.skipsCpp`, as the embedded
  engine is.
- `EngineKind.supervised` (`name`/`parse?` "supervised"); `createEngine .supervised` =
  `Project.createSupervised path (skipKernelTC := cfg.kernel.skipsCpp) (interp := true)` (the
  worker inherits `IDEIL_INTERP`).
- **Fallback**: when `createSupervised` throws (no worker executable, spawn failure), `openOp`
  creates the embedded engine, tags it `.embedded`, and sets
  `Shared.supervisedFailed := some (some msg)`. `poll` shows `Supervised engine unavailable
  (<first line of the error>): using the embedded engine` once and switches the tab's kind to
  embedded; later tabs asking for supervised get embedded without retrying (`effKind`), so a
  missing worker costs one message, not one per tab switch.
- `guardEngine`: for `supervised` no import cap and no `warn` message; the line-count guard and
  an explicit `IDEIL_EVAL_GUARD=external` still apply. The foreign-toolchain rule is unchanged
  (it lives in `Project.createSupervised`, a copy of `createEmbedded`'s). The `poll` import-cap
  switch still tests `loc.kind == .embedded`, so it applies to embedded tabs (including a
  supervised fallback) only.
- Auto-restart: `loc.kind != .embedded` (was `== .external`): a dead worker restarts once by
  itself after `autoRestartDelayMs`, re-armed when the engine next reaches idle cleanly.
- `status.note?` (`worker restarted at N MB`) becomes `EngineUpdate.message` once, unless the
  same poll already has a message.
- **Label**: `supervised ✓ (pid N) rss=NM` (mark first, so every `supervised ✓` match works;
  `rss=` once the watchdog measured it). `View.statusText` shows the ` (pid …` tail only when
  the whole bar fits with it and with the file name unshortened; otherwise the label is cut
  before ` (pid ` and the old rules (compact check verdict, path shortening) apply to the
  rest. Embedded and external bars are byte-identical to before.

## Default switch

- `Launch.defaultEngine = "supervised"` and `Launch.requested flag?` (flag, else
  `IDEIL_ENGINE`, an empty value counting as unset, else the default), used by both mains. The
  GUI change is that one call plus the usage string; usage strings say
  `--engine embedded|supervised|external|off`.
- `ideil-engine` was already a `@[default_target]` (E4a).
- `scripts/bundle-app.sh`: a separate block builds `ideil-engine`, copies it to
  `Contents/MacOS/ideil-engine` (where `findWorker` looks first, next to `IO.appPath`), checks it
  has no Homebrew reference and signs it before the app. `--test` additionally runs the bundled
  `ideil-engine --engine supervised --goals 3:5 ok.lean` (worker found next to itself).
  `mac-smoke.sh` records `bundle ships ideil-engine`. `docs/MAC-APP.md` has the row.

## CLI and tests

- `ideil-engine --check/--kernel-check` go through `eng.verify`/`eng.kernelCheck`: the
  in-process embedded engine by default (identical output), the worker with
  `--engine supervised`. `--export` needs the environment and stays embedded.
  `tests/kernel/run.sh` runs ok/sorry/leanchecker and the lean4lean route under supervised too
  (11 checks).
- `ideil-engine --header-cycles N FILE`: toggles `-- ` on the first `import` line N times with
  `waitIdle`, printing `cycle i: parentRss=<MB> workerPid=<pid> workerRss=<MB>` (`ps` through
  `Rt.IO.run`; the pid is parsed from the status label; `-` for embedded/external).
  `run.sh` memory section on `tests/fixtures/lakeproj/Lakeproj/B.lean`: supervised must end
  below 400 MB in the parent with 6 distinct worker pids; the embedded run is printed only.
  Measured (M-series, this branch): supervised parent 49 MB every cycle, worker ≈ 385 MB,
  6 pids; embedded 791 → 1196 → 1602 → 2007 → 2413 → 2818 MB.
- pty: scenario steps `unenv K` and `kill_child <name>` (harness); `46_supervised_default`
  (`unenv IDEIL_ENGINE`: `supervised ✓`, `kernel: cpp`, `check: con-leche ✓`),
  `47_supervised_worker_crash` (`kill_child ideil-engine` → `supervised ✗`, `engine error:
  worker exited`, then `supervised ✓` and the error message gone). `test_crash`:
  `test_supervised_runaway_eval_stopped_by_restart` (no warning; the loop uses > 1 s CPU per
  2 s; deleting the `#eval` leaves it spinning; Ctrl-R replaces the worker pid; CPU of the
  whole process tree < 1 s in 3 s afterwards: measured 0.01 s) and
  `test_supervised_stack_overflow_survives`. `test_kernel.KernelUISupervised` and
  `test_interp.InterpUISupervised` run every case under supervised (labels unchanged apart
  from the engine name). `test_engine_ui.SupervisedEngineUI` (default engine list is now
  `embedded,supervised,external`) adds `test_kill_worker_recovers`.
- Scenarios that pin `embedded ✓` already set `env IDEIL_ENGINE=embedded`; scenario runs
  default to `IDEIL_ENGINE=off` (harness), and `harness_py.App` sets no `IDEIL_ENGINE`, so tests
  that do not pin an engine now exercise supervised. `descendants()` walks the tree
  recursively, so `kill_child("lean")` and the `lean` counts still work with the extra
  `ideil-engine` level (the supervised engine itself spawns no `lean`).

## Open

- `kernelCheck`/`verify` are `none` while the worker is busy, as for embedded; the bridge
  only asks when idle.
- A worker that dies on every replay (the deep-recursion fixture) restarts once, then stays
  `✗` until Ctrl-R, the same policy as the external engine.
- QA-2 should measure open-to-idle and RSS under supervised on Rokicki/Mathlib (each respawn
  re-imports Mathlib: about 3 GB and a few seconds per header edit or tab switch).
