
## RV-EN batch 1 — verifier's verdicts (EN1, EN2, EN3, EN4, EN9 at 9511aa0f)

Ran on `/Users/eric/Github/IDEIL-wt-qa` at `1e100b1b` (a descendant of 9511aa0f; `git diff 1e100b1b 9511aa0f` over
Engines, ElanToolchain, Workspace, Setup, Trust, Rt/IO, External, External/*, EngineBridge/*, OtherToolchains, Engine
tests is empty). Every run: scratch HOME (`scripts/home-isolate.sh`, real ELAN_HOME kept, 4.35.0 first on PATH) and
`sandbox-exec` denying IP connections and DNS; nothing downloaded; no build, no GUI. Scratch under `/tmp/rev-rv-en-*`
(src, run, a1, a2, a3, a5); FIFOs removed, no process left. Lean server sources read from the installed 4.34.1, 4.8.0 and
4.3.0 toolchains (`src/lean/Lean/Server`).

| id | verdict | severity | fix |
|---|---|---|---|
| A1 | CONFIRMED (ran) | P1 | small |
| A2 | CONFIRMED (ran; UI-thread path read) | P2 | small |
| A3 | CONFIRMED (ran) | P2 | small |
| A4 | CONFIRMED (read) | P2 | small |
| A5 | CONFIRMED (ran; consequence differs on 4.34.1) | P2 | small |
| A6 | CONFIRMED (ran, scenario b; scenario a refuted) | P2 | small |

### A1 — CONFIRMED (ran), P1, small
Engines.lean:199-200 sets cwd to the workspace root whenever `missingDeps` is empty, on every route; :214-216 route
`missing` runs `<sysroot>/bin/lean --server` (IDEiL's 4.35.0) there, and Lean's file worker runs `lake setup-file` with
the lake next to it. Run: copy of `tests/fixtures/oldtc` (from git at 9511aa0f) with `lean-toolchain` =
`leanprover/lean4:v4.99.0` (genuinely not installed, so independent of A3) and `Oldtc/Uses.lean` importing
`Oldtc.Outline`. `--toolchain-route`: `route missing`, `problem cannot resolve the toolchain ... not installed`.
`--toolchain-crash .../Uses.lean 2:0`: `route missing`, 4 passed. Afterwards `.lake/build/lib/lean/Oldtc/Outline.olean`
begins `olean..4.35.0` + `eb6cafb7290e8bd5…` (= `lean --githash` of v4.35.0; v4.34.1 is `5045d005…`) and
`Outline.trace` names `…/leanprover--lean4---v4.35.0/bin/lean`. Builds (Build.lean:299, :603) and Lake lookups
(Setup.lean:568) refuse on `toolchainProblem?` in exactly this case (docstring Workspace.lean:208-211: it "would rebuild
every package"); `createExternal` does not. EN2 item 2 / EN4 default 6 choose IDEiL's Lean with a warning, not a Lake
build; the warning (`Limits.notInstalled`) says only "using Lean 4.35.0". No test covers the cwd on this route
(ExternalEngine.lean:102 tests `routeOf` only).
Fix: on `.missing` start the server where no lakefile is (cwd `/`, as for missing dependencies). Test: open a file of a
copy naming a not-installed full toolchain; no `.lake/build` appears and the import reports itself.

### A2 — CONFIRMED (ran FIFO and size; UI-thread path read), P2, small
Workspace.lean:142-143 reads the project's own `lean-toolchain` with `Rt.IO.readBytes` after `pathExists` (follows
links); ElanToolchain.lean:199-203 (EN4) reads the first `lean-toolchain` above a project without one with `readFile`
after `fileExists` (stat, follows links). `readBytes` (Rt/IO.lean:230-234) opens O_RDONLY, blocking
(c/ideil_sys.c:28-30), and `readToEnd` loops to an empty read with no cap. `find?` runs on the UI thread before any
trust prompt: Ops.lean `onOpen` :275-282 and `onDocSwitched` :294-312 (hooks documented as UI-thread) call
`engineAllowed` → `Trust.forWorkspace` → `workspaceSubject` → `engineWorkspace?` → `find?`, then `toolchainRefusal?`
and `kindFor` → `guardEngine` → `engineWorkspace?`; `Trust.subjectsOf` too. Run: a FIFO as the parent folder's
`lean-toolchain` (project without one) and, separately, as the project's own: `--toolchain-route` printed nothing and
was killed (exit 137) at 5-8 s on both paths. A 100 MB regular `lean-toolchain` in the parent: peak RSS 272 MB against
62 MB, 2.1 s against 0.04 s (read whole, twice). A link to `/dev/zero` (git carries symlinks) never gives an empty read:
by reading, not run. The own-file read predates EN4 (F6, 22440f89); EN4 adds the parent walk.
Severity P2: needs a crafted repository; availability only (hang or memory exhaustion before the trust prompt, unsaved
edits since the last recovery copy at risk); nothing of the project runs, no file is damaged.
Fix: one bounded reader in Rt.IO (regular file by lstat or fstat, no blocking open, at most a few KiB) for both
`lean-toolchain` sites, and a cap on the lakefile read in `find?`. Test: FIFO, `/dev/zero` link and a 100 MB file as
`lean-toolchain` (own and parent) and as lakefile: `find?` returns within a second.

### A3 — CONFIRMED (ran), P2, small
`toolchainBin?` (Workspace.lean:201-206), `toolchainProblem?` (:219-226), `foreignToolchain?` (:87-90) and `routeOf`
(Engines.lean:113) take the project's text as written; only the elan path normalises (`ElanToolchain.pickOf`). Run
(`--toolchain-route`): `leanprover/lean4:v4.34.1` → plain; `v4.34.1` → missing, problem "cannot resolve the toolchain
`v4.34.1` … not installed (elan toolchain install v4.34.1)", lake = 4.35.0's; `leanprover/lean4:stable` → missing, same
problem; `v4.35.0` (IDEiL's own, short) → missing, not installed; the same `v4.34.1` text in the parent of a project
without the file → plain, `leanprover/lean4:v4.34.1`, origin elan. `scripts/env.sh` (`ideil_toolchain_dir`) normalises
short names as elan does; the Lean code does not.
Fix: normalise (and resolve channels against installed folders) the project's own text in one shared place before
`toolchainBin?`, `toolchainProblem?`, `foreignToolchain?`, `routeOf`; compare with `ideilToolchain` after. Test: the four
spellings above give plain/plain/own/plain routes and no problem.

### A4 — CONFIRMED (read), P2, small
Engines.lean:203-207: route `own` with origin file runs bare `lean`; spawn is `posix_spawnp` (c/ideil_spawn.c:57,
Rt/IO.lean:96, :432), so PATH decides. GUI: c/ideil_gui_cocoa.m:37-47 `setupPath`, called after the chdir to the opened
folder (:89-91), puts first on PATH, for the whole run, the bin elan names for that folder; nothing in the Lean code
changes PATH later (git grep). `guardEngine` (Config.lean:116-142) sends files over 10,000 lines to the external engine
(also `IDEIL_ENGINE=external`, `IDEIL_EVAL_GUARD=external`). So: GUI opened on a v4.34.1 project, then a large file of a
4.35.0 project → 4.34.1's server in the 4.35.0 root, its worker's `lake setup-file` builds with 4.34.1 (A1's mechanism).
TUI with dependencies missing: cwd `/` (Engines.lean:200), elan's proxy uses elan's default for `/`; a channel default
goes online (ElanToolchain module doc; cocoa comment :14-15) — what the loose-file branch (:189-191) avoids. EN2 default 5
("`lean` from PATH … unchanged") rests on the code comment's premise (proxy honours `lean-toolchain` from the root;
env.sh puts 4.35.0 first), which both scenarios break. Not run: settling it needs a GUI run (bundled app opened on a
4.34.1 folder, then a >10,000-line file of a 4.35.0 project) or an elan default that goes online.
Fix: `ownLean` (full path) on route `own` whatever the origin. Test: `createExternal` for a 4.35.0 project with a logging
stand-in `lean` first on PATH never calls the stand-in, deps present and missing.

### A5 — CONFIRMED (ran; consequence differs on 4.34.1), P2, small
External.lean:486-491: one `pendingProgress` slot per server; a busy body within 100 ms of the last handled busy progress
replaces it, any handled progress clears it, and a fatalError body is busy (`busyProgress`). Run in the terminal UI (pty
harness) on a 4.34.1 copy: `Big.lean` (15,000 `example : True := trivial`) elaborating, then C-PgDn to `Stop.lean`
(`import Oldtc.Broken`, unresolvable). Control (Stop alone): note "The Lean v4.34.1 worker for this file stopped with a
fatal error …" within 1.2 s. Race (twice, fresh `.lake`): note never shown in 20-45 s. A logging relay in front of the
real 4.34.1 server (scratch ELAN_HOME) showed `2.1087 << fileProgress Stop.lean v=1 kinds=[]`, `2.1087 << fileProgress
Stop.lean v=1 kinds=[2]`, then Big's busy progress at 2.1089, 2.1090, 2.1091 … (56,292 Big progress messages in ~21 s);
IDEiL then sent `semanticTokens/full` (2.1458) and `codeAction` (2.2484) for Stop, which `Nav.ask` does not send for a
document marked crashed (Nav.lean:112): the fatalError was never handled. Unlike the finding: 4.34.1 sends a `done` just
before the fatalError (FileWorker.lean:233-238), so the file reads idle (`✓`), and 4.34.1 answers its requests at once
with empty results; a genuine worker crash goes through the watchdog, which sends the fatalError alone
(Watchdog.lean:1545-1548), so there the file stays busy and goal timeouts re-send it (read, not run).
Fix: per-URI pending slot, or never rate-limit a body with kind 2. Test: fake server with two open documents, one
streaming busy progress every millisecond, a fatalError for the other in between → marked crashed, one note.

### A6 — CONFIRMED (ran, scenario b; scenario a refuted), P2, small
Nav.lean:84 `crashedNow` reads `currentDoc?`; :93-99 and :122-125 blame any request that ended without an answer for a
crash of whatever document is current within 300 ms. Requests run on their own tasks (Requests.lean:144) and the switch
op waits only for `opBusy` (Poll.lean:303). Run (TUI, relay log): Stop opened first (noted stopped), C-PgDn to Big
(elaborating), Ctrl-G 14500, F4 → `textDocument/hover Big.lean` id=3 at 2.36 s; C-PgUp to Stop; the hover was cancelled
at its deadline (7.38 s) and at 7.8 s the message line read "Hover is off until the engine restarts: it crashed the Lean
v4.34.1 worker for this file" (Big's worker healthy). F4 later on checked Big sent no hover request at all: Hover was off
project-wide (the UI then showed "No hover information", hiding the refusal text). Scenario (a) does not occur for import
failures: 4.34.1, 4.8.0 and 4.3.0 report a failed import as a worker-sent fatalError with the worker alive (4.34.1
FileWorker.lean:233-238, 4.8.0 :187-188, 4.3.0 :127-132); the failed header ends the command snapshot list
(FileWorker/Utils.lean:22-24); a request pending across the header-change restart is replayed (Watchdog.lean:887-892) and
answered `[]` (CodeActions/Basic.lean:125-126); in the A5 race a codeAction for the stopped file was answered in 0.4 ms.
The same-document coincidence (a real crash during an automatic request) is EN4's recorded trade-off (decision file,
"Alternatives not taken", last bullet).
Fix: remember in `ask` the URI the request was sent for and judge only that document in `crashedDuring`. Test: fake
server, a request on A timing out while the current document is a crashed B switches nothing off; the existing
same-document check still passes.

## RV-EN batch 2 — verifier's verdicts (EN1, EN2, EN3, EN4, EN9 at 9511aa0f)

Ran on `/Users/eric/Github/IDEIL-wt-qa` at `1e100b1b` (contains 9511aa0f; `git diff 9511aa0f 1e100b1b` over External,
Client, External/Nav, External/Limits, Engines, EngineBridge/*, Rt/IO, Setup, Workspace, ElanToolchain and
c/ideil_sys.c is empty). Every run under a scratch HOME (`scripts/home-isolate.sh`, or the pty harness's `home_isolate`;
real ELAN_HOME kept, 4.35.0 first on PATH), every Lean and Lake by full path, fixtures without dependencies; nothing
downloaded (no new toolchain; elan's `known-projects` holds none of these paths); no build, no GUI. Scratch under
`/tmp/rev-rv-en-{src,a8,b1,b2}`; scratch homes removed, no process left. Lean server sources read from the installed
4.3.0, 4.8.0, 4.34.1 and 4.35.0 toolchains.

| id | verdict | severity | fix |
|---|---|---|---|
| A7 | CONFIRMED (read; the stand-in run not repeated) | P3 (not P2) | medium |
| A8 | REFUTED (ran) | P3 (a different, residual window) | small |
| B1 | CONFIRMED (ran) | P2 | small |
| B2 | REFUTED: duplicate of A6 (reproduced independently) | P2 (as A6) | small |

### A7 — CONFIRMED (read), P3, medium
Every frame goes `External.send` (External.lean:226-230) → `Client.write` (Client.lean:311-318), which holds `writeLock`
across `Fd.writeAll` (Rt/IO.lean:151-156) on a blocking pipe. Writers: the op task (`runOp`, Ops.lean:48-59 → `openDoc`,
`updateText`); request tasks (`Client.request` sends before `await`'s deadline starts, Client.lean:266-275,
External.lean:257-260; `resend` writes a whole text, :268-281; `$/cancelRequest`, :250); the reader thread (answers to
server requests, :431-435); the UI thread (`poll` → `poolUpkeep` → `closeDoc`, Poll.lean:208-219 → External.lean:593-599).
Tab switch, Restart Engine and the debounced edit wait for `!opBusy` (Poll.lean:303, :327-329, :383). The docstrings say
the opposite: Client.lean:29-32 ("nothing here blocks except `await`, `Link.awaitExit` and `stop`, each bounded by a
deadline") and External.lean:34-36 ("Every request … has a deadline"). Nothing bounds a write.
Why P3: no real Lean server was shown to stop reading its stdin. The suspected trigger is contradicted by Lean 4.3.0's
own file worker: `compileHeader` runs `lake print-paths` inside `EIO.asTask` (FileWorker.lean:196-214) and `mainLoop`
keeps reading stdin meanwhile (:440-443), so the 4.3.0 watchdog's synchronous forward (Watchdog.lean:340) drains.
4.34.1 workers do send refresh requests to the client after each start (FileWorker.lean:458-465, :976-1021), so the
reader does take the lock routinely; but the worker's output goes through an unbounded channel drained by its own task
(:503-528), so its main loop keeps reading stdin, and a deadlock would need a big frame from a second thread to win the
lock over the waiting reader just after the watchdog's main loop blocked writing to a full stdout (an unlikely race).
Quitting is bounded (Ops.lean:375-388: 3 s for the op; Pool.lean:163-170: 3 s; then `killAll`). What remains: two
docstrings state a wrong contract, and nothing guards against a server that stops reading (a hung server or plugin).
Then ops, request sends and Restart Engine wait on the pipe with no end, and so does the UI thread via `closeDoc`.
Fix: one writer task per connection fed by a queue (enqueuing never blocks, so the reader's answers and the UI thread's
`didClose` only enqueue), a deadline per frame after which the server is killed and its exit reported, and the two
docstrings corrected. Test: engine-unit check with a stand-in server that answers `initialize` and then stops reading:
`openDoc` of a > 64 KiB text and a `closeDoc` return within a bound, a request ends by its deadline, the exit is
reported and `restart` works.

### A8 — REFUTED (ran), P3 for a residual window, small
`External.kill` does close stdin outside the lock (External.lean:517; `Supervised.kill` closes under it,
Supervised.lean:284), but the scenario's short count does not happen on macOS. Ran `/tmp/rev-rv-en-a8/pipe_close.py`:
a 1 MiB write blocked on a pipe whose reader never reads returns EPIPE (errno 32), not a count, when the reader process
is SIGKILLed, when another thread closes the write end, and with kill then close (External.kill's order). `close`
returned only after the writer had left `write(2)`, and only then did the next `open` get the same number (fd 4, held
low numbers). `ideil_sys_write` turns -1 into an exception (c/ideil_sys.c:39-40; it retries only EINTR with nothing
written), `writeAll` stops (Rt/IO.lean:151-156), and `Client.write` catches it and marks the link dead
(Client.lean:313-318): no second write. A short count needs a caught signal delivered to that writer thread after
partial progress. The app's process-directed handlers (SIGWINCH in the terminal, the quit signals, SIGALRM:
c/ideil_term.c, c/ideil_signal.c) go to the first thread that does not block them, not to a pipe-writer task.
Residual window (not this finding's, present in both engines): a writer that read `conn` and passed `Client.write`'s
`alive` check (outside the lock) but has not entered `write(2)` yet (for example, waiting for the lock behind a blocked
writer) writes after `kill`'s close into a reused number. `restart` reopens the lowest numbers at once (`spawn`:
/dev/null, the new pipes), so at worst a stale frame reaches the new server before `initialize`. Closing under the
lock does not close that window. Re-checking `alive` inside `writeLock.atomically` (Client.lean:313-315), with the close
under the lock, does.

### B1 — CONFIRMED (ran), P2, small
`/tmp/rev-rv-en-b1/run.sh` → `repro.py`: `ideil-engine --engine external --diags` on an APFS copy of
`tests/fixtures/oldtc` (4.34.1) with `Oldtc/Nav.lean` importing `Oldtc.Outline` and holding a type error.
Control: `v4.34.1/bin/lean --server`, `v4.34.1/bin/lean --worker`, `v4.34.1/bin/lake setup-file`; the diagnostic is the
type error at 4:18; `.lake/build/lib/lean/Oldtc/Outline.olean` has 4.34.1's header (`5045d0…`).
With `LEAN_SYSROOT=$ELAN_HOME/toolchains/leanprover--lean4---v4.35.0` in the engine's environment: the 4.34.1 server
ran `v4.35.0/bin/lean --worker …` and `v4.35.0/bin/lake setup-file …`. The only diagnostic was `failed to read file
'…v4.34.1/lib/lean/Init.olean', incompatible header`, with the note "The Lean v4.34.1 worker for this file stopped with
a fatal error", and the project's `Outline.olean` was rewritten with 4.35.0's header (`eb6caf…`).
Cause: `createExternal` gives the server only LEAN_PATH and LEAN_SRC_PATH (Engines.lean:220-224), and `Rt.IO.spawn`
inherits the rest (`mergedEnv`). Lean's watchdog takes `$LEAN_SYSROOT/bin/lean`, or `LEAN_WORKER_PATH`, as its worker
(`findWorkerPath`: 4.3.0 :645-651, 4.8.0 :1060-1067, 4.34.1 :1663-1670). The worker's lake is `LAKE`, else
`$LEAN_SYSROOT/bin/lake` (`determineLakePath`: 4.8.0, 4.34.1, 4.35.0). IDEiL treats `LEAN_SYSROOT` as its own toolchain
(Rt/Sysroot.lean:70), and its error message tells users to set it (:52).
Limits: on macOS neither IDEiL, its bundle nor env.sh sets the variable (env.sh exports it on Linux only), so this hits
users who set it themselves: following that advice, or starting the terminal UI from a shell that exports it. Lake run
by full path is not affected, since it uses the Lean beside it (`findLakeLeanJointHome?`, 4.34.1
InstallPath.lean:334-340, :419-428). So the Build panel and `lake env printenv` are not part of this.
Fix: in `createExternal` (and the loose-file branch), give the server `LEAN_SYSROOT` = the route's toolchain root
(beam/plain: the parent of `bin`; own/missing: IDEiL's), and unset `LEAN_WORKER_PATH` and `LAKE`. Test: an engine-suite
row on the oldtclsp lane that runs the plain route with `LEAN_SYSROOT` and `LAKE` at 4.35.0, and expects the 4.34.1 type
error, a 4.34.1 worker process and a 4.34.1 header on `Outline.olean` (the checks of `repro.py`); plus a unit check of
the per-route overrides.

### B2 — REFUTED: duplicate of A6 (batch 1, CONFIRMED there); reproduced independently, P2, small
Same code (Nav.lean:84 `crashedNow` reads `currentDoc?`; :93-99; :122-125) and same scenario as A6. My own script
`/tmp/rev-rv-en-b2/repro.py` (terminal UI under the pty harness): 4.34.1 project; `P/B.lean` imports `P/Bad.lean` (a
type error), so B's worker stops ("stopped with a fatal error" shown); `P/A.lean` starts with `#eval IO.sleep 20000`.
Tabs B and A; F4 on `target` in A (Ln 3, Col 12), then Ctrl-PgUp to B 0.6 s later. 5.1 s after F4 the message line read
"Hover is off until the engine restarts: it crashed the Lean v4.34.1 worker for this file". Once A was checked, F4 in A
gave that refusal and no popup. Control (staying in A): no switch-off, then the popup `target : Nat`.
What it adds to A6: automatic requests (the light bulb, hover at rest; BUGS QA10-EN4-02's own row) make the trigger
common in a project with one broken module. EN4's fake-server test crashes only the request's own document
(LeanTests/OtherToolchains.lean:226-326).
