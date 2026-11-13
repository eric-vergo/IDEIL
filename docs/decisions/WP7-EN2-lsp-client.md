# WP7-EN2: one LSP client for lean-beam (4.36+) and plain `lean --server` (older toolchains)

Status: accepted (round 7, package EN2). Inputs: EN1's contract (`docs/decisions/WP7-EN1-lean-beam.md`
section 7) and the owner's decision 75 ("Let's revert that decision": a project on any toolchain other
than IDEiL's 4.35.0 gets the LSP-backed engine; older toolchains are not "limited").

## What was built

1. **One client, two routes.** `Ideil.Engine.External` is IDEiL's LSP client for Lean's own language
   server, as VS Code's Lean extension uses it. lean-beam is that same server with a plugin, so the
   Beam route differs only in the server's arguments (`Ideil.Engine.Beam.serverArgs`:
   `--plugin=<toolchain>/lib/lean-beam/libbeam_Beam_LSP.dylib -Dexperimental.module=true`) and in the
   requests Beam adds (`Beam.extend`: structured goals from `$/lean/goalsPrev`).
2. **Routing** (`Ideil.Project.route`, `routeOf`), from the project's `lean-toolchain`:
   - IDEiL's 4.35.0: route `own`, IDEiL's engines (unchanged; the external engine, when chosen,
     still runs `lean` from `PATH`);
   - no `lean-toolchain`, or an empty one: route `own`, the external engine runs IDEiL's own `lean`
     by full path (as for a loose file);
   - 4.36 or newer whose toolchain directory has Beam's plugin: route `beam`;
   - any other installed toolchain: route `plain`;
   - a toolchain that is not installed: route `missing`, IDEiL's `lean` with the warning it had.
   The editor's guards already give every non-4.35.0 project the external engine; the route decides
   between Beam and the plain server.
3. **Start.** The server runs by full path in the project root, through `Ideil.Rt.IO.spawn` (FE7's
   crash-port reset, the app's child tracking), with Lake's `LEAN_PATH` and `LEAN_SRC_PATH` from one
   `lake env printenv` (`Project.lakeEnv`, EN5b) on the `beam` and `plain` routes, as `lake serve`
   gives them to the server under VS Code. The engine starts only through the bridge's
   `createEngine` (TR6's chokepoint): a restricted folder gets no server.
4. **Requests with deadlines** (`External.call`, `callDoc`): every request has one and is cancelled
   with `$/cancelRequest` when it passes; error answers keep their LSP code (`Reply.error`); a
   `contentModified` answer is retried once on the current version; a request to a server that is
   not running is refused at once.
5. **Recovery after a killed file worker.** The server neither answers nor reports it (EN1). A
   request made with `recover := true` (goals; EN3's position requests) that reaches its deadline,
   or gets an error while the server reports the document's worker crashed, re-sends the document as
   a new version with the same text (`resend`, at most every 2 s per document); the server starts a
   new worker. Versions on the wire are the engine's own counter (`State.nextVersion`), so a re-send
   never collides with the editor's next version.
6. **Several documents.** The server keeps a worker per open document, so the engine keeps documents
   open: `openDoc` of one it holds only makes it current again (a `didChange` when its text
   differs), `closeDoc` (a new `Engine` field, a no-op for the other engines) closes one. Each
   document keeps its own diagnostics, progress and recent texts.
7. **The handshake.** The server's own requests are answered with `null`; one that arrives before
   `initialized` is answered right after it (Lean 4.8's watchdog sends `client/registerCapability`
   before it reads `initialized` and exits on any other message: QA10-EN2-01).
8. **The document pool** (EN6): the external engine is one member per project
   (`EngineBridge.poolSharing .external = some .perProject`, keyed by the canonical workspace root);
   `Pool.covers` holds and shows a project member while one of its documents is; a switch re-points
   the member (`openDoc`), the upkeep closes the documents no tab holds (`closeDoc`), and the
   project's last tab shuts the member down.
9. **Framing** (`Ideil.Engine.Client`): `readLspBody` ends at a last header line without its newline
   (QA10-TR10-01); `FrameReader` reads a pipe for it, with header lines capped at 64 KiB beside the
   256 MiB body cap.

## Alternatives not taken

- **lean-beam's CLI or its MCP server** (EN1 section 6): both read the file on disk only and lack
  completion; the plugin inside Lean's server is what an editor needs.
- **A separate Beam engine beside the external one.** Beam is Lean's server; two clients would
  duplicate the framing, the documents, the deadlines and the recovery for one set of arguments.
- **Spawning through `lake serve` or `lake env lean --server`.** That leaves a `lake` parent of about
  55 MB alive for the server's lifetime (EN1) and makes the child we signal not the server; one
  `lake env printenv` gives the same environment.
- **Restarting the whole server when a request hangs.** That would end every other open document's
  worker; re-sending the one document makes the server replace only its worker.
- **One document at a time (`didClose` on every switch)**, as before: every switch back re-elaborated
  the file from its imports, which the pool exists to avoid.
- **The editor's version numbers on the wire**: a re-send for recovery needs a version the editor's
  next edit cannot reuse.

## Measurements

Engine-suite lanes (`tests/engine/run.sh`), each against a copy of its fixture:

| Lane | Toolchain, route | Checks |
|---|---|---|
| `beam436` | 4.36.0-rc2, beam | 15 passed (route, start, idle, diagnostics, goals at 9:2, structured goals, a killed worker: the request ends at 4.0 s and the file is checked again, the server killed: exit reported, restart with another pid, diagnostics and goal again, shutdown; Broken.lean's two errors at the positions `lake env lean` reports) |
| `oldtclsp` | 4.34.1, plain | 12 passed, and the pool run through the bridge: 6 passed (one server for two files, a worker per file, Back without elaborating, a closed tab closes its document, the quit ends the server) |
| `oldtc48` | 4.8.0, plain | 12 passed (after the handshake fix; before it the server exited at start) |

Elaboration time on `beam436`, with `scripts/elab-parity.sh --kind external --server` (the owner's
decision 55: the yardstick is `lean` with the language server's options, the `leansrv` column:
`-Dinternal.cmdlineSnapshots=false -DElab.inServer=true`, here with Beam's
`--plugin=… -Dexperimental.module=true` as well); interleaved runs under the timing lock:

| File | `lean` | `leansrv` | IDEiL (external, Beam) | IDEiL / `leansrv` | Diagnostics | Load |
|---|---|---|---|---|---|---|
| `Uses.lean` (the fixture's largest module, 12 lines; 5 runs) | 0.28 s | 0.24 s | 0.53 s (0.51-0.55) | 2.21 | same | 14.3-15.6 |
| `Broken.lean` (5 runs) | 0.23 s | 0.23 s | 0.51 s (0.50-0.57) | 2.22 | same (2 errors) | 14.3-15.3 |
| `Big.lean`, 900 lines made in the copy for this measurement (300 `omega` proofs; 3 runs) | 1.60 s | 1.75 s | 2.13 s (2.06-2.80) | 1.22 | same | 12.5-14.3 |

**The 1.2 budget is not met on the fixture**: its modules take a quarter of a second, and the fixed
cost of Lean's server mode is about as much again — the file worker's own `lake setup-file` (0.14 s
measured alone), a second `lean` process, the handshake. That cost is Lean's server's, not the
client's: a raw session with Lean's server and Beam's plugin, driven by a 40-line script
(initialize, didOpen, waitForDiagnostics, shutdown), took a median of 0.56 s on `Uses.lean` at load
11 (IDEiL: 0.58 s in the same stretch), and on `Big.lean` 2.35-4.14 s wall with 6.3-6.7 s user and
2.6-4.3 s system time, where IDEiL took 2.98-5.24 s wall with 5.3-6.8 s user and 3.4-6.8 s system
(load 18-21: the wall times spread too much to rank, the CPU times match). The higher CPU of both
over `lean` is the server mode's own (snapshot reporting through two processes). On the 900-line
module, where the start cost is amortised, IDEiL is at 1.22 × `leansrv`. VS Code pays the same server
start. The end-of-round batch re-measures on a quiet machine.

## Defaults taken, pending the owner's review

1. **A Lake project with no `lean-toolchain`** uses IDEiL's engines, and the external engine (when
   chosen) runs IDEiL's own `lean` by full path, never elan's default toolchain (which can mean a
   download, and differs between machines). VS Code's extension would ask elan for its default.
2. **A toolchain whose name has no version** (a nightly, a linked toolchain) gets Beam when its
   directory carries the plugin; a toolchain older than 4.36 with a plugin file gets the plain server.
3. **The infoview's structured goals on Beam** come from `$/lean/goalsPrev` (the goals before the
   tactic at the cursor, as the infoview shows them at a tactic's start); where Beam answers none or
   an empty list, the infoview falls back to `$/lean/plainGoal`'s text.
4. **A document stays open on the server while a tab holds it**, and is closed (its worker ends)
   when its last tab closes; the project's server ends with the project's last tab (decision 32's
   rule, applied per file through Lean's own workers).
5. **IDEiL's 4.35.0 projects are unchanged**: their default engines, and `lean` from `PATH` when the
   external engine is chosen for them.
6. **The engine label** reads `external` as before; the status label of the engine itself is
   `lean --server + beam (pid N)` on the Beam route (EN4 writes the user-facing messages).

## Not verified

- The GUI end to end on a 4.36 project (the engine is reached through the same bridge path as the
  engine-suite pool run; no GUI script was run).
- 4.36.0 stable (not released); 4.3.0 (4.8.0 was the older sanity toolchain).
- Mathlib-sized projects on the external engine: the fixtures are small.
- The elaboration ratio on a quiet machine.
