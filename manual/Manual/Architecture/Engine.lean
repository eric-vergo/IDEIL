/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta
import Ideil.UI.EngineBridge.Types
import Ideil.UI.EngineBridge.Poll
import Ideil.UI.EngineBridge.Ops
import Ideil.Engine
import Ideil.Engine.Types
import Ideil.Engine.Client
import Ideil.Engine.Protocol
import Ideil.Engine.Embedded
import Ideil.Engine.Embedded.Requests
import Ideil.Engine.Embedded.Goals
import Ideil.Engine.Embedded.GoTo
import Ideil.Engine.Embedded.Tokens
import Ideil.Engine.Embedded.Completion
import Ideil.Engine.Embedded.Status
import Ideil.Engine.Embedded.Spans
import Ideil.Engine.Embedded.GoalHover
import Ideil.Engine.Embedded.CodeActions
import Ideil.Engine.External
import Ideil.Engine.Beam
import Ideil.Engine.External.Nav
import Ideil.Engine.Supervised
import Ideil.Engine.SharedRuntime
import Ideil.Engine.RuntimePins
import Ideil.Engine.Pool
import Ideil.Engine.Worker
import Ideil.Engine.SrcPath
import Ideil.Project.Engines

open Verso.Genre Manual
open Verso.Genre.Manual.InlineLean
open IdeilManual

#doc (Manual) "The Engines" =>
%%%
tag := "arch-engine"
htmlSplit := .never
%%%

An *engine* is what runs Lean for IDEiL: it elaborates one document and answers questions about
it — diagnostics, goals, hovers, definitions, completions, semantic tokens, the outline,
references and renames, declaration status, code actions, kernel checks. {api}`Ideil.Engine` defines
one interface for this and three implementations of it, and the editor talks to the interface
only. The three differ in where Lean runs:

: Embedded ({api}`Ideil.Engine.Embedded`)

  In IDEiL's own process, through the toolchain's incremental elaboration API. The fastest
  answers and the richest ones (it can look at the elaborated environment directly), at the price
  of sharing the editor's memory with Lean.

: Supervised ({api}`Ideil.Engine.Supervised`, {api}`Ideil.Engine.Worker`)

  The embedded engine in a child process, `ideil-engine --serve`, driven over a line-based JSON
  protocol. The same answers as embedded, but its memory can be reclaimed by ending the process.
  This is IDEiL's default.

: External ({api}`Ideil.Engine.External`, {api}`Ideil.Engine.Beam`)

  The project toolchain's own language server, `lean --server`, driven over LSP as VS Code drives
  it: with lean-beam's plugin from Lean 4.36 on, plain on older toolchains. It answers
  diagnostics, goals, the outline, hovers, definition, references, completion, rename, code
  actions and semantic tokens (structured goals and the scratchpad with Beam only); it has no
  second checker and no declaration marks. It runs any toolchain, so it is the engine for
  projects on a Lean version other than IDEiL's.

```
                ┌────────────── Engine ──────────────┐
  editor ─────▶ │ openDoc · update · status · diags  │
  (UI thread)   │ goalsAt · hoverAt · … · shutdown   │
                └───┬────────────┬────────────┬──────┘
                    │            │            │
                Embedded     Supervised    External
              (in process)       │            │
                           JSON lines     LSP over
                            on a pipe      a pipe
                                 │            │
                       ideil-engine      lean --server
                        --serve
```

# The Interface
%%%
tag := "arch-engine-interface"
%%%

{name}`Ideil.Engine.Engine` is a structure of `IO` functions — a record of closures over the
implementation's state, not a type class — so the editor can hold one, replace it by another on
the fly (Restart, a change of engine), and wrap it in tests. Its contract, stated in
{api}`Ideil.Engine.Types`, is what makes an editor built on it responsive:

* *One document.* {name}`Ideil.Engine.Engine.openDoc` opens (or replaces) the document and
  {name}`Ideil.Engine.Engine.update` replaces its whole text under an increasing version. The
  editor keeps one supervised engine, and so one worker, per open tab
  ({ref "arch-engine-pool"}[A Worker per Open Document]): a tab switch makes that tab's engine the
  active one without elaborating the file again. The embedded engine (one per process) and a
  project's external server are shared, and follow the document shown.
* *Mutations never block on elaboration.* `openDoc` and `update` hand the text over and return;
  elaboration runs in background tasks. {name}`Ideil.Engine.Engine.status` (busy, how far
  elaboration got, the last error, a label for the status bar, a one-shot note) and
  {name}`Ideil.Engine.Engine.diagnostics` (the latest diagnostics, possibly partial while busy)
  only read state and never wait.
* *Finished is said, never inferred.*
  {name Ideil.Engine.EngineStatus.finished}`EngineStatus.finished`
  is the version whose check the running engine states as finished: the embedded engine at the
  end of a reporter that walked that version's whole tree, the supervised engine from what its
  live worker pushed for the version it was last given (cleared by every mutation, start, kill and
  end of the worker), the external engine from the server's own progress or answer for the
  current version. `busy = false` alone means nothing: a worker whose output ended and whose
  exit is not reported yet, or one just started, has finished nothing. The editor shows a file as
  checked only on this statement.
* *The inputs can be asked about.* {name}`Ideil.Engine.Engine.inputs` says whether the `.olean`
  files the current check imported, outside the toolchain's own library, are still the files on
  disk, by modification time and size as they were when the header was imported
  ({name}`Ideil.Engine.InputsState`; one `stat` per file in the engine's process, the list made
  once per import; a file written while the import ran counts as changed). A header whose
  imports could not be loaded lists what it looked for, each file as absent, and its appearance
  counts as changed ({name}`Ideil.Engine.Embedded.listLookedFor`), so a build that was still
  writing the imports is noticed once it has. The external engine does not track them.
* *Queries block at most for a timeout.* {name}`Ideil.Engine.Engine.goalsAt`, `hoverAt`,
  `definitionAt`, `completionsAt` and the rest wait at most for the engine's goal timeout (five
  seconds by default) and answer a default — `none`, an empty array — when it passes, so a slow
  answer is a missing answer, never a frozen window.
* *Threads.* Queries may be called concurrently from several background tasks; mutations must
  come from one thread. A new version cancels the queries still running on the old one.
* *Positions* are {name}`Ideil.Engine.Pos`: 0-based lines and 0-based *codepoint* columns, as
  everywhere in IDEiL. The engines convert to and from UTF-8 offsets and the LSP's UTF-16 units at
  their boundary ({name}`Ideil.Engine.Pos.toLsp`, {name}`Ideil.Engine.Pos.ofLsp`), and normalise
  `\r\n` to `\n` before elaborating.

Every field other than the core eight has a default that answers "unsupported", so an engine
implements what it can and the editor degrades gracefully: the external engine answers every field
Lean's language server has a request for ({ref "arch-engine-external-nav"}[Navigation over the
Language Server]), and the features only IDEiL's own engines have — declaration status, audits,
kernel checks, verification, goal hovers and goal spans, which need the elaborator's environments
and info trees in IDEiL's process — say that they need a project on Lean 4.35.0.
The answer types — {name}`Ideil.Engine.Diagnostic`,
{name}`Ideil.Engine.StructuredGoals`, {name}`Ideil.Engine.HoverInfo`,
{name}`Ideil.Engine.Location`, {name}`Ideil.Engine.Completions`, {name}`Ideil.Engine.Tokens`,
{name}`Ideil.Engine.Symbol`, {name}`Ideil.Engine.DeclStatuses`, {name}`Ideil.Engine.CodeAction`
and the others — are plain data with JSON instances, which is what lets the supervised engine send
them over a pipe unchanged.

# The Embedded Engine
%%%
tag := "arch-engine-embedded"
%%%

The embedded engine elaborates with `Lean.Language.Lean.process`, wrapped in the toolchain's
incremental processor, so an edit re-elaborates only from the first changed command: the
snapshots of the unchanged prefix — and, when the `import` lines are unchanged, the imported
environment — are reused. Every version gets a *reporter*, a background task that walks the tree
of elaboration snapshots in order, waits on each, and turns its messages into diagnostics with
the same toolchain code the language server uses; `status` and `diagnostics` only read what the
reporter has filled in. Elaboration is asynchronous (`Elab.async`), as in the language server and
`lean`: proofs and kernel checks run as tasks on all cores, so the snapshot tree gains children
whose messages arrive out of source order, and the engine sorts the diagnostics by position
before anyone reads them; `IDEIL_ELAB_ASYNC=0` gives the single-threaded order back. A version
that reuses the header reports the header's messages again
({name Ideil.Engine.Embedded.headerAgain}`Embedded.headerAgain`), so a deprecated import's warning
stays after an edit below the header.
{file}`scripts/elab-parity.sh` measures a file's elaboration against `lean` run as the language
server
runs it, which is what VS Code does: `lake env lean` with the server's options
(`-Dinternal.cmdlineSnapshots=false -DElab.inServer=true`) and the project's own options, the
baseline of its gate; plain `lean` is reported beside it.

The editor's requests run the toolchain's own request handlers in process
({api}`Ideil.Engine.Embedded.Requests`): each gets a fresh request context over the current snapshot
and
a cancellation token, and a new version cancels the ones still running, which then answer `none`.
Where the toolchain's handlers do not give what an editor needs, the engine has its own code, each
in a module of its own:

: Goals (`Embedded.Goals`, `Embedded.Spans`, `Embedded.GoalHover`)

  Structured goals — hypotheses and targets printed at the infoview's width, with what is new in
  or gone after the tactic marked — and, for each printed type, the spans of its subterms read off
  the delaborator's tags, so that hovering over a subterm of a goal can be answered lazily, on
  request, with its type, docstring and definition.

: Navigation (`Embedded.GoTo`)

  Go to definition, references, rename and the outline. Definitions are resolved to source files
  through the project's source roots ({ref "arch-project-workspace"}[Workspaces and Lake]) rather
  than the toolchain's lookup, which searches next to the running executable and would lose every
  toolchain target when that executable is IDEiL.

: Completion and tokens (`Embedded.Completion`, `Embedded.Tokens`)

  Completion ranks items by how well they match what is typed (the server sets no ranking of its
  own) and resolves the first few for their types; semantic tokens are decoded from the LSP's
  delta encoding into codepoint tokens for the lexer overlay
  ({ref "arch-lang-lex"}[the Lean lexer]). Both use the finished prefix of a file that is still
  elaborating, and never wait.

: Declaration status (`Embedded.Status`)

  Per declaration, worst first: pending, an error, a `sorry`, a warning, accomplished (the proof
  carries Lean's goals-accomplished mark) or ok; its axioms; and the kernel's verdict when a
  kernel check ran. The command chain is walked without blocking; a command counts
  as finished only when its whole subtree of tasks has, and each finished command is classified
  once per version.

: Code actions (`Embedded.CodeActions`)

  Every registered provider (core's "Try this", `#guard_msgs`, Mathlib's and Batteries' through the
  environment), plus IDEiL's own fix for unused variables; each action is normalised to codepoint
  edits of this document, and one that would touch another file stays in the list marked
  unavailable.

The embedded engine is also where `#eval` results meet IDEiL's IR interpreter
({ref "arch-rt-interp"}[The IR Interpreter]). One limit is deliberate: in the editor's own
process, a scratchpad command that runs code (`#eval`, `run_cmd`, …) is refused, because a runaway
evaluation there could neither be stopped nor kept from growing the editor's memory; the supervised
engine runs it in the worker instead. For the same reason the editor's embedded engine
(`IDEIL_ENGINE=embedded`, or the fallback when the supervised worker cannot start) refuses a file
whose imports bring precompiled libraries it cannot load in IDEiL's process, and says that the
supervised engine checks it.

# Starting in a Lake Project
%%%
tag := "arch-engine-start"
%%%

The embedded and supervised engines cannot ask Lake themselves: they are given the `.olean`
roots, the shared libraries and the source roots when they start
({ref "arch-project-workspace"}[Workspaces and Lake]). Lean's own server runs the full
`lake setup-file` for every file it opens and keeps nothing between files; on a Mathlib-sized
project that is about two seconds before the first line elaborates, most of it Lake checking that
every import is up to date. IDEiL pays it once per project:

: The first file of a project

  The full lookup ({name}`Ideil.Project.searchPath`): `lake --no-build setup-file` for the file and,
  beside it, one `lake env printenv`, whose `LEAN_PATH` (every package's library directory) and
  `LEAN_SRC_PATH` fill the project's record ({name}`Ideil.Project.ProjectRecord`) without making
  the lookup longer.

: A later file of the same project

  {name}`Ideil.Project.startSetup` returns the record's project-wide path at once, and the engine
  starts from it; the file's own `setup-file` then runs behind it at utility class
  ({name}`Ideil.Project.checkFile`, kept in {name}`Ideil.Project.ProjectInfo.check?`). When it
  answers, {name}`Ideil.Project.lateVerdict` decides: the same roots and no library the engine
  lacks — nothing visible happens; imports not built — the usual warning (the module named and
  the command that builds it) appears, late; other roots or a shared library — the bridge
  replaces the engine once with the file's own setup (now
  cached) and the message line says why. The answers of the replaced engine are dropped as on a
  tab switch, so no diagnostic from the quick start stays on the screen.

: A running engine pointed at another file

  A tab switch inside one workspace keeps the engine (the bridge's `switchOp`), whose
  setup is the first file's. {name}`Ideil.Project.ProjectInfo.recheck` judges the new file's own
  answer the same way, at once when it is cached.

What else `setup-file` reports goes to the engine as Lean's file worker uses it. Its `options` (the
lakefile's `leanOptions` for the file's package and library: `autoImplicit`, `warn.sorry`,
Mathlib's linter set) become the elaboration's options, under `Elab.async` and `Elab.inServer`
({name}`Ideil.Engine.Embedded.elabOpts`); a later file starts with the record's options, and a late
answer with other options restarts its engine. Until that answer arrives, and whenever Lake gives
no answer for a file, the editor shows what the engine finds as found without the project's
settings and no positive mark ({name Ideil.UI.EngineRun.noProject}`EngineRun.noProject`); the
`ideil-engine` program then exits 3 and gives no verdict in its kernel modes. Its `plugins` — the
shared libraries of precompiled
packages, which a Verso blueprint chapter imports fourteen of — are handed to the import, each once
per process, when the process can load them ({name}`Ideil.Engine.Embedded.hostsPlugins`, in
{api}`Ideil.Engine.Embedded.Plugins`). A plugin is linked against the toolchain's shared Lean
runtime,
`libleanshared.dylib`, so only a process that runs on that runtime can load it: the supervised
engine's default worker does ({ref "arch-engine-shared-runtime"}[The Shared-Runtime Worker]); the
built-in `ideil-engine` and the embedded engine carry the runtime statically, as every Lake
executable on macOS does, and elaborate such a file with those packages interpreted from their
`.olean` files — the same diagnostics as Lean's server, in about three times its time on a
blueprint chapter.

A project with precompiled libraries (a lakefile of the workspace turns `precompileModules` on or
declares an `extern_lib`, or a file's answer listed shared libraries or plugins) starts a later file
from the record only when the engine cannot load plugins: then a file elaborates the same way with
or without its own answer. An engine that loads them takes the full lookup for such a project's
files: a quick start would lack the plugins and, for a blueprint chapter, the library's own Lake
options, show wrong diagnostics until its late answer restarts it, and save nothing on the chapters
it restarts (measured on the Rokicki blueprint: the restart costs each chapter more than the
quick start saves a math file).

The lookup's Lake runs use four threads ({name}`Ideil.Project.lookupThreads`) unless
`LEAN_NUM_THREADS` is set: with one thread per core, Lake's up-to-date check of a Mathlib-sized
import graph spends tens of seconds of system time in the kernel's file-metadata locks when other
programs work on the disk at the same time.

The record and the per-file answers live in the app's process only. They are keyed by the
workspace root and hold while {file}`lakefile.lean`, `lakefile.toml`, {file}`lake-manifest.json` and
{file}`lean-toolchain` in the root keep their modification times and sizes; a finished build forgets
them ({name}`Ideil.Project.invalidate`). Every path that runs Lake here starts behind the
workspace-trust check of `createEngine` and `openOp`, so a folder in restricted mode runs no Lake
and gets no record.

# The Supervised Engine and Its Worker
%%%
tag := "arch-engine-supervised"
%%%

Lean never frees an imported environment inside a process. Each re-import — a change of `import`
lines, a restart, a second file — therefore adds the whole environment again (for Mathlib,
gigabytes), and an embedded engine in a long editing session grows without bound. The supervised
engine solves this by running the embedded engine in a child process and *replacing the process*
whenever it would import again: on restart, on an `openDoc` after the first, and on
an `update` whose import header differs ({name}`Ideil.Engine.Protocol.importKey`: the header's
words, with comments and layout ignored). A new worker is given the current document at its current
version, so to the editor a respawn looks like a slow update.

The worker (`ideil-engine --serve`, {name}`Ideil.Engine.Worker.serve`) reads one request per line
on standard input. Mutations run inline on the reader thread, in order; queries run on dedicated
threads, so a slow goal request never delays an update. Every line it writes goes out under one
lock. A poller pushes `status` and `diagnostics` every 50 ms when they change (diagnostics at most
ten times a second while busy), and the same push runs, forced, right before every response — so
the answer to `waitIdle` always follows the final diagnostics. The end of standard input (the
parent died) ends the worker.

A message's text is cut before it goes on the wire, in diagnostics pushes and in the scratchpad's
answers: each message to {name}`Ideil.Engine.Worker.msgMaxBytes` (256 KiB, its tail kept,
`msgTailBytes`) with a line `… [n more bytes of this message not shown: N in all]`, and one push to
{name}`Ideil.Engine.Worker.pushMaxBytes` (2 MiB). A line that still reaches the parent's cap
(16 MiB) is cut there; the file's diagnostics then show
{name}`Ideil.Engine.Supervised.lostMessagesDiag`, so no message is lost without a trace, and the
busy
state that line carried ends with it (`busy` and the progress line cleared).

## The Shared-Runtime Worker
%%%
tag := "arch-engine-shared-runtime"
%%%

The worker a supervised engine starts is chosen by
{name}`Ideil.Engine.SharedRuntime.workerCommand`. By default it is IDEiL's engine on the installed
Lean toolchain's own shared runtime, so that Lake's plugins can be loaded as Lean's server loads
them:

```
  ideil-engine-rt  <toolchain>/lib/lean  …/libideil_engine.dylib  --serve …
     │ dlopen by absolute path: libleanshared, _1, _2, libInit_shared, libLake_shared
     │ dlopen: libideil_engine.dylib (its @rpath/… references bind to those copies)
     └ ideil_engine_main → the engine's main; plugins later bind to the same copies
```

`ideil-engine-rt` ({file}`c/ideil_engine_rt.c`) is a small C program linked against the system's
libraries only, with no rpath; the supervisor passes it the toolchain's library folder and the
engine library, so no user's path is built into anything IDEiL ships. `libideil_engine.dylib` is
`ideil-engine`'s own objects linked as Lake links a plugin (the lakefile's `ideil-engine-lib`),
with `@rpath` install names and an exported entry ({file}`c/ideil_engine_entry.c`). A worker knows
it
may load plugins because the image that holds its Lean runtime is `libleanshared.dylib`
({name}`Ideil.Rt.runtimeIsShared`).

Before the first such worker, the supervisor checks the toolchain's five runtime libraries against
the sizes and sha256 that IDEiL's build recorded ({name}`Ideil.Engine.SharedRuntime.buildPins`, a
constant computed while {api}`Ideil.Engine.RuntimePins` is compiled, from the toolchain that
compiles
it): sizes first, the hashes (about 0.09 s for all five) only when every size matches
({name}`Ideil.Engine.SharedRuntime.verify`). The verdict is kept for the process with each file's
path, size and modification time ({name}`Ideil.Engine.SharedRuntime.check`); a later engine
stats the five files and reuses it, so a new tab costs nothing more.

When a library is missing or differs, or the launcher and the engine library are not beside the
running program, the engine runs the built-in `ideil-engine` instead, and the first engine of the
run shows the message once: the toolchain and its folder, what was wrong, and that Lake's plugins
are not loaded, so files that import precompiled packages check slower. A shared-runtime worker
whose launcher exits with {name}`Ideil.Engine.SharedRuntime.launchFailedCode` before it said
`hello` (a library that passed the check but does not load) is replaced by the built-in engine for
its document ({name}`Ideil.Engine.Supervised.Fallback`), and the rest of the run uses the built-in
engine; the message names the library's file and the loader's reason
({name}`Ideil.Engine.SharedRuntime.launchReason`).

The launcher's loads read no `DYLD_` variable: IDEiL starts it with every `DYLD_` variable
removed from its environment ({name}`Ideil.Engine.SharedRuntime.loaderEnv`), and the launcher
itself refuses to run when one is set (exit status 70). The blueprint site generator, which loads
the generator library the same way, is started the same way. `IDEIL_WORKER_RUNTIME=builtin` chooses
the built-in engine from the start;
in the test build {env}`IDEIL_WORKER_EXE` names a worker program of one's own; the product ignores
it.

A plugin's code runs inside the worker: a crash in it ends that document's worker only, which the
supervised engine replaces as it replaces any worker that died (the document keeps its diagnostics,
{ref "arch-engine-pool"}[A Worker per Document]).

## The Protocol
%%%
tag := "arch-engine-protocol"
%%%

{api}`Ideil.Engine.Protocol` is the wire format: one compact JSON object per line.

```
  parent → worker   {"id": n, "req": <Req>}
  worker → parent   {"id": n, "resp": <Resp>}
                    {"notify": <Notify>}
                      (status, diagnostics, hello)
```

Every field of `Engine` is one constructor of {name}`Ideil.Engine.Protocol.Req` answered by one
of {name}`Ideil.Engine.Protocol.Resp`; adding a field to the interface means one constructor of
each, one case in the worker and one line in the supervised engine. Semantic tokens are flattened
into an array of numbers on the wire ({name}`Ideil.Engine.Protocol.WireTokens`), about five times
smaller than objects. Status and diagnostics are never requested; the worker pushes them, and each
push carries `seq`, the number of mutations the worker had applied when it read the state. The
parent drops pushes older than its own last mutation, so a stale "not busy" can never overwrite the
"busy" it set when it sent an update.

## Scheduling
%%%
tag := "arch-engine-qos"
%%%

The worker runs its threads at user-initiated's priority, above the default class of other
programs' work (a concurrent build of another project), and the supervised engine can park it:
`Engine.setParked true` lowers its threads to utility's priority (SIGUSR1), `false` raises them
again. The choice is kept and sent once the worker has said `hello` (before that the signal would
end it), so a worker replaced while parked starts parked. See
{ref "arch-rt-qos"}[Scheduling Classes and Crash Ports].

## Memory and the Watchdog
%%%
tag := "arch-engine-watchdog"
%%%

A watchdog thread samples the worker's resident memory and CPU time every few seconds
({ref "arch-rt-proc"}[Processes]). Its policy is a pure function,
{name}`Ideil.Engine.Supervised.watchDecide`, so the tests check it on made-up samples. A worker is
judged against its own *baseline*, the memory it settled at after its first elaboration following
an import (a Mathlib import alone takes several gigabytes). An idle worker with no request in
flight is replaced when it has grown more than `growthMb` (2 GB) beyond that, or when it is above a
hard cap (60 % of the machine's memory by default). What an elaboration or a request grew while it
ran is not held against it: the first idle sample after work re-measures the reference. Never within
a grace period of a spawn, and at most once a minute.

```lean (name := engineWatchEx)
open Ideil.Engine.Supervised in
#eval
  let cfg : WatchCfg := { hardMb := 14000 }
  let s : WatchSample :=
    { nowMs := 90000, rssMb := 3000, idle := true }
  [watchDecide cfg s,
   watchDecide cfg { s with baseline? := some 3000 },
   watchDecide cfg { s with baseline? := some 3000,
                            rssMb := 5500 },
   watchDecide cfg { s with baseline? := some 3000,
                            rssMb := 5500, idle := false }]
```

```leanOutput engineWatchEx (whitespace := Lean.Elab.Tactic.GuardMsgs.WhitespaceMode.lax)
[Ideil.Engine.Supervised.WatchAct.setBaseline 3000,
 Ideil.Engine.Supervised.WatchAct.none,
 Ideil.Engine.Supervised.WatchAct.kill 5500 3000,
 Ideil.Engine.Supervised.WatchAct.none]
```

The same poll replaces a worker that reports itself idle but has kept using CPU since an update
({name}`Ideil.Engine.Supervised.stuckDecide`): an interpreted loop in a deleted `#eval` never
checks for cancellation, and ending the process is the only way to stop it. The rule adds up CPU
time rather than a share of a core, so a loop that a loaded machine starves is still found, while
an idle worker, which uses next to no CPU however busy the machine is, never adds up. During a
scratchpad evaluation the worker is sampled more often, and replaced when it grows by more than a
cap (8 GB by default). Each replacement leaves a one-line note in the status, so the user learns
why an answer took longer. The thresholds are environment variables ({env}`IDEIL_WORKER_GROWTH_MB`,
{env}`IDEIL_WORKER_MAX_RSS_MB`, {env}`IDEIL_WORKER_RSS_POLL_MS`, {env}`IDEIL_SCRATCH_RSS_MB`, …),
listed in the
User Guide's {ref "env-worker"}[environment variables] chapter.

## Failure
%%%
tag := "arch-engine-failure"
%%%

A worker that dies is reported once in the status (`worker exited (exit code N): <the last lines
of its stderr>`); its pending requests answer their defaults at once, a request to a dead worker is
refused without waiting for its timeout, and Restart starts a new one. Between the end of its
output and that report (the reader waits up to a second for the exit code and the rest of its
stderr) the status is busy and states nothing finished, so a dead worker never reads as idle and
clean. The bridge restarts a dead worker once by itself and arms that again only when an engine
states a finished check; a worker that dies every time is therefore restarted once and then
shown stopped. A worker that never says
`hello` within ten seconds is shown as not responding, and the note says which case it is: a
worker that has used no CPU since it started is waiting for something (on macOS, typically a
permission prompt); one that has is still starting on a busy machine. While the engine itself is
still being created after 10 s, because Lake's lookup (`lake setup-file`) has not answered, the
status detail is `(waiting for Lake's lookup)` and the message says so; a lookup over its 30 s
limit ends with a warning that names Restart Engine, which creates the engine with a new
lookup.

## A Worker per Open Document
%%%
tag := "arch-engine-pool"
%%%

The editor keeps one supervised engine, and so one worker process, per open document, as Lean's
server does under VS Code: every open tab keeps its worker until the tab is closed, and nothing
stops or evicts a worker to save memory. {api}`Ideil.Engine.Pool` holds them: each member is an
engine under a key ({name}`Ideil.Engine.keyFor`: the document's absolute path, or for an engine
that keeps its files' workers itself, such as Lean's server, its workspace root) with the caller's
state beside it. The pool only decides; the engine bridge carries its decisions out
({ref "arch-ui-shell-bridge"}[the engine bridge]):

* A tab's first visit creates its engine (through the bridge's single engine start path, where
  workspace trust and the Lake lookup apply) and adds it to the pool.
* A switch to a tab whose document has a member, a jump into another file of the project and
  Back, or focus moving to the other editor group, makes that member the active engine again. The
  file is not elaborated again: only a text that changed since the tab was left is sent, and the
  document's view state (its diagnostics, labels, versions, project) comes back with it.
* A member whose document is not shown in an editor group is parked
  ({ref "arch-engine-qos"}[Scheduling]), and active again when it is shown
  ({name}`Ideil.Engine.Pool.levelChanges`).
* After a Lake build, a hidden member whose imports had failed (an error on the first line, or
  the project's import warning) is marked to restart, and restarts when its tab is shown again
  ({name Ideil.UI.EngineBridge.markRestartAfterBuild}`EngineBridge.markRestartAfterBuild`; the saved
  view state carries `restartAt`). Back on a
  checked tab, the kernel marks of the declaration statuses come back with the view state, without
  a new check ({name Ideil.UI.EngineBridge.restoreKernel}`EngineBridge.restoreKernel`).
* A member whose document no open tab holds any more is shut down
  ({name}`Ideil.Engine.Pool.unheld`); the quit shuts all of them down side by side
  ({name}`Ideil.Engine.shutdownAll`).

Memory therefore grows with the open tabs (a worker on a large Mathlib file takes several
gigabytes). The status bar shows it: each engine reports its process's resident size as last
sampled by its watchdog ({name Ideil.Engine.Engine.memoryMb}`Engine.memoryMb`), the engine label's
tail becomes
`(pid N, K workers) rss=TM` with the total of all workers, and the item's hover (and the command
*Lean: Show Engine Workers*) lists each worker's file and size, parked ones marked.

The embedded engine stays outside the pool (one per process: the search path is process-global).
The external engine is one member per project (its key is the workspace root): Lean's server keeps
a worker per open file itself, so the member is re-pointed at each document of its project, a
document it already holds is shown again without being elaborated, and a document is closed on the
server ({name Ideil.Engine.Engine.closeDoc}`Engine.closeDoc`, its worker ends) when its last tab
closes; the member is shut down with
the project's last tab ({name}`Ideil.Engine.Pool.covers`).

When a document's worker dies, its supervised engine is restarted for that document only. The
document keeps the diagnostics it showed, the engine label says `stale`, and the message line says
the worker was restarted, until the new worker has checked the file; then its diagnostics replace
them. The same holds when the watchdog replaces a worker. The engine numbers its runs
({name Ideil.Engine.Engine.runs}`Engine.runs`,
{name Ideil.Engine.EngineStatus.run}`EngineStatus.run`:
for the supervised engine the workers it has started, and a
finished check is stated only by the worker of that number). `poll` keeps the number it last read
for the shown document
({name Ideil.UI.EngineBridge.Local.runSeen}`Local.runSeen`);
when the next status names another, the engine started a
process by itself, and the bridge does what the end of an op on the engine does: it moves the op
epoch, so every answer of the process before is out of date, and forgets the kernel and re-check
verdicts and the declaration statuses of the run before (`forgetCheck`).

A kept tab always shows its own text's results, which the pool keeps by these rules:

* A member's key is its document's identity, the real path
  ({name Ideil.UI.EngineBridge.docIdentity}`EngineBridge.docIdentity`, over
  {name Ideil.Project.ConfigDir.canonicalPath}`ConfigDir.canonicalPath`; a file that no longer
  exists keys by its nearest existing folder). It is read from the disk again for every open tab
  on each round the board is made from the engines, at every hand-over of a text, and at a save,
  a restart and a tab switch ({name Ideil.UI.EngineBridge.rekey}`EngineBridge.rekey`); between
  those {name Ideil.UI.EngineBridge.docKey}`EngineBridge.docKey` answers from
  {name Ideil.UI.EngineBridge.Shared.keys}`Shared.keys`. A file deleted outside IDEiL keeps its
  worker while its tab is open; a tab whose path leads to another file (a link given another
  target) has no engine for it, and the followed one is opened anew. The active member is found by
  {name Ideil.UI.EngineBridge.Shared.activeKey}`Shared.activeKey`.
* Each hand-over records the text and generation the member was given
  ({name Ideil.UI.EngineBridge.DocMember.text}`DocMember.text`, `gen`,
  `noteActive`); a hidden tab whose file was reloaded from the disk is sent its new text at once
  (`sendHidden`, from `poolUpkeep`), and members of another kind for the same document are closed
  (`closeOtherKinds`).
* A restart stops the members trust now refuses (`stopRefused` in `onRestart`); Stop Trusting stops
  every member of the folder, hidden tabs' included, whatever tab is shown. A shut-down supervised
  engine refuses `respawn` and reports {name}`Ideil.Engine.Supervised.stoppedError`.
* *No engine without its record.* Every engine the bridge keeps or uses is the one
  {name Ideil.UI.EngineBridge.Guard.wrap}`Guard.wrap` returned, in `openOp`, the one place an
  engine is created. Its `openDoc`, `update`, `restart`, `closeDoc` and `shutdown` first drop what
  its record ({name}`Ideil.UI.EngineBridge.Guard`) says of the documents they touch, so a
  statement on record is of the text the engine holds and of an engine that was not shut down.
  A statement ({name}`Ideil.UI.EngineBridge.Said`) names the tab, the generation and the lines of
  the text handed over, the engine's run and the version it stated finished. The status step of
  `poll` writes the followed document's ({name Ideil.UI.EngineBridge.Guard.say}`Guard.say`,
  refused when anything was handed to the engine since its status was read);
  `takeInputs` takes one back when the inputs or the project's settings changed
  ({name Ideil.UI.EngineBridge.Guard.qualify}`Guard.qualify`).
* *The board is made in one place.* {name Ideil.UI.EngineBridge.publish}`EngineBridge.publish`
  builds what the tabs read from the records: the followed tab's row from this poll, and for
  every other tab the statement of its file's engine, held against that engine as it is read then
  ({name Ideil.UI.EngineBridge.liveVerdict}`liveVerdict`: the tab's lines are the statement's, the
  same run, no error, the same finished version). It does so whenever a record changed
  ({name Ideil.UI.EngineBridge.Shared.rev}`Shared.rev`), when trust may have changed, and at the
  first poll {name Ideil.UI.EngineBridge.hiddenHoldMs}`hiddenHoldMs` (one second) after the last
  such reading. No row but the followed tab's is written as
  {name Ideil.UI.EngineRun.ready}`ready`: the others say
  {name Ideil.UI.EngineRun.seen}`seen` in its place
  ({name Ideil.UI.DocVerdict.notFollowed}`DocVerdict.notFollowed`), and
  {name Ideil.UI.State.verdictOf}`State.verdictOf` reads `ready` only for the followed tab
  ({name Ideil.UI.State.follows}`State.follows`), so no other tab has a positive mark. What an
  engine no longer stands behind is taken back in its record there
  ({name Ideil.UI.EngineBridge.Guard.qualify}`Guard.qualify`). So a file or folder renamed
  in the Explorer, trust taken back, a worker that ended or was replaced under a hidden tab, and
  a second tab of the same file each leave the tab without a mark, with no code of their own.
  `lake exe ideil-reach check` (the class `verdict`) lists the declarations that may call
  {name Ideil.UI.EngineBridge.Guard.wrap}`Guard.wrap`,
  {name Ideil.UI.EngineBridge.Guard.say}`Guard.say`,
  {name Ideil.UI.EngineBridge.Guard.qualify}`Guard.qualify` and
  {name Ideil.UI.Board.ofRows}`Board.ofRows`.
* An engine is shut down by `release` and `releaseAll`, lets a document go by `releaseDoc`, and
  leaves the front by `detach`.
* The project's settings are inputs: every round of questions about the inputs compares, for
  every engine, {name Ideil.UI.EngineBridge.settingsToken}`settingsToken` of its project with
  the one it was created for: a 64-bit hash of the text, the modification time and the size of
  every file {name Ideil.Project.settingsScan}`Project.settingsScan` lists, which are
  {file}`lean-toolchain`, the lakefiles and the manifest of the workspace's folder and of every
  package Lake has on local disk for it (a path dependency, a clone under
  `.lake/packages`; at most 64 folders, nothing fetched, Lake not run). Lake's cached
  answers are kept under the stamps of that same list
  ({name Ideil.Project.stampOf}`Project.stampOf`), and Restart Engine forgets them and creates
  a new engine ({name Ideil.UI.EngineBridge.Local.relookup}`Local.relookup`). A difference opens the
  followed document anew with its
  project looked up again ({name Ideil.UI.EngineBridge.Local.reopen?}`Local.reopen?`) and takes
  back what the project's other engines said; such an engine is replaced when its tab is shown.
* Each engine is asked about its inputs on a task of its own, and a round waits
  {name Ideil.UI.EngineBridge.Config.inputsAnswerMs}`Config.inputsAnswerMs` (1.5 s) for the
  answers: an own engine that stays silent (its worker is stopped or hangs) has what it said
  taken back in its record, in front or kept
  ({name Ideil.UI.EngineBridge.noAnswerWhy}`noAnswerWhy`), and is not asked again while that
  question is out ({name Ideil.UI.EngineBridge.Shared.inputsSilent}`Shared.inputsSilent`, by
  the engine's own key, so the engine of the tab shown next is asked at once). The followed
  tab's row is read from that record while its engine is not confirmed, so the tab says `?` and
  its gutter shows no dash. A record holds a statement that claims a finished check only while
  the last thing the bridge learned of its engine was a confirmation. A re-check out with such
  an engine is given up when another tab asks for one
  ({name Ideil.UI.EngineBridge.dropSilentCheck}`dropSilentCheck`,
  {name Ideil.UI.EngineBridge.Shared.checkOwner}`Shared.checkOwner`).
* A mark beside a declaration needs the run in which the followed tab's engine confirmed the
  present visit ({name Ideil.UI.DocVerdict.confirmed}`DocVerdict.confirmed`): statuses of an
  earlier run draw no tick, ring or dash
  ({name Ideil.UI.DocVerdict.confirmsStatuses}`DocVerdict.confirmsStatuses`).
* The engines of the tabs that are not the followed one are asked about their inputs only when a
  build ends; each is asked when its tab is shown, before its row can say `ready`.
* A second switch before the first was carried out leaves what was kept of the tab passed over
  (`onDocSwitched` keeps a view state only of a tab whose switch was carried out), and a re-check
  asked for or running when a tab is left stays owed.
* A late answer of Lake's lookup that restarts an engine also resets the check's bookkeeping;
  `startNav` takes the text's lines and `busy` from `poll`.
* A document is held by the external member of the innermost project that covers it
  ({name}`Ideil.Engine.Pool.coversIn`, nested projects included).

# The External Engine
%%%
tag := "arch-engine-external"
%%%

The external engine is IDEiL's LSP client for Lean's own language server, the way VS Code's Lean
extension talks to it. It drives `lean --server` over standard input and output, as `Lean.Lsp.Ipc`
does, but with a background reader, so the UI thread never waits on the pipe.

Which server it starts is the workspace's *route* ({name}`Ideil.Project.route`), from the project's
{file}`lean-toolchain`:

* IDEiL's 4.35.0 (route `own`): IDEiL's engines by default; the external engine runs IDEiL's own
  `lean --server` by full path ({name}`Ideil.Project.ownLean`), never a `lean` found on `PATH`.
* 4.36 or newer, with lean-beam's plugin in the toolchain (`beam`): that toolchain's
  `lean --server --plugin=…/libbeam_Beam_LSP.dylib -Dexperimental.module=true`.
* Any other installed toolchain (`plain`): that toolchain's `lean --server`.
* A toolchain the project's {file}`lean-toolchain` names but that is not installed, or a
  {file}`lean-toolchain`
  that is empty, malformed or not read (`missing`): IDEiL's own `lean`, started in `/` outside the
  project ({name}`Ideil.Project.serverCwd`), with a warning
  ({name}`Ideil.Project.missingWarning`): imports from the project are not found and nothing of
  the project is built.
* No {file}`lean-toolchain`, and elan names no toolchain for the folder or one that is not installed
  (`unresolved`): nothing starts, and no build runs ({name}`Ideil.Project.noEngineWhy?`).

Lake never runs under another toolchain than the project's, and no server runs a toolchain it
inherited from IDEiL's environment. Every server and every Lake call gets
{name}`Ideil.Project.toolchainEnv`: the variables through which Lean and Lake pick another
toolchain,
worker or search path ({name}`Ideil.Project.toolchainVars`: `LEAN_WORKER_PATH`, `LAKE`,
`LAKE_HOME`, `LAKE_OVERRIDE_LEAN`, `LEAN`, `LEAN_GITHASH`, `LEAN_PATH`, `LEAN_SRC_PATH`) are
cleared and `LEAN_SYSROOT` is set to the toolchain's root; the server's own environment is
{name}`Ideil.Project.serverEnv`, with the project's search paths added. `Setup.lakeFor` refuses a
workspace whose toolchain cannot be used
({name Ideil.Project.Workspace.toolchainProblem?}`Workspace.toolchainProblem?`) instead of falling
back to
another `lake`, and the external engine's server for the `missing` route names IDEiL's own server in
its messages ({name}`Ideil.Engine.External.Limits.outsideProject`), while the status tag keeps the
project's toolchain.

A Lake project without {file}`lean-toolchain` takes the toolchain elan would use for its folder, as
`lake build` in a terminal and VS Code do ({name}`Ideil.Project.ElanToolchain.forDir`): the
`ELAN_TOOLCHAIN` variable, then from the folder up an override in elan's settings or a
{file}`lean-toolchain` file, then elan's default. IDEiL only reads elan's settings file and its
`toolchains/` folder; it never runs `elan` and never asks the network, so a channel (`stable`,
`beta`, `nightly`) is the newest release of it that is installed. The workspace records where its
toolchain came from ({name}`Ideil.Project.Workspace.origin`), and that toolchain is routed like one
the project names itself; the build commands run its `lake` too.

On the `beam` and `plain` routes the server starts by full path in the project root with Lake's
search paths (`LEAN_PATH`, `LEAN_SRC_PATH` from one `lake env printenv`), as `lake serve` gives them
to the server under VS Code; its file workers run `lake setup-file` themselves. Every start goes
through {name}`Ideil.Rt.Permit.spawn` (with the permit its gate gives; the crash-port reset of
IDEiL's children) and through the engine
bridge's single start path, so a folder in restricted mode starts no server: the server runs the
project's code, and Beam's `$/lean/runAt` runs any Lean, IO included.

The two routes share all of the client. On spawn it sends `initialize` (without widgets) and
`initialized`, and answers the server's own requests (`client/registerCapability`,
`workspace/*/refresh`) with `null` — those that arrive before `initialized` is sent right after
it, since an older server reads nothing else first. Documents go out as `didOpen` and full-text
`didChange`; the server keeps a worker per open document, so the engine keeps several open and
`openDoc` of one it holds only makes it current again; `closeDoc` closes one. `publishDiagnostics`
and `$/lean/fileProgress` are folded into each document's state, which `status` and `diagnostics`
read for the current one; `waitIdle` is `textDocument/waitForDiagnostics` (`{uri, version}`);
goals are `$/lean/plainGoal`, falling back to `$/lean/plainTermGoal`, and on the Beam route also
structured, from Beam's `$/lean/goalsPrev`; the outline is `textDocument/documentSymbol`.

Every request has a deadline ({name}`Ideil.Engine.External.call`): when it passes the request is
cancelled with `$/cancelRequest`. The server's error answers keep their LSP code: an answer saying
the document changed meanwhile (`contentModified`) is retried once on the current version. A file
worker that is killed leaves the server silent — no error, no notification, its requests never
answered — so a goal request that reaches its deadline re-sends its document as a new version with
the same text, and the server starts a new worker for it. A server that exits is reported through
`status.lastError`, its pending requests fail at once, and `restart` starts a new one. Versions on
the wire are the engine's own counter, so such a re-send never collides with the editor's next
version.

# Navigation over the Language Server
%%%
tag := "arch-engine-external-nav"
%%%

The requests of the engine interface that Lean's server answers are mapped onto the same answer
types the embedded engine gives, on both routes ({api}`Ideil.Engine.External.Nav`:
{name}`Ideil.Engine.External.Nav.extend`, applied
by {name}`Ideil.Project.createExternal` to every external engine), so the editor's hover, Go to
Definition, Find All References, completion, rename, code actions and semantic highlighting take
the same paths whichever engine answers:

:::table +header
* * Engine field
  * Request
* * `hoverAt`
  * `textDocument/hover`, its markdown split into signature and docstring as the embedded engine
    splits it
* * `definitionAt`
  * `textDocument/definition` (`Location` or `LocationLink`), converted against the target file's
    text
* * `referencesAt`, `projectReferencesAt`
  * `textDocument/references` with the declaration: every file the server knows (its index of the
    built modules' `.ilean` files and the open documents), which the References tab groups by file
    in place of the `.ilean` reader the embedded engines use
* * `completionsAt`
  * `textDocument/completion`, ranked as the embedded engine ranks; the first items' types from
    `completionItem/resolve`
* * `renameAt`
  * `textDocument/rename`, this document's edits (as with the embedded engine, the editor renames
    in the open file and counts the other files that name it)
* * `codeActionsAt`
  * `textDocument/codeAction` with the diagnostics in the range; lazy actions through
    `codeAction/resolve`
* * `semanticTokens`
  * `textDocument/semanticTokens/full` once the file is checked, decoded through the legend the
    server sent in its `initialize` answer
:::

On the Beam route lean-beam's own requests come on top ({name}`Ideil.Engine.Beam.extend`): the
structured goals of `$/lean/goalsPrev`, marked where `$/lean/goalsAfter` shows the tactic removes
them; `Try exact? here` on each `sorry` of `$/lean/todo`, with `exact?` run in its place by
`$/lean/runAt` without editing the file; and the scratchpad, whose commands `$/lean/runAt` runs at
the end of the file one at a time.

A request an older server does not answer comes back as "method not found" (`-32601`): its feature
is switched off for that server ({name}`Ideil.Engine.External.Nav.ask`), the status note names the
feature, the server and the request once, and every later request throws
{name}`Ideil.Engine.External.Limits.unavailable` with the same message at once, without asking the
server again. The editor's bridge shows that message in place of an error, and none for an
automatic request. Every message about what the external engine cannot answer, the features only
IDEiL's own engines have included, is worded in one module, {api}`Ideil.Engine.External.Limits`
({name}`Ideil.Engine.External.Limits.serverLacks`,
{name}`Ideil.Engine.External.Limits.needsOwnEngine`).

A worker that stops is hardened against too. Each document's state says whether its worker is
running, being probed or stopped by a crash ({name Ideil.Engine.External.Stop}`External.Stop`). The
server reports a stopped file
worker with a `fatalError` progress (never rate-limited, `fatalProgress`) or, on newer servers, a
`workerCrashed` or `workerExited` answer ({name}`Ideil.Engine.External.reportStopped`; an answer
about an older version is dropped). A crash is first probed with
`textDocument/waitForDiagnostics` for {name}`Ideil.Engine.External.stopProbeMs` (2 s,
{name}`Ideil.Engine.External.probeStopped`): a worker whose imports could not be built answers it
and stays stopped, with the note {name}`Ideil.Engine.External.Limits.workerCrashed`; a crashed one
is sent its text again as a new version ({name}`Ideil.Engine.External.sendAgain`), once per text
within {name}`Ideil.Engine.External.crashLoopMs` (a minute,
{name Ideil.Engine.External.DocInfo.crashResentAt}`DocInfo.crashResentAt`), and a second
crash within that time stops it with {name}`Ideil.Engine.External.Limits.workerCrashLoop`. A stopped
document's status is {name Ideil.Engine.EngineStatus.stopped}`EngineStatus.stopped`, which the
bridge shows as `✗ stopped`, never as
checked, with no goals ({name Ideil.UI.EngineBridge.Local.stopped}`Local.stopped`,
`stoppedGoalsNote`); its note is shown once
(`stopNoted`), also for a document that stopped while hidden, when it is shown. Every request about
a stopped document, Beam's too, is answered `failed` with
{name}`Ideil.Engine.External.stoppedReason`
at once by `callDoc` instead of waiting for its deadline, and
{name}`Ideil.Engine.External.waitIdle` returns; the server runs on, so this is no engine error and
no restart. `callDocWith` returns the document a request was asked for, so a late answer is
blamed on the right one.

A request during which the worker crashes is blamed on its document and method
({name}`Ideil.Engine.External.Nav.blameCrash`): two strikes for the same text switch that feature
off for that document only (`crashOff`, `crashStrikes`, keyed by URI), with
{name}`Ideil.Engine.External.Limits.crashedOn`, and an edit or a close clears them
({name}`Ideil.Engine.External.forgetCrashes`), so an automatic request cannot crash a worker over
and over and a crash in one file leaves the feature on in the others. A request the server never
answers ends at its deadline. A server that stops reading what IDEiL writes is stopped too: every
frame is written under a deadline
({name Ideil.Engine.Client.Link.writingSince}`Client.Link.writingSince`,
{name Ideil.Engine.Client.Link.watchWrites}`Link.watchWrites`,
{name Ideil.Engine.Client.writeDeadlineMs}`Client.writeDeadlineMs`, 10 s), the server is killed and
reported
({name}`Ideil.Engine.External.stoppedReadingNote`), and
{name Ideil.Engine.External.shutdown}`External.shutdown` kills a server whose
frame is still being written. A server that exits answers every pending and later request at once
and its exit is the engine error, which restarts it once;
{name Ideil.Engine.Client.Client.endOfOutput}`Client.endOfOutput` checks after
waiting for the exit code that the child is still the current one. The external engine's memory is
the resident size of the server's whole process tree, read from one `/bin/ps -ax` per sample
({name}`Ideil.Engine.External.treeRssKb`).

The editor's other words about such a project come from the same module: the status bar's tag
after the engine item, naming the toolchain and the route
({name}`Ideil.Engine.External.Limits.routeTag`: `[v4.34.1 · Lean server]`,
`[v4.36.0 · lean-beam]`), the kernel and check items, and the message on the first open of the
project in a run ({name}`Ideil.Engine.External.Limits.banner`). The UI core cannot import the engine
layer, so the bridge hands it the refusals it shows itself (the Comparator audit, the hover inside
the goals) in the UI state's `engineRefusals`.

Further requests are added as functions over the engine's state that build their parameters with
{name}`Ideil.Engine.External.docPosParams` and send them with
{name}`Ideil.Engine.External.callDoc`, and as fields of the record
{name}`Ideil.Engine.External.engineOf` returns, as {name}`Ideil.Engine.Beam.extend` adds Beam's
goals.

Two details make it hold up on large files. The server's positions are UTF-16 and refer to the
version they were computed for, so each document keeps the texts of its last few versions and each
late message is converted against its own version's text. And the server sends a progress
notification for every command it elaborates — thousands a second on a long file of short
declarations — so the reader recognises a progress message from its bytes without parsing the JSON
and drops busy ones that arrive within 100 ms of the last one it handled, while always reading the
final one.

# The Shared Client Core
%%%
tag := "arch-engine-client"
%%%

The two out-of-process engines share their client machinery, {api}`Ideil.Engine.Client`; each keeps
only what is specific to it (the child process type, the frame format, the message types, its
document state).

: Frames

  {name}`Ideil.Engine.Client.lspFrame` and {name}`Ideil.Engine.Client.readLspBody`
  (`Content-Length` framing, the body returned as bytes so the caller can look at it before
  parsing; a body over 256 MiB is refused before it is read, a stream that ends inside a header
  ends the reading), {name}`Ideil.Engine.Client.FrameReader` (the buffered reader of a pipe, header
  lines capped at 64 KiB), and {name}`Ideil.Engine.Client.lineFrame` (one line per message).

: Requests

  {name}`Ideil.Engine.Client.Client`: id allocation, the table of pending requests with one promise
  each, {name}`Ideil.Engine.Client.Client.await` with a timeout (after which the request is
  forgotten and a late answer ignored), {name}`Ideil.Engine.Client.Client.failPending` when the
  child goes away, the write lock under which every frame is sent, the generation counter of spawns
  and a bounded tail of the child's stderr.

: The child's lifetime

  {name}`Ideil.Engine.Client.Link`: the alive flag, the exit code (set by one waiter task, the only
  caller of `wait`), the end of its stderr; {name}`Ideil.Engine.Client.Client.endOfOutput` (the
  reader's epilogue: wait briefly for the exit code, report it with the stderr tail, fail what is
  pending), `kill`, and {name}`Ideil.Engine.Client.stop` — an orderly shutdown with bounded waits
  and the kill last, in every case.

The threading is the same for both: the UI thread sends and awaits; one dedicated task per child
reads its output and resolves promises, one reads its stderr, one waits for its exit. Everything
shared is an `IO.Ref` or behind the write lock, and nothing blocks except `await`, the wait for an
exit and `stop`, each bounded by a deadline. Generations make replacement safe: the output of an
older child is ignored, and an orderly shutdown detaches the child first, so its expected end is
not reported as a crash. The engines differ only where the module leaves them a parameter: how ids
look on the wire, what a timed-out request does (`$/cancelRequest` for the server, and a re-sent
document; nothing for the worker, which has no cancellation), how the kill is sent, and the texts
of the exit report. A request to a dead child is refused at once by both.

```lean (name := engineClientEx)
open Ideil.Engine.Client in
#eval show IO _ from do
  let cl : Client Nat String ← Client.new (firstId := 1)
  let (a, pa) ← cl.request id (fun _ => pure ())
  let (b, pb) ← cl.request id (fun _ => pure ())
  cl.resolve b (.ok "second")  -- out of order
  let rb ← cl.await b pb 1000
  let ra ← cl.await a pa 10  -- times out
  return (a, b, rb, ra, ← cl.inFlight)
```

```leanOutput engineClientEx
(1, 2, some (Except.ok "second"), none, false)
```

The core is tested on its own, against an in-process fake peer whose reads return what the test
chooses: frames split across reads and several in one read, answers out of order, a timeout, a
child that dies, the order of a shutdown.

# The `ideil-engine` Tool
%%%
tag := "arch-engine-tool"
%%%

{file}`EngineMain.lean` is the `ideil-engine` executable, which has two roles. With `--serve` it is
the
supervised engine's worker. Otherwise it runs one query against a file without any user interface —
`--diags`, `--goals L:C`, `--hover`, `--goals-structured`, `--def`, `--refs`, `--rename`,
`--symbols`, `--tokens`, `--complete`, `--decl-status`, `--audit`, `--code-actions`,
`--scratch`, `--check`, `--kernel-check` — with `--engine embedded|supervised|external`, and
prints the answer in a stable text form (1-based positions, machine paths replaced by `$SYSROOT`,
`$ROOT`, `$DIR`) that the engine suite diffs against expected output. Further modes exist for the
memory tests: `--header-cycles N` toggles the first import N times and prints the parent's and the
worker's memory each time, and `--watch` prints the worker's process id, busy flag, CPU time and
notes every 250 ms. `--runtime-pins` prints the runtime libraries IDEiL was built against and
`--runtime-check [DIR]` checks the installed ones against them, twice, with the time each check
took; a supervised engine's one-time message is printed as `engine note: …`. With
`--engine external` only `--decl-status`, `--audit` and `--hover-goal` print `unavailable` (they
need IDEiL's own engine); the other queries ask the project's server, and a feature the server
lacks prints `unavailable: <why>`. `--code-site` generates a site from code and prints on standard
error when it waits for another generation of the same site. Exit codes: 0 success, 1 usage, 2
engine failure or timeout.

The engines are created for a file by {api}`Ideil.Project.Engines`, which resolves the project's
search path, source roots and toolchain first ({ref "arch-project-workspace"}[Workspaces and
Lake]); the editor and `ideil-engine` both go through it, so both see a project the same way.

# Testing
%%%
tag := "arch-engine-tests"
%%%

{file}`tests/engine/run.sh` runs `ideil-engine` in all three modes over the files of
{file}`tests/engine/fixtures/` and diffs each answer against its `.expected` file, and diffs the
supervised engine's output against the embedded engine's directly: the worker runs the same code,
so the two must agree everywhere. {file}`tests/engine/watchdog.sh` drives the watchdog through
`ideil-engine --watch`: with a faked memory figure, no respawn below the limit, exactly one above
it and none again within the gap; a runaway `#eval` deleted by an update is stopped by replacing
the worker. `ideil-engine-test` ({file}`LeanTests/Engine.lean`) covers the pure pieces that need
`Lean.*`:
message tags, declaration classification, the protocol's JSON round trips, `WireTokens`,
`importKey`, goal spans, and the watchdog's decisions. {file}`LeanTests/EngineClient.lean` tests the
client
core and what each out-of-process engine puts on the wire against scripted fake children.
{file}`LeanTests/ExternalEngine.lean` checks the external engine's routing table, framing, Beam's
structured goals, the handshake order and the documents it keeps open against a fake server, and
that a restricted folder starts no server; the engine suite's lanes `beam436`, `oldtclsp` and
`oldtc48` run `ideil-engine-test --external-suite` ({file}`LeanTests/ExternalProbe.lean`) against
the
real servers of Lean 4.36 with Beam, 4.34.1 and 4.8.0: diagnostics, goals at a position, a killed
file worker (the request ends at its deadline, the document is re-sent and checked again), the
server killed and restarted, and shutdown; `--external-pool` drives the bridge with one server for
two files of a project. {file}`LeanTests/ExternalNav.lean` checks the conversions of the navigation
answers, Beam's extras and a fake server without hover (the feature switched off once, with one
note); the same lanes and `oldtc43` (4.3.0, whose server has no rename) run its probe
`--external-nav` against the real servers: hover, definition, references in other files,
completion with types, rename, semantic tokens and code actions on every route, and on Beam the
removed goals, `Try exact? here` and the scratchpad. The
{file}`LeanTests/DocumentPool.lean` checks the pool's decisions and drives the bridge with real
workers
on two files: the first file's worker is kept and parked while the second is shown, Back reaches
it within a second without elaborating again, closing a tab stops its worker, and a killed worker's
document keeps its diagnostics, marked stale, until the replacement has checked it. The
{env}`IDEIL_FAULT` test hooks of the worker (exit on the first goal request, hang before `hello`)
let these
suites produce crashes and stalls on demand; only the engine program's test build,
`ideil-engine-hooks` ({file}`EngineTestMain.lean`), honours them, never the `ideil-engine` that
ships. {file}`LeanTests/SharedRuntime.lean` checks the
shared-runtime worker: the build's pins against the installed toolchain, the check's verdicts and
when it is made again, the worker chosen by default and its diagnostics against the built-in
engine's, stand-in toolchain folders with a library missing or replaced (the built-in engine, the
message once), and a launcher that cannot load the libraries (the built-in engine takes the file
over). The engine suite's lane `plugins` builds `tests/fixtures/pluginproj`, a precompiled library
whose elaborator can only run natively: the default worker runs it, the built-in engine cannot, and
a crash in it ends the worker only; the lane `runtime` runs the supervised engine and
`--runtime-check` against stand-in toolchains (`LEAN_SYSROOT`).

The toolchain rules have their own lanes: `lakerule` checks that Lake never runs under another
toolchain and that a project on a toolchain that is not installed is checked outside the project
with nothing of it built, and `ideil-engine-test --project-toolchain` checks the project's own
{file}`lean-toolchain` in elan's short forms and channels and the control files that are refused.
The
engine suite fails when the suite's own toolchain is not installed. `ideil-engine-test
--worker-stop` (`LeanTests/WorkerStop.lean`) drives a fake server's stopped documents, a server that
stops reading, the process-table memory and IDEiL's own server on a missing toolchain;
`--external-routes DIR DIR` (lane `beam436`) checks that each tab shows its own project's route,
kernel item and banner; the lanes `oldtclsp`, `oldtc48` and `beam436` check that a killed file
worker is started again (`recovered: …`), and the misc lane checks a dead server through a scratch
toolchain. `ideil-engine-test --kept-engines` checks that a kept tab shows its own text's results,
that a file renamed or deleted outside IDEiL keeps its worker and that Stop Trusting stops the
folder's kept workers; `--lake-reuse` checks the reuse of Lake's lookup; `--goals-slow-tail` checks
that goals show while the file is checked. {file}`LeanTests/ToolchainSources.lean` checks that
Lean's own
sources ask no trust question. The GUI flows `worker_kill` ({file}`tests/gui/worker_kill_check.txt`,
`worker_kill_goals.txt`) and `toolchain_back` run in {file}`scripts/gui-smoke.sh`.

# Modules
%%%
tag := "arch-engine-modules"
%%%

: {api}`Ideil.Engine`, {api}`Ideil.Engine.Types`

  The root import; the `Engine` interface, its threading contract and answer types, position
  conversions.

: {api}`Ideil.Engine.Embedded`, {api}`Ideil.Engine.Embedded.Requests`

  The in-process engine: incremental elaboration, the reporter, goals, `waitIdle`, the scratchpad,
  the `#eval` display; its state and the request plumbing.

: {api}`Ideil.Engine.Embedded.Goals`, {api}`Ideil.Engine.Embedded.Spans`,
{api}`Ideil.Engine.Embedded.GoalHover`

  Structured goals with their changes, tagged goal text, hover inside goals.

: {api}`Ideil.Engine.Embedded.GoTo`, {api}`Ideil.Engine.Embedded.Completion`,
  {api}`Ideil.Engine.Embedded.Tokens`, {api}`Ideil.Engine.Embedded.Status`,
  {api}`Ideil.Engine.Embedded.CodeActions`

  Navigation and the outline, completion, semantic tokens, declaration status, code actions.

: {api}`Ideil.Engine.SrcPath`

  Module names to source files for go to definition, from the roots IDEiL chooses
  ({ref "arch-project"}[Project Services] describes the roots).

: {api}`Ideil.Engine.Supervised`, {api}`Ideil.Engine.Worker`, {api}`Ideil.Engine.Protocol`

  The supervised engine and its watchdog; the worker process; the wire format.

: {api}`Ideil.Engine.SharedRuntime`, {api}`Ideil.Engine.RuntimePins`

  Which worker a supervised engine starts: the shared-runtime worker after the check of the
  toolchain's runtime libraries against the build's pins, or the built-in engine with a message.

: {api}`Ideil.Engine.Pool`

  The engines kept for the open documents, their levels and their memory.

: {api}`Ideil.Engine.External`, {api}`Ideil.Engine.Beam`, {api}`Ideil.Engine.Client`

  The LSP engine over Lean's server, with lean-beam's plugin and its requests; the client core
  both out-of-process engines share.

: {api}`EngineMain`

  The `ideil-engine` executable: the worker, and the command-line queries the engine suite uses.
