# RV-EN, reviewer B: the external engine routes, their hardening and messages, elan's default, the shared-runtime worker

Reviewed: the code of EN1, EN2, EN3, EN4 and EN9 as it stands at `9511aa0f`. Lens: evidence and
structure. Runs were made from the built copy `/Users/eric/Github/IDEIL-wt-qa` at `1e100b1b`, which
contains `9511aa0f` and has no change to any of this track's files since it. Every run used a scratch
home (`scripts/home-isolate.sh`, `ELAN_HOME` kept, the 4.35.0 `bin` first on `PATH`). Nothing was
downloaded and nothing was built in the shared copies. Scratch files were under `/tmp/rev-rv-en-*`.
No process I started is still running.

## Verdict: sound with changes

The track does what its hand-backs say on the main paths, and I confirmed those paths by running:

* both routes answer the editor's requests: Lean 4.34.1's plain server, and 4.36.0-rc2 with
  lean-beam, including structured goals, `Try exact?` and the scratchpad;
* every request has a deadline;
* elan's choice is read, never run;
* the shared-runtime worker checks the runtime libraries, keeps the verdict and falls back.

There are two P2 defects:

* A project on another toolchain can end up checked, and its imports built into the project's own
  `.lake`, by IDEiL's Lean 4.35.0 worker. This happens whenever `LEAN_SYSROOT` is set, which
  IDEiL's own error message tells users to do (B1, ran).
* EN4's "switched off until Restart Engine" blames requests that crashed nothing, and the healthy
  feature then stays off for the whole project (B2, reproduced in the terminal UI).

The other findings are P3.

## Findings, most serious first

### B1 (P2, EN2/EN4): the external server inherits `LEAN_SYSROOT` and `LEAN_WORKER_PATH`, so a project on another toolchain runs IDEiL's 4.35.0 worker, which builds the project's imports with the wrong Lean

* **Where:** `Ideil/Project/Engines.lean:220-224` (the server's `env` holds only `LEAN_PATH` and
  `LEAN_SRC_PATH`) and `Ideil/Engine/External.lean:527` (`env := st.cfg.env`; everything else is
  inherited from IDEiL's process).
* **What:** Lean's watchdog picks the program for its file workers as follows: `$LEAN_SYSROOT/bin/lean`
  when `LEAN_SYSROOT` is set, `LEAN_WORKER_PATH` when that is set. This is `findWorkerPath` in
  `Lean/Server/Watchdog.lean`, the same in 4.8.0 and 4.34.1. IDEiL honours `LEAN_SYSROOT` for its
  own toolchain (`Ideil.Rt.findSysroot`, rule 1), and its message `Ideil.Rt.sysrootMissing` tells
  the user to set it. The external engine passes it through to the server of every other toolchain.
  `Ideil/Project/CodeSite.lean:171` and `Ideil/Project/AutoBlueprint.lean:372-373` already set
  `LEAN_SYSROOT` explicitly for their children on other toolchains; the external engine does not.
* **Scenario (ran):** `LEAN_SYSROOT=~/.elan/toolchains/leanprover--lean4---v4.35.0`, then
  `ideil-engine --engine external --diags` on a copy of `tests/fixtures/oldtc` (it names v4.34.1).
  * `ps` showed `…/v4.34.1/bin/lean --server` with the child
    `…/v4.35.0/bin/lean --worker file:///private/tmp/rev-rv-en-oldtc/Oldtc/Nav.lean`.
  * The file's only diagnostic: `1:1-1:1 error: failed to read file '…/v4.34.1/lib/lean/Init.olean',
    incompatible header`.
  * The 4.35.0 worker's `lake setup-file` built the import `Oldtc.Outline` into the project:
    `.lake/build/lib/lean/Oldtc/Outline.olean` was written with the header `olean … 4.35.0`.
* **Consequence:**
  * Every file of every project on another toolchain shows a header error.
  * The worker overwrites the project's build artifacts with another Lean. The package's own
    `toolchainProblem?` refuses builds for exactly this reason ("would rebuild every package with
    it").
  * In a project with built dependencies, the dependencies' artifacts would be rebuilt too. For a
    Mathlib-based project that means a long rebuild, or a fresh cache download. This last part
    follows from Lake's toolchain trace; I did not run it on a large project.
* **Direction:**
  * Spawn the server (and `lake env printenv` in `lakeServerEnv`) with `LEAN_SYSROOT` set to the
    route's own toolchain root, or unset, and with `LEAN_WORKER_PATH` unset.
  * Also unset an inherited `LEAN_PATH` and `LEAN_SRC_PATH` on the `own` and `missing` routes, and
    when `lakeServerEnv` gives nothing.
  * Add an engine-suite row that runs a plain-route project with `LEAN_SYSROOT` pointing at 4.35.0
    and checks the worker's binary.
  * The Build panel's `lake` by full path probably inherits the variable the same way (outside this
    track, not checked).

### B2 (P2, EN4): a request is blamed for a crash whenever the *current* document is stopped when the request ends, so a healthy feature is switched off for the whole project until Restart Engine

* **Where:** `Ideil/Engine/External/Nav.lean:84` (`crashedNow` reads `currentDoc?`), `:93`
  (`crashedDuring`), and `:123` (after any timeout or error answer, `switchOffCrashed`).
* **What:** `ask` checks only that the then-current document was not stopped when the request was
  sent. When the request ends with `.timeout` or any `.error`, it waits up to 300 ms for "the
  current document is crashed". The current document may by then be another tab. The request may
  also simply have waited behind elaboration, and the fatal report may have nothing to do with it.
* **Scenario (ran, terminal UI under the pty harness, `/tmp/rev-rv-en-pty/repro_crash_attribution.py`):**
  * The project is on Lean 4.34.1. `P/B.lean` imports `P/Broken.lean`, which has an error, so B's
    worker reports `fatalError` ("The Lean v4.34.1 worker for this file stopped…").
  * `P/A.lean` starts with `#eval IO.sleep 20000`.
  * F4 (hover) on `target` in A's `#check target`, then Ctrl-PgUp back to B.
  * When the hover's 5 s deadline passed, the message line read: "Hover is off until the engine
    restarts: it crashed the Lean v4.34.1 worker for this file".
  * Once A was checked, F4 on the same spot gave only "No hover information".
  * Control, the same steps without the switch to B: F4 then showed `target : Nat`.
* **Consequence:**
  * In a project where one module has an error, every file that imports it has a stopped worker,
    so tabs like B are common.
  * Any hover, light bulb, completion or rename that is pending when the user moves to such a tab
    turns that feature off for every file of the project.
  * The message wrongly says the feature crashed the worker.
  * The same happens when a worker crashes for an unrelated reason (a stack overflow in the user's
    code) while a request is pending.
  * EN4's test does not cover this: its fake server crashes the worker on the request itself, and
    answers -32603, not the watchdog's -32902 or -32901.
* **Direction:**
  * Attribute a crash only to a request about the document whose worker stopped: capture `d.uri` at
    send time and compare it with the uri of the `fatalError` progress.
  * Attribute it only when that request's own answer is the watchdog's `workerCrashed` (-32902) or
    `workerExited` (-32901), never on a timeout.
  * Add fake-server tests: a fatal report on another document while a request is pending, and a
    worker that crashes after an edit (not after the request).

### B3 (P3, EN3/EN4): Beam's own requests skip the stopped-worker guard; a goals request re-sends a crashed document and restarts its worker over and over

* **Where:** `Ideil/Engine/Beam.lean:112-115` (`goalsPrev` calls `callDoc … (recover := true)` with
  no `crashed` check), `:171-175` (`sorrySites`) and `:179-183` (`runAt`).
* **What:** EN4 added `if crashed then return none` to `External.goalsAt`, `symbols` and `Nav.ask`,
  so requests about a stopped file answer at once. On the Beam route the infoview first asks
  `goalsStructuredAt`, which is Beam's `goalsPrev`, and that path has no such check.
* **How the watchdog behaves:** In Lean 4.36's `Watchdog.lean` (`tryWriteMessage`), a request for a
  crashed worker is queued and never forwarded, and only a `didChange` restarts the worker. So the
  goals request runs into its deadline. `recover` then calls `resend`, which sends a `didChange`,
  which restarts the worker. The worker crashes again when the crash is deterministic. `resend`
  has cleared `crashed`, so the note "stopped with a fatal error" comes again. Beam's code actions
  (`todo`) and the scratchpad (`runAt`) each wait out their deadline as well.
* **Scenario:** a 4.36 project file whose `#eval` overflows the stack. Every cursor move with the
  infoview open re-elaborates the file, at most every `recoverEveryMs`, and repeats the note.
* **Evidence:** read. Settling run: the `beam436` lane with such a file, counting `lean --worker`
  restarts while goals are asked. I did not provoke a real worker crash, so as not to write crash
  reports into the user's `~/Library/Logs`.
* **Direction:** in `Beam.goalsPrev`, `goalsAfter`, `sorrySites`, `runAt` and `evalScratch`, return
  at once when the current document is `crashed`, as `External.goalsAt` does.

### B4 (P3, EN9): the launcher honours an inherited `DYLD_LIBRARY_PATH`, so the worker can run on a runtime other than the one the check verified; its header says the opposite

* **Where:** `c/ideil_engine_rt.c:8-9` ("its loads read no DYLD_* variable") and `:25`
  (`dlopen(path, …)`). The worker inherits IDEiL's whole environment
  (`Ideil/Project/Engines.lean:299`, `Supervised.create` without `env`).
* **What:** `man 3 dlopen`: a path with a slash is first looked up by its leaf name in
  `$DYLD_LIBRARY_PATH`. The launcher is ad-hoc signed with no hardened runtime
  (`flags=0x20002(adhoc,linker-signed)`), so dyld honours the variable.
* **Scenario (ran):** `DYLD_LIBRARY_PATH=/tmp/rev-rv-en-dyld DYLD_PRINT_LIBRARIES=1 ideil-engine-rt
  <4.35.0 lib/lean> libideil_engine.dylib --runtime-pins`. dyld loaded
  `/private/tmp/rev-rv-en-dyld/libleanshared.dylib`, a clone placed there, not the checked
  `~/.elan/…/lib/lean/libleanshared.dylib`.
* **Consequence:**
  * IDEiL started from a shell where `DYLD_LIBRARY_PATH` names another Lean build runs the engine
    library on that runtime even though the check passed. A Lean developer is the likely case.
  * Decision file section 2 rejects `DYLD_*` designs because "a search path finds whatever is there
    first instead of the file that was checked". The chosen design has that property under an
    inherited variable.
  * This is not a new security boundary; the decision file already says the check is not one.
* **Direction:** start the worker with `DYLD_LIBRARY_PATH`, `DYLD_FALLBACK_LIBRARY_PATH`,
  `DYLD_FRAMEWORK_PATH` and `DYLD_INSERT_LIBRARIES` unset (`env` entries with `none`), and correct
  the comment and the decision file.

### B5 (P3, EN4): elan's override for a parent folder is missed when the project is opened through a symbolic link, so IDEiL picks a different toolchain than elan

* **Where:** `Ideil/Project/ElanToolchain.lean:204-208`. Only an override recorded for the folder
  itself is re-keyed from its real path to the spelling as opened. The walk at `:172-175` compares
  each ancestor by the opened spelling.
* **Scenario (ran):** `ideil-engine-test --toolchain-route` under a scratch elan home with
  `default_toolchain = v4.34.1` and an override for `/private/tmp/rev-rv-en-elan/parent` (elan
  records real paths) naming v4.8.0.
  * Opened as `/tmp/rev-rv-en-elan/parent/p`: `toolchain leanprover/lean4:v4.34.1`, `origin elan
    elan's default`.
  * Opened as `/private/tmp/…/parent/p`: `toolchain leanprover/lean4:v4.8.0`, `origin elan elan's
    override for /private/tmp/rev-rv-en-elan/parent`.
* **Consequence:** under a symlinked path (`/tmp`, or a user's linked folders), the engine and the
  builds use another Lean than `lake build` in a terminal. Decision 88 exists to avoid exactly
  that: rebuilding with a different toolchain.
* **Direction:** walk up from the canonical path, which elan uses, or try both spellings at every
  level. Add a pure check with a symlinked parent.

### B6 (P3, EN3): the engine CLI still refuses every navigation request on the external engine, and the engine suite asserts the refusal

* **Where:** `EngineMain.lean:610-617` (with `--engine external`, any of `--hover/--def/--refs/
  --rename/--tokens/--complete/…` prints `unavailable`; the comment reads "the external engine has
  none of the editor features but `--symbols`"), and `tests/engine/run.sh:378-386`, which counts
  seven passes for that output.
* **Scenario (ran):** `ideil-engine --engine external --hover 5:14` and `--def 5:14` on
  `/tmp/rev-rv-en-oldtc/Oldtc/Nav.lean` both print `unavailable`. EN3's probe answers both at the
  same spot (`PASS hover at 5:14`, `PASS definition at 5:14`).
* **Consequence:** the comment states a wrong contract. The suite's rows pass only while the tool
  is wrong, and would fail when it is fixed. The CLI, the engine suite's main tool, cannot reach
  EN3's requests.
* **Direction:** keep the refusal only for the features that need IDEiL's own engine (`--audit`,
  `--decl-status`, `--hover-goal`). Turn the run.sh rows into real answers, or drop them since the
  `--external-nav` probe covers them.

### B7 (P3, EN2/EN4, recorded default with an unrecorded consequence): the `missing` route runs IDEiL's server in the project's root, so Lean's worker builds the project with IDEiL's toolchain

* **Where:** `Ideil/Project/Engines.lean:214-216` (`.missing t` uses IDEiL's `lean`, and the
  working directory is the root when no dependency is missing).
* **What:** B1's run shows what a 4.35.0 worker does in a project that names another toolchain:
  its `lake setup-file` builds the imports with 4.35.0 into the project's `.lake`. On this route
  that happens by design.
* **Scenario:** a project that names a toolchain which is not installed, with its dependencies
  present.
* **Consequence:** the server's worker does what `toolchainProblem?` forbids the builds to do.
  EN4's decision lists the asymmetry with `unresolved` (default 6) but not this consequence.
* **Evidence:** the mechanism was shown by running (B1); this route itself was not run.
* **Direction:** for the owner's review of that default: run the fallback server where no lakefile
  is (as for missing dependencies, cwd `/`), or start nothing as for `unresolved`.

### B8 (P3, EN2): answers and re-sends use document snapshots older than what is on the wire

* **Where:** `Ideil/Engine/External.lean:297-298` (`callDoc` retries `contentModified` with `d'`
  but returns only the reply) and `:274-281` (`resend` sends `d.raw` from a snapshot taken before
  it allocates the version, while `modifyDoc` records the current text under that version).
* **What and consequence:**
  * After a retry, every caller converts the answer with the pre-retry text: `Nav.hoverAt`,
    `completionsAt`, `renameAt`, `codeActionsAt`, `semanticTokens`, `symbols`, and Beam's
    `sorrySites`. The editor drops rename and code-action answers by op epoch and `editGen`, so
    the visible harm is small, but the retry can never produce an answer its caller uses
    correctly.
  * If an edit lands inside `resend`'s window, the server ends with the old text at the newest
    version while IDEiL believes it holds the new text. Lean 4.36's watchdog applies any version
    (`handleDidChange` has no version check). Diagnostics for the old text are then shown as
    current until the next edit. The window is very short.
* **Evidence:** read.
* **Direction:** have `callDoc` return the `DocInfo` it used; in `resend`, take the text inside the
  same `modifyGet` that sets the version.

### B9 (P3, EN2, suspect): writes to the server have no bound and run under the lock the reader also needs; a server that stops reading leaves the op stuck and Restart Engine unreachable

* **Where:** `Ideil/Engine/External.lean:226-230` (`send`: a blocking `Fd.writeAll` under
  `Client.writeLock`), `:435` (the reader thread answers the server's requests through `send`),
  and `Ideil/UI/EngineBridge/Poll.lean:329` (a restart waits for `!opBusy`).
* **What:**
  * A full-text `didChange` larger than the pipe, sent to a server that has stopped reading,
    blocks the op task forever while it holds the write lock.
  * Restart Engine and every later op wait for `opBusy`.
  * The reader thread then blocks on the same lock the next time the server sends a request.
    Lean 4.36 sends `workspace/semanticTokens/refresh` every 2 s while a token answer is
    incomplete (`SemanticHighlighting.lean`). That closes a cycle with a server whose own output is
    full.
* **Settling run:** in the terminal UI, SIGSTOP the `lean --server` of a project file larger than
  64 KiB, type, then Restart Engine.
* **Direction:** never write from the reader thread under the writers' lock (queue the replies);
  bound the write (a writer task with a deadline that kills the server); let Restart Engine kill a
  server whose op is stuck.

### B10 (P3, EN2): a per-project pool key also covers the documents of a nested project, so the outer project's server outlives its last tab

* **Where:** `Ideil/Engine/Pool.lean:115-119` (`covers` matches every document below the root,
  including a nested workspace's, whose key is its own root).
* **Scenario:** a 4.36 project with a separate nested Lake project, for example a blueprint
  folder that the outer workspace does not include. Close every tab of the outer project while a
  nested-project tab stays open. `unheld` does not list the outer member, so its server keeps
  running, with no document, until the nested tabs close as well.
* **Evidence:** read.
* **Direction:** have `covers` take the member's own documents (`DocMember.docs`) or the documents'
  pool keys rather than a path prefix.

### B11 (P3, EN2/EN4): docstrings that state a wrong contract

* `Ideil/Project/Engines.lean:80-82` (`Route.own`: "the external engine runs IDEiL's `lean`"). For
  a project whose `lean-toolchain` names 4.35.0, `createExternal` runs `lean` from `PATH`
  (`:206-207`), whichever program that is. A Finder-launched app has no `lean` on `PATH`.
* `Ideil/Engine/External.lean:41-44`, the module docstring:
  * "on Lean 4.8, also imports that `lake setup-file` could not build". EN4 measured the same on
    4.34.1 and 4.3.0, and 4.36's `FileWorker.lean:236` sends `fatalError` for any fatal header
    snapshot.
  * "requests about it answer nothing at once (the worker answers none)". For a failed import the
    worker stays alive and does answer; only a real crash leaves requests unanswered.
* `Ideil/Engine/External/Nav.lean:41-44`: the switch-off contract ("a request during which the
  server's worker for the file crashed") is narrower than what the code does (B2).
* **Evidence:** read, plus the 4.34.1/4.36 sources in the installed toolchains.
* **Direction:** reword them to what the code does once B2 is settled.

### B12 (P3, EN3/EN4): Lean quality

* `Ideil/Engine/External/Nav.lean:450-458`: `remapTypes` is new pure code with a `while` loop;
  `for i in [3:out.size:5]` does it.
* `:213`: `hoverMarkdown` is `partial`; a measure on the `Json` would do.
* `Ideil/UI/State/Engine.lean:132-133` with `Limits.ownEngineRefusals`: the UI core looks refusals
  up by display-name strings ("Comparator: Audit", "Hover in the goals"). A rename on one side
  silently drops the refusal.
* `Limits.unavailableText?` (`Limits.lean:45-47`) classifies errors by a text prefix. That is
  stringly-typed state; an inductive key, or a dedicated error constructor, would let the compiler
  check it.

## What the status files claim: confirmed and not confirmed

**Confirmed by running** (at `1e100b1b`):

* `ideil-engine-test --external`: 120 passed, 0 failed. EN4 recorded 116; four checks were added
  since.
* `ideil-engine-test --shared-runtime`: 21/0.
* `ideil-engine --runtime-check`: 84.5 ms the first time, 0.0 ms from the kept verdict. EN9
  recorded 88-91 ms and 0.0.
* `--runtime-pins`: the five libraries.
* `ideil-fuzz --target lsp-frames`: FUZZ PASS. It drives both `readLspBody` and `FrameReader`.
* EN3's navigation probe on a 4.34.1 copy (plain route): 9/0 for hover, definition, completion,
  rename, tokens, code actions (`exact?`'s Try this), no structured goals, and the scratchpad's
  message.
* EN3's navigation probe on a 4.36.0-rc2 copy (Beam): 8/0 and 2/0 for hover, definition,
  completion, rename, tokens, structured goals with removed marks, the scratchpad over `runAt`, and
  `Try exact?` over `todo` + `runAt`.
* EN4 in the terminal UI: the route tag `[v4.34.1 · Lean server]`, `kernel: cpp (Lean v4.34.1)`,
  `check: n/a (Lean v4.34.1)`, the one-time banner, and "stopped with a fatal error" for a 4.34.1
  file whose import does not build.
* EN4's elan resolution under a scratch elan home: the default gives route plain, and an override
  is honoured when the path is canonical (B5 for the other case).
* EN2: a restart of the external engine (CLI `--scenario`, 4.34.1) leaves no `lean` server or
  worker behind.

**Confirmed by reading:**

* Every request goes through `call` with a deadline and `$/cancelRequest`.
* LSP error codes are kept; `contentModified` is retried once; a dead server is refused at once.
* Server requests that arrive before `initialized` are answered after it (QA10-EN2-01).
* Versions come from the engine's own counter.
* Header lines are capped at 64 KiB and bodies at 256 MiB; a cut header gives `none`
  (QA10-TR10-01).
* The editor starts the external and supervised engines only through `createEngine`, after the
  trust check.
* No project content can name a path for the toolchain: both the file origin and elan's origin go
  through `toolchainDir?`, the function TR12 proved one path component. It is the function
  `toolchainBin?` calls.
* Beam's plugin path stays inside the toolchain folder.
* `ElanToolchain` only reads files.
* The `unresolved` route starts nothing, and builds refuse it.
* The shared-runtime worker: the verdict is keyed per path, size and modification time;
  `findShared` looks only beside the program; exit 70 before `hello` falls back to the built-in
  engine with one message.
* The lanes skip a toolchain that is not installed, and no fixture has dependencies, so nothing is
  fetched.

**Not confirmed** (not run):

* The engine-suite lane counts: beam436, oldtclsp, oldtc48, oldtc43, elandefault, oldtcstop,
  plugins, runtime, and run.sh 403/0. `run.sh` is not among the executables I may run; I ran
  subsets of their probes.
* The elab-parity and memory-gate ratios (EN2, EN9).
* The GUI flows `nav_external` and `other_toolchain`.
* The unit, stub and pty suite counts and the `qa.sh --quick` passes.
* EN9's bundle checks and manifests.
* EN1's probe evidence.

## Not covered

* EN1's probe script and evidence (research only; its contract was read in the decision file).
* EN9: an in-depth race analysis of `Supervised.Fallback` (its test passes); `bundle-app.sh`,
  `build-manifest.py`, `product-check.sh`; `LakeReuseProbe`; `Embedded/Plugins.lean`; the plugin
  fixture's crash file.
* EN2: the `elab-parity.sh` changes; `ExternalProbe.lean` and `R6B3Client.lean` in detail.
* EN4: the `Diff`/`RunDiff`/`RunInfoview`/`State.Record` changes beyond the refusal lookups; the
  GUI flow script.
* EN3: `serverRefsOf` and `textOf` read whole files named by the server, once per answer (not
  measured on Mathlib-sized answers).
* Outside the track: AutoBlueprint's and SiteGenerator's uses of the shared-runtime launcher and
  their trust gates (BP packages); the Build panel's `lake` with an inherited `LEAN_SYSROOT` (same
  root cause as B1).

## Third parties

Nothing to report.
