# RV-EN, reviewer A: the external engine, routing, elan's toolchain, the shared-runtime worker

Packages EN1, EN2, EN3, EN4, EN9 as merged on main at `9511aa0f`. Lens: behaviour and safety.
Runs were made on the built copy `/Users/eric/Github/IDEIL-wt-sentinel` at `02d86e10` (4 landings
behind `9511aa0f`; none of them touches a file of this track), windowless, under a scratch HOME
(`scripts/home-isolate.sh`, ELAN_HOME kept), with scratch files under `/tmp/rev-rv-en-*`. Nothing was
downloaded, nothing was built, no GUI was started, and no process of mine is left.

## Verdict: sound with changes

The LSP client works and its happy paths are well tested: one client for both routes, deadlines on
the answers, error codes, the switch-off for methods a server lacks, recovery of a killed worker,
several documents per server, the pool membership, and the trust gate in front of every start (the
`external trust` check ran and passes). The shared-runtime worker is carefully done: libraries by
absolute path, size then sha256 against the build's pins, a verdict kept per path, size and
modification time, a fallback with a message, plugins only in a process on the shared runtime, and
the extraction paths trust-gated.

What must change: two P1 defects, both demonstrated. The `missing` route starts IDEiL's 4.35.0
server in the project root, whose own `lake setup-file` then builds the project with the wrong Lean,
the very thing IDEiL refuses for its builds (A1); and the reads of `lean-toolchain` files, which EN4
extended to every parent folder, are unbounded blocking whole-file reads that run on the UI thread
inside the trust check, so a FIFO or a link to `/dev/zero` named `lean-toolchain` freezes or
exhausts the editor before any trust prompt (A2). Six P2 defects follow, among them a write path to
the server with no deadline at all (shown against a stand-in server), a progress rate limiter that
loses a stopped worker's report as soon as two files of a project are open, and a crash switch-off
that blames the wrong request or the wrong file.

## Findings, most serious first

### A1 (P1, ran): the `missing` route builds the project with IDEiL's own Lean

`Ideil/Project/Engines.lean:214` (with `:200`). Packages EN2 (routing), EN4 (kept, decision default 6).

A project whose `lean-toolchain` names a toolchain IDEiL does not find gets route `missing`:
IDEiL's own `lean --server` (4.35.0), started with `cwd` the project root whenever no dependency is
missing. Lean's file worker runs `lake setup-file` itself when it finds a lakefile in its working
directory, with the `lake` next to the running `lean`, so the project's import closure is built by
Lake 4.35.0. `Workspace.toolchainProblem?` refuses builds and Lake lookups in exactly this case
("which would rebuild every package with it"); `createExternal` already moves the server to `/` for
missing dependencies, but not for a missing toolchain.

Evidence (ran): a copy of `tests/fixtures/oldtc` (Lean 4.34.1, installed) with `lean-toolchain`
`v4.34.1` (see A3) and a module `Oldtc/Uses.lean` that imports `Oldtc.Outline`;
`ideil-engine-test --toolchain-crash /tmp/rev-rv-en-tc/proj/Oldtc/Uses.lean 2:0` printed
`route missing`. Afterwards `.lake/build/lib/lean/Oldtc/Outline.olean` begins
`olean 4.35.0 eb6cafb7290e8bd5f2937522d8d804f58f02bafc` (v4.35.0's githash; v4.34.1's is
`5045d005…`) and its `.trace` log shows `…/leanprover--lean4---v4.35.0/bin/lean` compiling it.

Consequence: after a `git pull` that bumps `lean-toolchain` to a release not installed yet (with the
dependencies present), opening a file rebuilds the import closure, `.lake/packages` included, with
Lean 4.35.0, overwriting the build outputs (hours of CPU for a Mathlib project, then the same again
with the right toolchain). The warning says only "using Lean 4.35.0".

Direction: on the `missing` route run the server where no lakefile is (`cwd` `/`, as for missing
dependencies), or start nothing as on `unresolved`; Lake must never run under another toolchain than
the project's, whichever path starts it.

### A2 (P1, ran for the hang): `lean-toolchain` reads can freeze or exhaust the editor before trust

`Ideil/Project/ElanToolchain.lean:199` (`forDirIn`'s `read`) and `Ideil/Project/Workspace.lean:142`
(the project's own file). Package EN4 (the parent-folder walk; the read of the project's own file
predates it, `22440f89`).

For a Lake project without `lean-toolchain`, `Workspace.find?` now walks every parent folder and
reads the first `lean-toolchain` it finds with `Ideil.Rt.IO.readFile`: `fileExists` (a `stat`
that follows links), then a blocking `open` and a read to end of file, no size limit. `find?` runs on
the UI thread inside the trust check: `onOpen` / `onDocSwitched` → `engineAllowed` →
`Trust.forWorkspace` → `workspaceSubject` → `engineWorkspace?` → `find?`, also on the trust prompt's
`subjectsOf`. The trust decision needs only the root; the toolchain is resolved for every caller.

Evidence (ran): `/tmp/rev-rv-en-route/fifo/lean-toolchain` a FIFO (`mkfifo`),
`/tmp/rev-rv-en-route/fifo/p/lakefile.toml` and no `lean-toolchain` in `p`:
`ideil-engine-test --toolchain-route /tmp/rev-rv-en-route/fifo/p` printed nothing in 10 s and was
killed (exit 137); the same probe answers at once for regular files. By reading: a link
`lean-toolchain -> /dev/zero` (a git repository stores symbolic links) is read until memory runs out
(`readBytes` sizes its buffer from `stat`, 0 for a device, then reads to end of file); the project's
own `lean-toolchain` (and `find?`'s `IO.FS.readFile` of the lakefile) behave the same.

Consequence: opening a file of a cloned repository so arranged freezes the editor (force quit,
unsaved work since the last recovery copy lost) or gets it killed for memory, before the trust
prompt.

Direction: read these files only when `lstat` says regular file, open non-blocking, cap the read at
a few KiB (`parseToolchain` accepts at most 200 characters anyway); keep the elan resolution out of
`find?` for callers that only need the root.

### A3 (P2, ran): the project's own `lean-toolchain` in elan's short form or naming a channel is "not installed"

`Ideil/Project/Workspace.lean:201` (`toolchainBin?` on the raw text; also `foreignToolchain?`,
`toolchainProblem?`, `routeOf`). Package EN4 (normalises and resolves elan's picks only); the raw
lookup predates it.

elan reads `v4.34.1` as `leanprover/lean4:v4.34.1` and resolves `leanprover/lean4:stable` to a
release. EN4's `ElanToolchain.normalise` / `resolveChannel` do the same, but only for a project
without `lean-toolchain`; the project's own file goes to `toolchainDir?` as written.

Evidence (ran, `--toolchain-route`): `lean-toolchain` = `v4.34.1` → `route missing`, `problem cannot
resolve the toolchain v4.34.1 … not installed (elan toolchain install v4.34.1)`;
`leanprover/lean4:stable` → the same; the same `v4.34.1` text in the parent folder of a project
without the file → `route plain`, `toolchain leanprover/lean4:v4.34.1`, origin elan.

Consequence: such a project gets IDEiL's 4.35.0 server and A1's build, a false "not installed"
warning, and refused builds; a 4.36 project spelled short loses lean-beam; `stable` on a machine
whose newest release is 4.35.0 is treated as foreign.

Direction: normalise and resolve the project's own name with the same two functions, in one place
that `route`, `toolchainBin?`, `toolchainProblem?` and `foreignToolchain?` share, and compare with
`ideilToolchain` after that.

### A4 (P2, read): IDEiL's 4.35.0 projects run `lean` found on `PATH`

`Ideil/Project/Engines.lean:206`. Package EN2 (kept on purpose, decision default 5).

On route `own` with the toolchain named by the project's file, the external engine runs bare
`lean`. The external engine is reached there by default: `guardEngine` moves any file over 10,000
lines (`IDEIL_EMBEDDED_MAX_LINES`) to it. Which `lean` that is depends on the shell:

* GUI: `setupPath` (`c/ideil_gui_cocoa.m:38`) puts first on `PATH`, for the whole run, the bin of
  the toolchain of the folder the app was opened with. Opened on a v4.34.1 project, then a 4.35.0
  project's long file: Lean 4.34.1's server runs in the 4.35.0 project root and its `lake setup-file`
  builds that project with 4.34.1 (A1's damage, the other way round).
* Terminal UI, elan's proxies first on `PATH`, the same project with dependencies not downloaded:
  `cwd` is `/`, so elan's proxy takes elan's default; with a channel default, elan resolves it online
  and may install a newer release (as `ElanToolchain`'s own docstring says) — a download on a metered
  connection, and the wrong Lean.

Direction: `ownLean` (IDEiL's own toolchain by full path) on route `own` whatever the origin; no
program of the engine path looked up on `PATH`.

### A5 (P2, read): a stopped worker's report is lost when two files of a project are open

`Ideil/Engine/External.lean:487`-`492`. Packages EN2 (several documents per server), EN4 (relies on
the report).

The reader rate-limits busy `fileProgress` bodies (100 ms) and keeps the newest dropped one in a
single slot, `pendingProgress`, for the whole server; any handled progress clears it (line 491). A
`fatalError` progress lists ranges, so it is "busy" and can be dropped.

Scenario: B is being elaborated (thousands of progress messages a second); the user switches to A
of the same project, whose imports do not build (Lean 4.34.1: `fatalError`). A's report arrives
within 100 ms of B's last handled progress, goes to the slot, and B's next progress overwrites or
clears it before `status` reads it.

Consequence: A is never marked `crashed`: "external ⟳" for ever, requests about A wait for their
deadlines, and each goal request re-sends A, which runs `lake setup-file` again — QA10-EN4-01's
behaviour, back for any multi-file session.

Direction: one pending slot per URI, and never rate-limit a body whose ranges include kind
`fatalError` (the fast path already detects it).

### A6 (P2, read): the crash switch-off blames whatever request was in flight, in the current file

`Ideil/Engine/External/Nav.lean:123` (`crashedDuring`, `crashedNow` at `:84`). Package EN4.

`ask` switches a feature off until Restart Engine when its request ends without an answer and the
*current* document is (or within 300 ms becomes) `crashed`.

* A header edit adds an import that does not build (Lean 4.34.1): while the new worker runs
  `lake setup-file`, the automatic code-action request (the cursor rests) is pending; the server
  answers it with an error and reports `fatalError` — the order EN4's own fake server models — so
  "Code actions is off until the engine restarts: it crashed the Lean v4.34.1 worker for this file".
  Removing the import does not bring the feature back; only Restart Engine or a build-triggered
  restart does.
* A hover on A times out (A busy) after the user switched to B of the same project (one pool member,
  one `current`), whose worker stopped when it was opened: `crashedNow` reads B, and Hover is off
  for the whole project.

Direction: remember the URI and the version a request was sent for; attribute a crash only to a
request whose own document crashed while it was pending, and not when the document was opened or
its header changed after the last idle report.

### A7 (P2, ran with a stand-in server): writes to the server have no deadline and share one lock across threads

`Ideil/Engine/External.lean:226`-`230` (`send`), `:435` (the reader answers server requests),
`Ideil/Engine/Client.lean:311` (`write`), `Ideil/UI/EngineBridge/Poll.lean:219` (UI thread). Package
EN2.

Every frame is written with a blocking `Fd.writeAll` under `Client.writeLock`, by the op task
(`openDoc`, `update`), the request tasks (`request` sends before `await`'s deadline starts; `resend`
sends a whole text), the reader thread (answers to the server's own requests) and the UI thread
(`poolUpkeep` → `closeDoc`).

Evidence (ran): a stand-in `lean` that answers `initialize` and then never reads its input (scratch
ELAN_HOME `/tmp/rev-rv-en-wr/elan`, project on `leanprover/lean4:v4.30.0`, route `plain`), and a
290 KB file: `ideil-engine-test --toolchain-crash …/Big.lean 1:0` printed `route plain` and stopped;
`sample` 8 s later found the main thread in `External.openDoc` → `External.send` → `Client.write` →
`Std.Mutex.atomically` → `Fd.writeAll` → `ideil_sys_write` for the whole 2 s sample.

Consequence (by reading): in the editor that write runs in an op, so `opBusy` stays set: no tab
switch, no debounced edit and no Restart Engine (step 1 waits for no op) until the server reads
again; request tasks hang in `send` with their flags set (no goals, no navigation); a background
`resend` holding the lock makes `poolUpkeep`'s `closeDoc` freeze the UI thread when a tab closes;
and a server blocked on writing its own output while the reader waits for the lock is a deadlock.
Suspected real trigger: Lean 4.3's worker runs `lake setup-file` before it reads its input, and the
watchdog writes to the worker synchronously, so a long import build stops the server reading. The
docstrings claim otherwise: "Every request … has a deadline" (External), "nothing here blocks except
`await`, `Link.awaitExit` and `stop`, each bounded by a deadline" (Client).

Direction: one writer task per connection with a queue (nothing written from the reader or the UI
thread), a write deadline after which the server is killed and reported, and the docstrings
corrected. Settled for real servers by a 4.3.0 project whose imports need a few minutes of build, a
few edits, then a tab switch.

### A8 (P2, suspect): `External.kill` closes the server's stdin without the write lock

`Ideil/Engine/External.lean:517`. Package EN2 (added the close, and moved the engine onto raw
descriptor numbers, `Rt.IO.spawn`).

`Supervised.kill` closes the worker's stdin under `writeLock`; `External.kill` does not. A thread in
the middle of a frame (a `resend`, a shutdown's `exit`, a large `didChange`) whose `write` returns a
short count after the SIGKILL calls `write` again on the same number, which may by then belong to a
file opened meanwhile (a save's or a recovery copy's temporary file takes the lowest free
descriptor). The window is narrow (until the killed server is gone); the result would be LSP bytes
inside a user's file.

Direction: close under `writeLock`, as the supervised engine does.

### A9 (P3, read): two `elanHome`s with different rules

`Ideil/Project/Workspace.lean:162`. Package EN4 (uses both).

`Workspace.elanHome` returns `ELAN_HOME` even when empty and `"" / ".elan"` without a home, so
`toolchainBin?` and `lakeFor` then look under `toolchains/…` relative to the process's working
directory (the terminal UI runs in the project folder), while `ElanToolchain.forDir` uses
`Ideil.Rt.elanHome?`, which treats both as unset. Direction: one function, `Rt.elanHome?`.

### A10 (P3, ran): elan's overrides and parent `lean-toolchain` files are read along the path as given

`Ideil/Project/ElanToolchain.lean:204`. Package EN4.

Only an override for exactly the folder's real path is remapped; parents are walked as given. A
scratch elan home with `[overrides] "/private/tmp/rev-rv-en-route/ov" = "leanprover/lean4:v4.34.1"`:
`/tmp/rev-rv-en-route/ov/p` → `route own` (elan's default 4.35.0),
`/private/tmp/rev-rv-en-route/ov/p` → `route plain` (the override). elan canonicalises the folder
first and picks 4.34.1 both times, so IDEiL and `lake build` in a terminal disagree for a project
opened through a symbolic link — the rebuild churn the module exists to avoid. Direction: canonicalise
once and walk the real path's parents.

### A11 (P3, read): a per-project member covers nested projects it does not include

`Ideil/Engine/Pool.lean:115`. Package EN2.

`covers` holds `project:/a/p` while any document under `/a/p/` is open, also one of a nested Lake
project that `/a/p` does not include (its own key). The outer server and its idle workers stay alive,
and active rather than parked, while only the nested project's files are open. Direction: decide by
the document's own workspace root (`poolRoot`), not by path prefix.

### A12 (P3, read): a late `fatalError` for an older version marks the newer one stopped

`Ideil/Engine/External.lean:348`. Package EN4.

A fatal report counts for any version, and `crashed` is cleared only by sending a version. When the
report for v1 crosses the user's v2 (the watchdog restarts the worker on that `didChange` and checks
v2), v2 is taken as stopped: goals, outline and navigation answer nothing until the next edit.
Direction: ignore a fatal report older than the version sent, or clear `crashed` on a non-fatal
progress for the current version.

### A13 (P3, read): a stopped worker of a background file is never announced

`Ideil/Engine/External.lean:349`. Package EN4.

The `workerCrashed` note is pushed only when the stopped document is the current one; switching back
to it (same text: no `didChange`) shows nothing, and its requests silently answer nothing.
Direction: keep the note with the document and hand it out when it becomes current.

### A14 (P3, read): memory sampling spawns a `pgrep` per process of the server's tree every 3 s

`Ideil/Engine/External.lean:731`. Package EN2.

`memoryMb` runs `descendants` (one `pgrep -P` per process, recursively) and `ps`, by bare names, every
`memorySampleMs` per project, also while the editor is idle: with 20 open files, about 7 processes a
second. Direction: one `/bin/ps -ax -o pid=,ppid=,rss=` (or `proc_pidinfo`), full paths.

### A15 (P3, read): rename edits and completion ranges are not validated

`Ideil/Engine/External/Nav.lean:388` (`editsFor`), `:367` (completion). Package EN3.

`editsFor` concatenates `changes` and `documentChanges` without the overlap check
`Embedded.normalise` applies to code actions (a duplicated edit renames twice), and a completion
item's edit range is applied as sent (multi-line, or away from the cursor). Direction: reuse
`sortEditsDesc`'s overlap check; drop completion edits whose range is not one line containing the
position.

### A16 (P3, read): the `runtime` lane can call elan's proxy

`tests/engine/run.sh:813`. Package EN9.

`real="${IDEIL_SUITE_TOOLCHAIN_DIR:-$(lean --print-prefix)}"`: when the suite toolchain is not
installed (env.sh then leaves its bin off `PATH`), bare `lean` is elan's proxy in the checkout, which
installs 4.35.0. Direction: skip the lane when `IDEIL_SUITE_TOOLCHAIN_DIR` is unset, as the other
lanes do.

## The status files' claims

Confirmed by running (copy at `02d86e10`):

* `ideil-engine-test --external`: 120 passed, 0 failed (EN4 reported 116/0; checks were added since).
* `ideil-engine-test --shared-runtime`: 21 passed, 0 failed (EN9).
* `ideil-fuzz --target lsp-frames --no-selftest --no-extreme`: FUZZ PASS, the stored QA10-TR10-01
  case replayed (EN2).
* A project without `lean-toolchain` takes the `lean-toolchain` above it, routed like a named one
  (EN4, decision 88), and nothing is started to find it.
* The route of a project naming an installed toolchain in full is `plain`, with that toolchain's
  `lake` by full path (EN2).
* A restricted folder gets no external server (the `external trust` check, within `--external`).

Confirmed by reading:

* `createEngine` is the only engine start in the editor and checks trust first; the auto-blueprint
  extraction checks trust before it loads plugins; the scratchpad uses the tab's engine (EN2, EN9).
* The server and Lake run by full path on `beam`, `plain` and `missing`, IDEiL's own `lean` by full
  path for elan's choice and loose files (EN2, EN4); the elan readers only read, run no elan and
  install nothing (EN4).
* The server's requests before `initialized` are answered after it; documents stay open per server;
  versions come from one counter; restart clears the crash switch-offs (EN2, EN4).
* Code actions that edit another file are refused; rename keeps only the document's edits and the
  bridge cancels a rename computed before an edit (EN3).
* The shared-runtime worker: libraries loaded by absolute path, sizes then sha256 against the pins,
  verdict kept per path, size and modification time, the fallback relaunched only after the failed
  worker's requests were failed, plugins handed to the import only on the shared runtime (EN9).

Not confirmed, or contradicted:

* Contradicted: "every request has a deadline" (EN2 decision, point 4; External's docstring) — not
  while its frame is being written (A7).
* Contradicted in part: "a stopped worker said once … requests answer at once" (EN4) holds for one
  document per server, not when another file of the project is being elaborated (A5).
* Not run: the engine-suite lanes (`beam436`, `oldtclsp`, `oldtc48`, `oldtc43`, `elandefault`,
  `oldtcstop`, `plugins`, `runtime`) and their counts; the pty tests and scenario 45; the GUI flows
  `nav_external` and `other_toolchain` (the QA pass's).
* Not measured: elaboration ratios and timings (EN1's timed numbers, EN2's 2.21 / 1.22, EN9's 1.16
  and the gate before and after).
* Not checked: the bundle, manifest, signing and entitlement claims of EN9 (sections 1 and 5).

## Not covered

* EN3: the bridge beyond `startNav`, `uiLocation` and `serverRefsOf` (`RunNav.lean`, `RunDocs.lean`),
  the GUI scripts `tests/gui/nav_external_*.txt`, `LeanTests/ExternalNav.lean` (skimmed).
* EN4: the UI core's refusal plumbing (`Ideil/UI/State/*.lean`, `Diff.lean`, `RunDiff.lean`,
  `RunInfoview.lean`), the pty test and the GUI flow, read only in part.
* EN9: `scripts/bundle-app.sh`, `scripts/build-manifest.py`, `scripts/product-check.sh`,
  `RuntimePins.lean`'s compile-time term, `EngineMain.lean`'s `--runtime-check` / `--runtime-pins`,
  `LeanTests/LakeReuseProbe.lean`'s changes.
* EN2: `scripts/elab-parity.sh`'s changes, `LeanTests/ExternalProbe.lean` (skimmed).
* EN1: the probe script (skimmed: it kills only processes of its own tree) and its evidence.
