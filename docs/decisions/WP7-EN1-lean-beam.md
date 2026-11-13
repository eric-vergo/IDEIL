# WP7-EN1: the 4.36 toolchain, the beam436 fixture, and how IDEiL talks to lean-beam

Decision 6 of PLAN-7: projects on Lean 4.36 or newer get their engine through the FRO's lean-beam; decision 7: the
4.36 toolchain is installed beside 4.35.0 with `elan toolchain install` and nothing bumps IDEiL's own toolchain.
This file records what was installed, the fixture, what lean-beam is when one runs it, the measured numbers, and
the interface contract EN2 implements and EN3 completes. It is the input of EN2, EN3, EN4 and TR5.

Everything below was observed on this machine on 2026-11-12 unless it is marked *(docs)*: those statements come
from lean-beam's own documentation at the bundled source commit
[`a9645d2`](https://github.com/leanprover/lean-beam/tree/a9645d2033815fea9a91ce67f7e5f5c8b9eacc85) (README,
`docs/STATUS.md`, `docs/MCP.md`, `docs/COMPATIBILITY.md`, `skills/lean-beam/SKILL.md`), which is a secondary
source for behaviour. The probe and its raw output are in `docs/research/round7/en1/` (`beam_probe.py`,
`evidence/`).

## 1. The toolchain

| | |
|---|---|
| Name (elan) | **`leanprover/lean4:v4.36.0-rc2`** |
| Directory | `~/.elan/toolchains/leanprover--lean4---v4.36.0-rc2` |
| Lean | `Lean (version 4.36.0-rc2, arm64-apple-darwin24.6.0, commit b35cb10cf2ced51a2fd1880cfdbf75c71ab7a35a, Release)` |
| Lake | `Lake version 5.0.0-src+b35cb10 (Lean version 4.36.0-rc2)` |
| Why this one | 4.36.0 is not released (the newest release on 2026-11-12 is v4.36.0-rc2 of 2026-10-27). Beam entered the release toolchains with [lean4#15665](https://github.com/leanprover/lean4/pull/15665), merged 2026-10-27, after rc1 (2026-10-14); rc2 ships it (checked: `bin/lean-beam` is present) |
| Download | `lean-4.36.0-rc2-darwin_aarch64.tar.zst`, **637,514,990 bytes (608 MiB)**, fetched by elan from `releases.lean-lang.org` (the size is the GitHub release asset's of that name; the copy
elan fetched was not weighed separately). Installed size **3.0 GiB** (`du -sh`). No other download |
| How | `elan toolchain install leanprover/lean4:v4.36.0-rc2` (elan 4.2.3). `~/.elan/settings.toml` is unchanged before and after: `default_toolchain = "leanprover/lean4:stable"`, no overrides. IDEiL's `lean-toolchain` stays `leanprover/lean4:v4.35.0` (diff in section 9) |

The Beam part of the toolchain (sizes from `ls -l`; the record is `lib/lean-beam/provenance.json`, copied to
`evidence/provenance.json`):

| File | Size | Role |
|---|---|---|
| `bin/lean-beam` | 2,119,312 | the CLI (`lean-beam 0.2.0`) |
| `bin/beam-daemon` | 3,419,776 | the CLI's per-project daemon |
| `bin/lean-beam-mcp` | 5,120,720 | the MCP server over stdio (`lean-beam-mcp 0.2.0`, MCP `2026-07-28` preferred) |
| `lib/lean-beam/libbeam_Beam_LSP.dylib` | 1,094,480 | **the plugin** that Lean's server loads (`--plugin=`) |
| `lib/lean-beam/LICENSE` | 9,159 | Apache License 2.0 |
| `lib/lean-beam/provenance.json` | 2,062 | source commit `a9645d2033815fea9a91ce67f7e5f5c8b9eacc85`, hashes of every file above |

Licence: the file begins "Apache License / Version 2.0, January 2004 / http://www.apache.org/licenses/"; the
README ends "Apache-2.0. See [LICENSE](LICENSE)." IDEiL does not bundle or copy Beam: it runs the binaries of
the project's own toolchain, so no notice is needed in `docs/THIRD-PARTY.md` until IDEiL ships any part of it.

## 2. The fixture `tests/fixtures/beam436/`

Made with that toolchain's `lake new beam436 lib` (scratch `HOME`), then trimmed to the files the other Lake
fixtures keep (no `.github/`, `README.md`, `.gitignore`); `lake-manifest.json` is the one `lake build` wrote. No
dependencies, no Mathlib. `lean-toolchain` is `leanprover/lean4:v4.36.0-rc2`, as `lake new` wrote it.

| Module | Content |
|---|---|
| `Beam436/Basic.lean` | `hello`; `double` with a docstring; `double_eq` (a finished tactic proof) |
| `Beam436/Uses.lean` | imports Basic: `double_add` (finished proof), `double_pos` (a `sorry`), `quadruple` (uses `double` twice) |
| `Beam436/Broken.lean` | imports Basic, not in the library root: a type error and a `decide` that fails |
| `Beam436.lean` | the root: imports Basic and Uses |

Runs use a copy (`cp -c -R tests/fixtures/beam436 /tmp/<name>`), built once with the toolchain's `lake build`
(builds with one warning, `declaration uses 'sorry'`; Broken is not built). `lake env lean Beam436/Broken.lean`
reports exactly the two errors.

## 3. What lean-beam is, observed

Beam is not one server. It is three front ends over one thing: **Lean's own language server with Beam's plugin
loaded**. The CLI daemon and the MCP server both start the same child:

```
<toolchain>/bin/lean --server --plugin=<toolchain>/lib/lean-beam/libbeam_Beam_LSP.dylib -Dexperimental.module=true
```

with the project root as the working directory and Lake's environment (`LEAN_PATH`, `LEAN_SRC_PATH`,
`LEAN_SYSROOT`, `LAKE`, `ELAN_TOOLCHAIN`, … — exactly what `lake env` sets; read from the running process with
`ps -E`). Its file workers are `lean --worker -p<plugin> -Dexperimental.module=true <uri>`. *(docs)* "Lean plugin
loading currently depends on `-Dexperimental.module=true`."

| Way in | Process tree | Transport | Documents | Observed |
|---|---|---|---|---|
| **A. The plugin in Lean's server** | `lean --server --plugin=…` (+ one `lean --worker` per open file) | LSP, `Content-Length` framing on stdio — the framing `Ideil.Engine.External` already speaks | the client's text (`didOpen` / `didChange`), unsaved edits included | every standard request Lean answers, plus Beam's eleven methods (section 4) |
| B. `lean-beam-mcp` | `lean-beam-mcp` → `lean --server --plugin=…` → workers | MCP: JSON-RPC, one object per line on stdio; lifecycle `2025-11-25` (`initialize`) or stateless `2026-07-28` | **the file on disk only** (`lean_update` / `lean_sync` read it) | 22 tools (`evidence/mcp/tools.json`); no completion, rename, semantic tokens, folding, inlay hints |
| C. `lean-beam` CLI | `lean-beam serve` (foreground owner) → `beam-daemon --port 0` → `lean --server --plugin=…` → workers | one process per command, JSON on stdout, human text on stderr | **the file on disk only** | the same operations as B; writes a session folder **`.beam/` into the project** (`lock`, `beam-daemon-startup.log`, mode 0700) |

*(docs)* "Beam reads only the on-disk file and never edits `.lean` sources" (SKILL.md); "Both commands read the
current on-disk file; neither applies or recovers speculative text" (MCP.md). An editor's engine must work on the
buffer, before it is saved: only A does.

## 4. Requests and answers (A, with transcripts)

Session: `initialize` (empty client capabilities), `initialized`, `didOpen` of Uses and Broken (version 1),
`textDocument/waitForDiagnostics` for each, then each request five times. Full transcript:
`evidence/lsp-plugin/transcript.jsonl`; summary with every latency: `evidence/lsp-plugin/summary.json`.

**Answered, with content checked:**

| Request | Answer on the fixture |
|---|---|
| `textDocument/publishDiagnostics` (notification) | Uses: the `sorry` warning at 8:8; Broken: both errors at 4:19 and 7:2, the texts `lake env lean` prints |
| `$/lean/fileProgress` (notification) | per command while elaborating; empty `processing` when done |
| `textDocument/waitForDiagnostics` `{uri, version}` | `{}` once that version is elaborated |
| `$/lean/plainGoal`, `$/lean/plainTermGoal` | the goal strings (`a b : Nat ⊢ a + b + (a + b) = a + a + (b + b)`) |
| `textDocument/hover` | `double (n : Nat) : Nat`, its docstring, `*import Beam436.Basic*` |
| `textDocument/definition`, `declaration` | `Basic.lean` 5:4–5:10 (cross-module) |
| `textDocument/typeDefinition` | `Nat` in the toolchain's `Init/Prelude.lean` |
| `textDocument/references` (with declaration) | Basic.lean (definition and both uses), Uses.lean (seven uses), Broken.lean (one, an open file) |
| `textDocument/documentHighlight`, `documentSymbol`, `foldingRange`, `semanticTokens/full` | as for 4.35 |
| `workspace/symbol` `double` | `double`, `double_eq`, `double_add`, `double_pos` with locations |
| `textDocument/completion` | items with `data` for `completionItem/resolve` |
| `textDocument/signatureHelp` | `(n : Nat) → Nat` at an argument |
| `textDocument/prepareRename`, `rename` | a `WorkspaceEdit` over Basic, Uses and Broken |
| `textDocument/codeAction`, `inlayHint` | answered, empty on this fixture (Lean offers none at the `sorry`) |
| `$/lean/goalsPrev`, `$/lean/goalsAfter` (Beam) | structured goals: `{"goals":[{"goalPrefix":"⊢ ","hyps":[{"names":["a","b"],"type":"Nat"}],"target":"…"}]}` |
| `$/lean/runAt` (Beam) | at the `sorry`: `omega` → `success:false` with omega's message and the goal; `unfold double; omega` → `success:true`, `proofState.goals: []`; the file is not changed |
| `$/lean/todo` (Beam) | the `sorry` item with its goal and `runAtPosition` |
| `$/beam/waitForDiagnostics` (Beam) | `version`, `directImports: ["Beam436.Basic"]`, `hasFatalSnapshot`, `saveReadiness` (with the current diagnostics) |
| an unsaved edit (`didChange` version 2, `sorry` replaced) | diagnostics of version 2: none; `waitForDiagnostics` returns in ≈ 0.2 s |

Excerpts (sent `>`, received `<`, verbatim but for line breaks):

```
> {"id":104,"method":"$/lean/runAt","params":{"textDocument":{"uri":"file:///private/tmp/en1-beam436/Beam436/Uses.lean","version":1},
   "position":{"line":9,"character":2},"text":"omega"}}
< {"id":104,"result":{"messages":[{"severity":"error","text":"omega could not prove the goal:\na possible counterexample may satisfy
   the constraints\n  a ≥ 1\nwhere\n a := ↑n"}],"proofState":{"goals":[{"goalPrefix":"⊢ ","hyps":[{"names":["n"],"type":"Nat"},
   {"names":["h"],"type":"0 < n"}],"target":"0 < double n"}]},"success":false,"traces":[]}}
> {"id":114,"method":"$/lean/todo","params":{"textDocument":{"uri":"file:///…/Uses.lean","version":1}}}
< {"id":114,"result":{"items":[{"kind":"sorry","message":"syntactic sorry","proofState":{"goals":[…"target":"0 < double n"}]},
   "range":{"start":{"line":9,"character":2},"end":{"line":9,"character":7}},"runAtPosition":{"line":9,"character":2}}],
   "range":{"start":{"line":0,"character":0},"end":{"line":12,"character":0}},"version":1}}
> {"id":119,"method":"$/beam/waitForDiagnostics","params":{"uri":"file:///…/Uses.lean","version":1}}
< {"id":119,"result":{"directImports":["Beam436.Basic"],"hasFatalSnapshot":false,"saveReadiness":{…,"saveReady":true,
   "saveReadyReason":"ok",…},"version":1}}
```

The plugin registers exactly these methods (from the dylib's strings, matching `Beam/LSP/Plugin.lean` at
`a9645d2`): `$/lean/runAt`, `$/lean/runWith`, `$/lean/releaseHandle`, `$/lean/goalsPrev`, `$/lean/goalsAfter`,
`$/lean/todo`, `$/beam/waitForDiagnostics`, `$/beam/saveArtifacts`, `$/beam/saveReadiness`,
`$/beam/importBasis/capture`, `$/beam/importBasis/check`. The last four serve Beam's checkpoint `save`; IDEiL has
no use for them (Build is `lake build`).

**Errors (codes as received):**

| Case | Answer |
|---|---|
| `runAt` naming an older version | `-32801` (ContentModified) "document version mismatch: requested version 1, accepted version 2" |
| `runAt` outside the document | `-32602` "position (999, 0) is outside the document: line 999 is beyond the last line 13" |
| an unknown method | `-32601` "No request handler found for '$/lean/noSuchMethod'" |
| a request for a file not open | `-32801` "Cannot process request to closed file '…'" |
| `waitForDiagnostics` with `{textDocument:{uri}}` | `-32602` "Cannot parse request params" (it takes `{uri, version}`) |
| the file worker killed (`SIGKILL`) | **no answer and no notification**: a hover waited 30 s (the probe's limit) and got nothing; the next `didChange` started a new worker, its diagnostics came in 4.9 s, hovers worked again (`evidence/lsp-crash/`) |

**Server-to-client requests** the client must answer (the probe answers `null`): `client/registerCapability`
(once), `workspace/inlayHint/refresh` and `workspace/semanticTokens/refresh` (after every elaboration).
`shutdown` + `exit` end the server with exit code 0 within 0.1 s.

## 5. Measured

**The machine was heavily loaded throughout** (15–20 agents at work): the timed stretch ran under the machine-wide
timing lock from 21:38 to 21:41 at **load averages 71–101** (1-minute) on 24 cores; the other probe runs were at
75–93. Every number is the observed one and is noisy: start-up figures of repeated runs differ by a factor of up
to 30. They show orders of magnitude, not budgets; the end-of-round batch re-measures on a quiet machine.
Raw: `evidence/timed/` (summaries, `load.txt`, `cli.txt`, `lean-cli.txt`) and the other `evidence/` folders.

| What (fixture copy, built) | A: LSP + plugin | A without the plugin (`lean --server`) | B: MCP | C: CLI |
|---|---|---|---|---|
| Start to `initialize` answered | 0.14–4.8 s (6 runs) | 0.15 s | 0.06–0.16 s | `serve` to "running" 2.1 s |
| Start to diagnostics of Uses and Broken (two workers, cold) | 4.6–21.2 s (5 runs) | 4.6 s (1 run) | `lean_sync` of Uses, cold: 3.9–4.3 s | first `sync` 9.2–12.8 s |
| An unsaved edit to its diagnostics (Uses) | 0.21–0.26 s | 0.22 s | — (disk only) | — (disk only) |
| Warm request, median of 5 | hover 1.5 ms, definition 6 ms, references 26 ms, completion 51 ms (first 375 ms), `plainGoal` 7 ms, `goalsPrev` 6 ms, `runAt` 8 ms, `todo` 11 ms, workspace symbol 72 ms | the same order (hover 20 ms, completion 40 ms; the medians move with the load) | goals 33 ms, hover 14 ms, definition 39 ms, references 26 ms, todo 22 ms, `run_at` 23 ms, sync 4 ms | 290–640 ms per command (a process start each; `--version` alone 156 ms) |
| Memory (RSS) with two files open | server 113 MB + 401 + 403 MB workers (+ 58 MB `lake env` parent) = 975 MB | server 78 MB + 398 + 399 MB (+ 57 MB) = 931 MB | `lean-beam-mcp` 64 MB + server 95 MB + one worker 405 MB = 547 MB (one file) | `lean-beam` 58 MB + daemon 62 MB + server 338 MB + two workers 402–406 MB = 1.27 GB |
| `shutdown` + `exit` to exit | 31–109 ms, exit code 0 | 62 ms | EOF to exit 134–189 ms | `stop` 378 ms |

The batch compiler for comparison (EN2's budget is "within 1.2 × `lean`"): `lake env lean` on `Basic.lean`
3.8–8.2 s, on `Uses.lean` 2.2–7.7 s (three runs each, same stretch) — mostly process start and importing `Init`
under load; the server's 4.6 s for two files at once is of the same order. The plugin costs ≈ 35 MB in the server
process; its start-up cost could not be separated from the load noise.

## 6. The options for EN2

| | A. LSP with the plugin (recommended) | B. MCP | C. CLI |
|---|---|---|---|
| Unsaved buffer | yes (`didChange`) | no — disk only | no — disk only |
| Diagnostics as they come | yes (`publishDiagnostics`, `fileProgress`) | counts; items with `diagnostics_in_result` or log notifications | counts on stdout, text on stderr ("never parse it") |
| Hover, definition, references, symbols, goals, runAt, todo | yes | yes | yes |
| Completion, rename, semantic tokens, folding, inlay hints, code actions | yes (Lean's) | no (code actions only through `lean_todo` with a range) | no |
| Latency per request (warm) | the request itself (section 5) | the request plus the broker | a process start per command (section 5) |
| Reuse in IDEiL | `Ideil.Engine.External`'s client, framing, `Content-Length` cap (H2), position conversion, version texts | a new line-framed JSON-RPC client and MCP envelopes | a process per request |
| Writes into the project | nothing | nothing | `.beam/` |
| Beam's own guidance | "prefer the wrapper over raw LSP" — written for agents | the agent interface | the agent interface |
| Interface stability | `$/lean/*` methods are Beam's plugin surface, beta; tied to the toolchain the project names, so client and plugin always come from one toolchain | MCP schema closed and versioned, beta | beta |

**Recommendation: A.** EN2 runs the project's toolchain `lean` with Beam's plugin and speaks LSP to it, i.e. a
variant of `Ideil.Engine.External`: same client, same framing, plus the plugin arguments, Beam's structured goals
and (EN3) `runAt` / `todo`. B and C are built for agents that edit files on disk; an editor's engine must answer
on the buffer as typed, and needs completion, which only A offers. B is the right way in for the later "host Beam
for AI agents" item (ROUND7-OPPORTUNITIES; out of round 7): IDEiL would start `lean-beam-mcp` beside its own engine,
not instead of it. C is not recommended for anything in IDEiL.

## 7. The contract EN2 implements

1. **Routing** (`Ideil/Project/Engines.lean`): a workspace whose `lean-toolchain` names 4.36 or newer and whose
   toolchain directory has `lib/lean-beam/libbeam_Beam_LSP.dylib` → the Beam engine. Without the plugin (a 4.36
   toolchain built without Beam, a Windows toolchain) → EN4's limited engine with its message, never a crash.
2. **Start**: `<toolchain>/bin/lean --server --plugin=<toolchain>/lib/lean-beam/libbeam_Beam_LSP.dylib
   -Dexperimental.module=true`, by full path (never through elan's proxy), cwd the workspace root, with Lake's
   environment for that workspace: run the toolchain's `lake env` once (as `Ideil.Project.searchPath` already
   runs Lake) and pass its variables, or spawn through `<toolchain>/bin/lake env <lean> …` (the probe did; it
   leaves a `lake` parent of ≈ 55 MB alive for the server's lifetime). Through TR6's chokepoint: trusted folders
   only (`runAt` runs arbitrary Lean, including IO; *(docs)* "Beam is for non-adversarial development").
3. **Handshake**: `initialize` (`rootUri` the root; no client capabilities needed for what is below),
   `initialized`. Answer every server request (`client/registerCapability`, `workspace/*/refresh`) with `null`.
4. **Documents**: `didOpen` (version from 1), full-text `didChange` (the server also accepts incremental,
   `textDocumentSync.change = 2`), `didClose`. Positions are LSP: zero-based lines, UTF-16 characters — as the
   external engine already converts.
5. **Diagnostics and progress**: fold `publishDiagnostics` and `$/lean/fileProgress` as `External` does;
   `waitIdle` = `textDocument/waitForDiagnostics {uri, version}`.
6. **Goals**: `$/lean/goalsPrev` / `$/lean/goalsAfter` `{textDocument:{uri,version}, position}` give structured
   hypotheses and targets (no need to parse `plainGoal`'s text); they need the exact current version (else
   `-32801`). `$/lean/plainGoal` remains available as the fallback.
7. **Timeouts**: every request has a deadline and is cancelled with `$/cancelRequest` when it passes; a killed
   worker produces no error, only silence (section 4). On a timeout of a goals or hover request, re-send the
   document (`didChange` with the same text and a new version) to make the server start a new worker.
8. **Errors**: `-32801` (stale version, closed file) → retry once on the current version, else show nothing;
   `-32602`, `-32601` → a programming error, logged; a dead server → `status.lastError`, `restart` respawns.
9. **Shutdown**: `shutdown`, then `exit`; kill after a bounded wait (as `Client.Link.stop`).
10. **Process facts for EN6 and FE7**: one server per project (it starts one worker per open file and keeps it
    while the file is open); the pool member is the project, not the document.

**For EN3:** hover, definition, declaration, type definition, references, document highlight, completion (+
`completionItem/resolve`), signature help, document and workspace symbols, rename and prepare-rename, semantic
tokens, folding ranges and code actions are Lean's own requests and are answered (section 4). Beam adds `runAt`
(try a tactic without editing), `runWith` / `releaseHandle` (continue from a probe), `todo` (sorries, holes,
errors, incomplete proofs, each with its goal). **Not answered by Beam or Lean on this toolchain:** nothing of
what IDEiL's `Engine` interface asks for is missing; IDEiL-only features of the embedded engine
(`elabResult`, `declStatus`, `auditDecls`, `kernelCheck`, `verify`, `hoverGoalTerm`, `goalsStructuredAt` with
spans) have no LSP counterpart and stay unavailable for Beam projects, shown as unavailable, as for the external
engine today. Inlay hints and code actions were answered but empty on the fixture: whether Lean offers them in a
given place is Lean's matter, not a limit of Beam.

## 8. For TR5

- The second toolchain's elan name is `leanprover/lean4:v4.36.0-rc2`, its directory
  `~/.elan/toolchains/leanprover--lean4---v4.36.0-rc2`.
- Beam resolves the project's toolchain through `ELAN_HOME` (default `$HOME/.elan`). With a scratch `HOME` and
  no `ELAN_HOME`, `lean-beam serve` and `lean-beam doctor` fail: "project target 'leanprover/lean4:v4.36.0-rc2' is
  unavailable locally" (`setupError`). With `ELAN_HOME` set to a scratch folder whose
  `toolchains/leanprover--lean4---v4.36.0-rc2` is a **symbolic link** to the installed directory and whose
  `settings.toml` names that toolchain as default, `lean-beam doctor` resolved it (target membership "present",
  the linked `lean` and plugin). Route A does not use elan at all when spawned by full path.
- `lake new` on this toolchain writes `leanprover/lean4:v4.36.0-rc2` into `lean-toolchain`.

## 9. What was not changed

`git diff claude/ideil-research-scope-az6yia -- lean-toolchain lakefile.lean lake-manifest.json manual/lean-toolchain
manual/lakefile.lean manual/lake-manifest.json` is empty on this branch. `~/.elan/settings.toml` is unchanged; no
`elan default`, no override.

## Defaults taken, pending the owner's review

1. **Route A, not MCP or the CLI**, as EN2's way in (section 6). Matches VS Code, which talks LSP to Lean's server,
   and the plan's "EN2 isolates Beam behind IDEiL's engine interface".
2. **Older toolchains stay limited** (decision 6) although the observation shows that route A without the plugin is
   plain `lean --server`, which already answers hover, definition, references and completion on every toolchain.
   EN4 shows the limited message as planned; whether to lift the limit is the owner's call (question in the
   hand-back), not taken here.
3. **The release candidate** `v4.36.0-rc2` is the toolchain until 4.36.0 is released; EN2's routing tests the
   version as "4.36 or newer" so the final release needs no code change.

## Not verified

- 4.36.0 stable: not released yet; behaviour on it is not checked. The rc1 toolchain was not downloaded; that it
  lacks Beam is inferred from the dates of lean4#15665 and rc1.
- Large files and Mathlib-sized projects on 4.36: the fixture has three short modules; no 4.36 Mathlib exists here
  (and fetching one is out of this package's allowance).
- `runWith`, `releaseHandle` and the four save / import-basis methods were not called.
- Cancellation (`$/cancelRequest`) of a long `runAt` was not tried; *(docs)* cancellation is cooperative.
- What happens when the server process itself (not a worker) is killed: not tried; the external engine's restart
  path is assumed to apply.
- Beam's behaviour with workspace trust off (TR6) is IDEiL's matter; Beam itself has no trust notion.
- The MCP `2026-07-28` stateless protocol was not exercised (the probe used `2025-11-25`).
- A standalone Beam install for 4.34 / 4.35 projects *(docs: supported window 4.34–4.36)* was not tried and is
  outside decision 6.
- Memory was sampled with `ps` RSS (shared pages counted in each process), not with a footprint tool.
