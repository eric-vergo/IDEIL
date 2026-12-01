/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean.Data.Lsp
import Std.Data.HashMap
import Ideil.Engine.Types
import Ideil.Engine.Client
import Ideil.Rt.IO
import Ideil.Rt.Permit
import Ideil.Engine.External.Limits

/-!
# External engine

The LSP client of IDEiL for the own language server of Lean. This is a `lean --server` child process
of the toolchain of the project, over stdio, as the Lean extension of VS Code speaks to it. The same
client serves the two routes that `Ideil.Project.createExternal` selects:

* the server of Lean with the plugin of lean-beam loaded (toolchains 4.36 and newer,
  `Ideil.Engine.Beam`);
* plain `lean --server` (older toolchains).

The two routes are different only in the arguments of the server and in the extra requests that Beam
answers.

* The client sends `initialize` (no widgets) and `initialized` on spawn. It answers the own requests
  of the server (`client/registerCapability`, `workspace/*/refresh`) with `null`. It answers the
  requests that come before `initialized` directly after it sends `initialized`, because an older
  server reads nothing else first.
* Many open documents (`didOpen`, full-text `didChange`, `didClose`): the server keeps a file worker
  for each open document. Thus, `openDoc` of a document that is already open only makes it the
  current document again, and `closeDoc` closes it.
* `textDocument/publishDiagnostics` and `$/lean/fileProgress` go into the state of each document.
  The engine reports those of the current document.
* `textDocument/waitForDiagnostics` makes `waitIdle`. `$/lean/plainGoal` (with
  `$/lean/plainTermGoal` as the fallback) makes `goalsAt`. `textDocument/documentSymbol` makes
  `symbols`.

## Requests

Each request goes through `call` (or `callDoc` for a request about the current document) and has a
deadline. When the deadline passes, `$/cancelRequest` cancels the request, and the answer is
`Reply.timeout`.

Each write also has a deadline (`Client.Link.watchWrites`). If the server did not take a frame in
`Client.writeDeadlineMs`, the client kills the server, which is then reported as exited. (The server
stopped the read of its input.) The blocked write fails at once. Thus, the other writers, a restart
and the quit do not wait for it.

The error answers of the server keep their code (`Reply.error`). `callDoc` tries again one time when
the server says that the document changed in the meantime (`contentModified`). A dead server answers
nothing. Its exit is reported through `status.lastError`, and pending requests fail at once.
`restart` starts it again.

## A worker that stops

The server reports a file worker that stopped with one `fatalError` progress for the document. There
are two different reasons for this report, and the report does not tell which one applies:

* The worker itself sends it when the imports of the file did not build (each version from 4.3 to
  4.36). The worker stays alive and answers requests at once.
* The watchdog of Lean sends it for each worker that exits with an error, also for a kill or a
  crash. The watchdog then answers the pending requests of that document with `workerCrashed` or
  `workerExited`. It publishes nothing, and starts a new worker only on the next `didChange`.

Thus, a report makes the document `Stop.probing`, and the engine asks the worker if it is alive
(`probeStopped`). The question is `textDocument/waitForDiagnostics` with a short deadline,
`stopProbeMs`.

* An alive worker answers. The document is then `Stop.stopped` until its next edit. It gets one note
  (`Limits.workerCrashed`), requests answer nothing at once, and `waitIdle` returns.
* A dead worker does not answer. The engine then sends the document again as a new version
  (`sendAgain`). This starts a new worker, which checks the document again. The engine does this one
  time for each text in `crashLoopMs`. Thus, a file that crashes its worker each time stops after
  the second crash with `Limits.workerCrashLoop`. (It gets `Limits.workerCrashed` when the imports
  of the file failed, because the worker of Lean 4.8 exits after it reports them.)

The engine never reports a stopped or probing document as idle and clean. `status` says `busy` when
the engine probes, and `stopped` after.

A report for an older version than the last one sent is late, and the engine ignores it (the newer
version has its own worker). The note for a stopped document is given when that document is the
current one (`status`). Thus, the engine announces a file that stopped in the background when the
file is shown. A request made with `recover := true` that gets to its deadline also sends its
document again (`resend`). This is for a worker that stopped without a report. This occurs at most
one time in each `recoverEveryMs`.

The navigation requests of both routes (`Ideil.Engine.External.Nav`) and the own requests of Beam
(`Ideil.Engine.Beam`) are functions over `State`. They build their parameters with `docPosParams`
and send them with `callDoc`. Their `extend` adds them to the `Engine` record that `engineOf`
returns. A method that the server answers with `methodNotFound` switches its feature off
(`State.off`). A note for the message line tells this one time (`State.notes`, read by `status`).

## Implementation notes

The positions of the server are UTF-16, and refer to the version that they were calculated for.
Thus, each document keeps the texts of its last eight versions (`DocInfo.texts`). The engine
converts each late message against the text of its own version. The versions on the wire come from
the own counter of the engine (`State.nextVersion`, which increases over all documents), not from
the editor. Thus, a document sent again for recovery never has the same version as the next version
of the editor.

The server sends a `$/lean/fileProgress` notification for each command that it elaborates (thousands
each second on a long file of short declarations). Thus, the reader finds such a notification from
its bytes, without a parse of the JSON (`fastProgressBytes?`). It drops busy notifications that come
in `progressEveryMs` of the last one that it handled. The newest dropped notification is kept, and
`status` reads it. The reader always reads the final notification (nothing in progress).

The server starts through `Ideil.Rt.IO.spawn` (with the crash-port reset of the children of IDEiL,
and tracked for the exit of the app). Its environment includes what `Config.env` adds (the search
paths of Lake, as `lake serve` gives them to the server under VS Code). Its file workers run
`lake setup-file` themselves.
-/

namespace Ideil.Engine.External

open Lean Lean.Lsp Lean.JsonRpc
open Ideil.Rt.IO (Fd)

/-- How the server is started, and how long its requests can take. -/
structure Config where
  /-- The `lean` executable (for a Lake project its toolchain's, by full path). -/
  leanCmd : String := "lean"
  /-- Arguments after `--server` (Beam's plugin, `Ideil.Engine.Beam.serverArgs`). -/
  serverArgs : Array String := #[]
  /-- The working directory of the server (the project root). -/
  cwd : Option System.FilePath := none
  /-- Environment variables set (or, with `none`, unset) for the server. -/
  env : Array (String × Option String) := #[]
  /-- How long a goal, outline or position request waits (ms). -/
  goalTimeoutMs : Nat := 5000
  /-- How long the `initialize` handshake waits (ms). -/
  initTimeoutMs : Nat := 30000
  /-- The name in the status label and the exit report (`lean --server`, `lean --server + beam`). -/
  label : String := "lean --server"
  /-- The toolchain of the project, as the status bar tags it (`v4.8.0`), for the messages about
  what its server does not answer. It is empty for the own toolchain of IDEiL. -/
  toolchain : String := ""
  /-- The engine asks this before each server start (the first start and each restart), after the
  old server was killed. It gives the proof that workspace trust permits an engine for the folder
  now (`Ideil.Rt.Permit.ask .engine`). It throws when trust does not permit it. No server starts
  without the permit that it gives. -/
  gate : IO (Ideil.Rt.Permit .engine)
  /-- How long (ms) one frame can wait for the server to take it before the engine stops the server
  (`Client.Link.watchWrites`). -/
  writeDeadlineMs : Nat := Client.writeDeadlineMs

/-- The connection to one server: its `Client.Link` (generation, liveness, exit code), the child
and the parent's end of its stdin. -/
structure Conn extends Client.Link where
  /-- The server process. -/
  child : Ideil.Rt.IO.Child
  /-- The server's stdin, where frames are written (under the client's write lock). -/
  stdin : Fd

/-- The result of the report of the server about a stopped file worker (a `fatalError` progress) for
a document (see the module docstring, "A worker that stops"). -/
inductive Stop where
  /-- The worker runs, or a new one checks the version last sent. -/
  | running
  /-- The server reported that the worker stopped. The engine asks if it is alive (`probeStopped`).
  -/
  | probing
  /-- The worker stopped for this text, until the next edit. It is alive with imports that do not
  build (`crash` false), or it crashed again after the text was sent again (`crash` true). -/
  | stopped (crash : Bool)
  deriving Inhabited, BEq, Repr

/-- One open document as the server knows it. -/
structure DocInfo where
  /-- The document's path. -/
  path : System.FilePath
  /-- Its `file://` URI (`pathToUri`), which names it in every message. -/
  uri : DocumentUri
  /-- The version last sent (`State.nextVersion`). -/
  version : Nat
  /-- The text of that version, for position conversions. -/
  text : FileMap
  /-- The same text as a string, with `\r\n` normalized to `\n` (what is sent). -/
  raw : String
  /-- Texts of recent versions, to convert UTF-16 positions of late messages. -/
  texts : Array (Nat × FileMap) := #[]
  /-- Merged raw diagnostics and the version they belong to. -/
  diagParams : Option (Nat × PublishDiagnosticsParams) := none
  /-- `diagParams` converted and sorted (`Engine.diagnostics`). -/
  diags : Array Diagnostic := #[]
  /-- Set by `didOpen` and `didChange`. An idle or fatal progress, `waitIdle` and the exit of the
  server clear it. -/
  busy : Bool := true
  /-- The line that is in elaboration, from the latest progress. -/
  progressLine : Option Nat := none
  /-- The server reported that the worker of this document stopped, and the result (`Stop`). It is
  `running` again when a new version is sent. -/
  stop : Stop := .running
  /-- The note of a `stopped` document was handed out (`status`). -/
  stopNoted : Bool := false
  /-- The last time when this text was sent again after its worker crashed (`probeStopped`). It is
  `none` after the last edit. A crash in `crashLoopMs` of that time stops the document. -/
  crashResentAt : Option Nat := none
  deriving Inhabited

/-- True if the worker of the document is reported stopped (probed, or found stopped). Requests
about the document answer nothing at once. -/
def DocInfo.crashed (d : DocInfo) : Bool := d.stop != .running

/-- `d` with the text of `version` remembered. The function keeps the last eight. -/
def DocInfo.remember (d : DocInfo) (version : Nat) (text : FileMap) : DocInfo :=
  let kept := if d.texts.size ≥ 8 then d.texts.eraseIdxIfInBounds 0 else d.texts
  { d with texts := kept.push (version, text) }

/-- The remembered text of version `v`, if it is among the last eight. -/
def DocInfo.textFor? (d : DocInfo) (v : Nat) : Option FileMap :=
  d.texts.findSome? fun (v', t) => if v == v' then some t else none

/-- An answer as the server sent it: the result, or its error (code and message). -/
abbrev Answer := Except (Int × String) Json

/-- What a request came to (`call`). -/
inductive Reply where
  /-- The server's result. -/
  | ok (result : Json)
  /-- The server's error answer, with its LSP code (`contentModified`, …). -/
  | error (code : Int) (message : String)
  /-- No answer before the deadline. The request was cancelled. -/
  | timeout
  /-- The request got no answer: the server is gone, or there is no document. -/
  | failed (why : String)
  deriving Inhabited

/-- The result of an `ok` reply. -/
def Reply.result? : Reply → Option Json
  | .ok j => some j
  | _ => none

/-- LSP's code for "the document changed while the request ran" (also: a request for a closed
file, a version that is not the current one). -/
def contentModified : Int := -32801

/-- LSP's code for "the server has no handler for this method" (an older server). -/
def methodNotFound : Int := -32601

/-- The codes of Lean for the answer to a pending request whose file worker stopped. `workerExited`
is for exit code 1 of the worker, and `workerCrashed` is for all other codes. The watchdog of Lean
answers each pending request of that document with one of them. -/
def workerGoneCodes : Array Int := #[-32901, -32902]

/-- The engine's state, shared by the UI thread, the reader and the stderr task. -/
structure State where
  /-- How the server is started. -/
  cfg : Config
  /-- The current server. It is `none` before the first spawn and after a kill. -/
  conn : IO.Ref (Option Conn)
  /-- Ids (from 0), pending requests, the write lock, generations and the stderr tail. -/
  client : Client.Client RequestID Answer
  /-- The open documents by URI. -/
  docs : IO.Ref (Std.HashMap String DocInfo)
  /-- The URI of the current document (`openDoc`). It is `none` before the first document. -/
  current : IO.Ref (Option String)
  /-- The next version sent for any document. -/
  nextVersion : IO.Ref Nat
  /-- The newest busy `fileProgress` body that the reader dropped without a read (rate limit).
  `status` reads it, so the last progress before a quiet period is not lost. A `fatalError` is never
  dropped. -/
  pendingProgress : IO.Ref (Option ByteArray)
  /-- The last engine-level failure (exit report, crashed file worker, write or parse error). -/
  lastError : IO.Ref (Option String)
  /-- When a document was last re-sent after a request timed out (`resend`), by URI. -/
  recoveredAt : IO.Ref (Std.HashMap String Nat)
  /-- How many documents were re-sent after a timeout (for the status line and the tests). -/
  recoveries : IO.Ref Nat
  /-- The server's and its workers' resident memory in MB, and when it was sampled. -/
  rss : IO.Ref (Option Nat × Nat)
  /-- A flag that is true when `initialized` was sent to the current server, and the requests of the
  server that came before it. The engine answers those requests directly after `initialized`,
  because older servers read `initialized` before all other messages. -/
  handshake : IO.Ref (Bool × Array RequestID)
  /-- The capabilities of the server from its `initialize` answer (`Json.null` before it). The
  legend of the semantic tokens is read from them. -/
  caps : IO.Ref Json
  /-- The methods the server answered with "method not found": the features they serve are off
  (`Ideil.Engine.External.Nav`), and are not asked again. -/
  off : IO.Ref (Array String)
  /-- One-shot notes for the message line (a feature switched off), handed out one at a time by
  `status`. -/
  notes : IO.Ref (Array String)
  /-- The (document URI, method) pairs whose request crashed the worker of the document two times
  for the same text. The feature is off for that document until it is edited or closed, or the
  engine restarts (`Ideil.Engine.External.Nav`). -/
  crashOff : IO.Ref (Array (String × String))
  /-- The (document URI, method) pairs whose request was pending when the worker of the document
  crashed one time for its current text. This is the first strike, and the second strike switches
  the feature off. -/
  crashStrikes : IO.Ref (Array (String × String))

/-- The current document. -/
def currentDoc? (st : State) : IO (Option DocInfo) := do
  let some u ← st.current.get | return none
  return (← st.docs.get)[u]?

/-- Changes the document `uri` (nothing when it is not open). -/
def modifyDoc (st : State) (uri : String) (f : DocInfo → DocInfo) : IO Unit :=
  st.docs.modify fun m => match m[uri]? with
    | some d => m.insert uri (f d)
    | none => m

/-- Writes one LSP message to the server (nothing without a live server). -/
def send (st : State) (msg : JsonRpc.Message) : IO Unit := do
  let some c ← st.conn.get | return
  st.client.write c.toLink
    (c.stdin.writeAll (Client.lspFrame (toJson msg).compress).toUTF8)
    -- the first reason stays (a server stopped for not reading fails the blocked write too)
    fun e => st.lastError.modify (·.orElse fun _ => some s!"write to {st.cfg.label} failed: {e}")

/-- Sends a notification. -/
def notify {α : Type} [ToJson α] (st : State) (method : String) (params : α) : IO Unit :=
  send st (Notification.mk method params)

/-- Sends a request, and returns its id and the promise that its answer resolves. A request to a
dead server is refused at once (the reader already reported the exit). -/
def request {α : Type} [ToJson α] (st : State) (method : String) (params : α) :
    IO (RequestID × IO.Promise (Except String Answer)) := do
  let alive ← match ← st.conn.get with
    | some c => c.alive.get
    | none => pure false
  st.client.request (fun n => .num n) (fun id => send st (Request.mk id method params))
    (refuse? := if alive then none else some s!"{st.cfg.label} is not running")

/-- Awaits an answer for at most `timeoutMs`. On timeout, `$/cancelRequest` cancels the request. -/
def await (st : State) (id : RequestID) (p : IO.Promise (Except String Answer))
    (timeoutMs : Nat) : IO Reply := do
  match ← st.client.await id p timeoutMs (notify st "$/cancelRequest" (CancelParams.mk id)) with
  | some (.ok (.ok j)) => return .ok j
  | some (.ok (.error (code, msg))) => return .error code msg
  | some (.error why) => return .failed why
  | none => return .timeout

/-- One request with a deadline of `timeoutMs`: sends it and waits for its answer. -/
def call {α : Type} [ToJson α] (st : State) (method : String) (params : α) (timeoutMs : Nat) :
    IO Reply := do
  let (id, p) ← request st method params
  await st id p timeoutMs

/-- How often (ms) at most a document is re-sent after a request about it timed out. -/
def recoverEveryMs : Nat := 2000

/-- Sends the document `uri` again as a new version, with the text that it holds, and with its
record as `f` leaves it. The document is `running` and busy again, and its stop note is cleared. The
server then starts a new file worker for it when its worker is gone.

The function takes the text in the same step that records the new version. Thus, if an edit came in
the meantime, the edit is what is sent. The function does nothing when `uri` is not open. -/
def sendAgain (st : State) (uri : String) (f : DocInfo → DocInfo := id) : IO Unit := do
  let v ← st.nextVersion.modifyGet fun n => (n, n + 1)
  let raw? ← st.docs.modifyGet fun m => match m[uri]? with
    | some d =>
      (some d.raw, m.insert uri
        (f { d.remember v d.text with version := v, busy := true, stop := .running,
                                      stopNoted := false }))
    | none => (none, m)
  let some raw := raw? | return
  st.recoveries.modify (· + 1)
  notify st "textDocument/didChange"
    ({ textDocument := { uri, version? := some v },
       contentChanges := #[.fullChange raw] } : DidChangeTextDocumentParams)

/-- Sends the document `uri` again (`sendAgain`) after a request about it got to its deadline. The
server then starts a new file worker for it when its worker is gone without a report. This occurs at
most one time in each `recoverEveryMs` for each document. It never occurs for a document that is
reported stopped, because that report has its own rule (`probeStopped`). -/
def resend (st : State) (uri : String) : IO Unit := do
  if (← st.docs.get)[uri]?.any (·.crashed) then return
  let now ← IO.monoMsNow
  let due ← st.recoveredAt.modifyGet fun m =>
    if now < m.getD uri 0 + recoverEveryMs && m.contains uri then (false, m)
    else (true, m.insert uri now)
  if due then sendAgain st uri

/-- `{textDocument: {uri}, position}` for `pos` in document `d`. -/
def docPosParams (d : DocInfo) (pos : Pos) : Json :=
  json% {textDocument: {uri: $(d.uri)}, position: $(pos.toLsp d.text)}

/-- `{textDocument: {uri, version}, position}` for `pos` in document `d`. This is for the requests
of Beam, which use the exact current version. -/
def docVersionPosParams (d : DocInfo) (pos : Pos) : Json :=
  json% {textDocument: {uri: $(d.uri), version: $(d.version)}, position: $(pos.toLsp d.text)}

/-- `d` with a `publishDiagnostics` folded in. An old version is dropped, and the diagnostics of the
same version are merged (the server publishes them in parts). The result is converted against the
text of its own version. -/
def DocInfo.withDiagnostics (d : DocInfo) (p : PublishDiagnosticsParams) : DocInfo :=
  let v := p.version?.map Int.toNat |>.getD d.version
  let merged? := match d.diagParams with
    | some (pv, pp) =>
      if v < pv then none
      else if v == pv then some (Ipc.mergePublishDiagnosticsParams (some pp) p)
      else some (Ipc.mergePublishDiagnosticsParams none p)
    | none => some (Ipc.mergePublishDiagnosticsParams none p)
  match merged? with
  | none => d
  | some merged =>
    let d := { d with diagParams := some (v, merged) }
    match d.textFor? v with
    | none => d
    | some text =>
      { d with diags := sortDiagnostics <| merged.diagnostics.filterMap (Diagnostic.ofLsp? text) }

/-- Folds a `publishDiagnostics` into its document's state (`DocInfo.withDiagnostics`). -/
def handleDiagnostics (st : State) (p : PublishDiagnosticsParams) : IO Unit :=
  modifyDoc st p.uri (·.withDiagnostics p)

/-- How long (ms) the engine waits for an answer from a worker that is reported stopped
(`probeStopped`). An alive worker (with imports that do not build) answers at once. A dead worker
never answers. -/
def stopProbeMs : Nat := 2000

/-- A time in ms. The same text can be sent again after a crash (`DocInfo.crashResentAt`). If the
worker of the document crashes again in this time, the document stops. Thus, the text crashes its
worker each time. -/
def crashLoopMs : Nat := 60000

/-- The server reported that the worker of document `uri` stopped at version `v`. This function then
asks the worker (`textDocument/waitForDiagnostics`, deadline `stopProbeMs`).

* An answer that is not one of the `workerGoneCodes` of the watchdog means that the worker is alive
  (its imports do not build). The document is `stopped` until its next edit.
* No answer means that the worker is gone. The document is sent again (`sendAgain`), one time for
  each text in `crashLoopMs`. A second crash in that time stops it (`stopped true`).

The function does nothing when the document was edited, sent again or closed in the meantime. -/
def probeStopped (st : State) (uri : String) (v : Nat) : IO Unit := do
  let r ← call st "textDocument/waitForDiagnostics"
    ({ uri, version := v } : WaitForDiagnosticsParams) stopProbeMs
  let alive := match r with
    | .ok _ => true
    | .error code _ => !workerGoneCodes.contains code
    | .timeout | .failed _ => false
  let now ← IO.monoMsNow
  let again? ← st.docs.modifyGet fun m => match m[uri]? with
    | some d =>
      if d.version != v || d.stop != .probing then (none, m)
      else
        let loop := d.crashResentAt.any (now < · + crashLoopMs)
        if alive || loop then (some false, m.insert uri { d with stop := .stopped (!alive) })
        else (some true, m)
    | none => (none, m)
  if again? == some true then
    sendAgain st uri fun d => { d with crashResentAt := some now }

/-- The server says that the worker of document `uri` stopped at version `v`. The report is a
`fatalError` progress, or a request about the document answered with `workerGoneCodes`. A running
document at that version becomes `probing` (`probeStopped`, on its own task). A report for an older
version is late, and the function drops it. -/
def reportStopped (st : State) (uri : String) (v : Nat) : IO Unit := do
  let fresh ← st.docs.modifyGet fun m => match m[uri]? with
    | some d =>
      if d.stop != .running || v < d.version then (false, m)
      else (true, m.insert uri { d with busy := false, progressLine := none, stop := .probing })
    | none => (false, m)
  if fresh then Client.background (probeStopped st uri v)

/-- The text of a request's failure when the current document's worker is reported stopped. -/
def stoppedReason : String := "the worker for this file stopped"

/-- A request about the current document. `params` builds its parameters from the document (its URI,
version and text), and the request is sent with a deadline of `timeoutMs`.

* A `contentModified` answer (the document changed in the meantime) is tried again one time, with
  the parameters of the document as it is then.
* The answer comes with the record of the document that it was asked for. Its positions refer to the
  text of that version.
* With `recover`, a timeout sends the document again (`resend`).
* The result is `failed` without a document. It is `failed` at once (`stoppedReason`) when the
  worker of the document is reported stopped (`DocInfo.crashed`). The server answers nothing for
  such a document.
* An answer that says that the worker stopped (`workerGoneCodes`) reports the worker stopped
  (`reportStopped`). -/
def callDocWith (st : State) (method : String) (params : DocInfo → Json) (timeoutMs : Nat)
    (recover : Bool := false) : IO (Reply × Option DocInfo) := do
  let some d ← currentDoc? st | return (.failed "no document", none)
  if d.crashed then return (.failed stoppedReason, some d)
  let r ← call st method (params d) timeoutMs
  match r with
  | .error code _ =>
    -- Lean's watchdog answers the requests pending for a document whose worker died this way
    if workerGoneCodes.contains code then reportStopped st d.uri d.version
    if code != contentModified then return (r, some d)
    let some d' ← currentDoc? st | return (r, some d)
    if d'.crashed then return (.failed stoppedReason, some d')
    return (← call st method (params d') timeoutMs, some d')
  | .timeout =>
    if recover then resend st d.uri
    return (r, some d)
  | _ => return (r, some d)

/-- `callDocWith`'s reply alone, for a request whose answer holds no positions. -/
def callDoc (st : State) (method : String) (params : DocInfo → Json) (timeoutMs : Nat)
    (recover : Bool := false) : IO Reply :=
  return (← callDocWith st method params timeoutMs recover).1

/-- Document `d` after a progress notice of version `version?` (`none` means the own version of the
document), whose first processed line is `first?`. The document is busy when a line is in progress.
It does not change for a notice of a different version than the one that `d` holds. -/
def progressOf (version? : Option Nat) (first? : Option Nat) (d : DocInfo) : DocInfo :=
  if version?.getD d.version != d.version then d
  else { d with busy := first?.isSome, progressLine := first? }

/-- A `$/lean/fileProgress` notification, by the fields that IDEiL reads. These are the document,
its version, and a flag that is true if a range has kind `fatalError`. The last field is the start
line of the first range (`none` means that nothing is in progress).

A `fatalError` for the version that was sent last makes a running document `probing`
(`probeStopped`, on its own task). A `fatalError` for an older version is late, and the function
drops it. The version is compared in the one update of the document (`progressOf`). Thus, a notice
of an older version that comes when `updateText` gives a newer version does not change the `busy` of
the newer version. -/
def handleProgressOf (st : State) (uri : String) (version? : Option Nat) (fatal : Bool)
    (first? : Option Nat) : IO Unit := do
  let some d := (← st.docs.get)[uri]? | return
  if fatal then
    reportStopped st uri (version?.getD d.version)
    return
  modifyDoc st uri (progressOf version? first?)

/-- Folds a parsed `$/lean/fileProgress` into the state (`handleProgressOf`). -/
def handleProgress (st : State) (p : LeanFileProgressParams) : IO Unit :=
  handleProgressOf st p.textDocument.uri p.textDocument.version?
    (p.processing.any (·.kind == .fatalError)) (p.processing[0]?.map (·.range.start.line))

/-! ### Progress without a JSON parse

`$/lean/fileProgress` comes for each command that the server elaborates. A full JSON parse of each
one takes most of the time of the reader thread on a big file. Thus, the reader takes the body of
each message as bytes. It reads these few fields directly from them, with a byte search, and only
from the first range. All that it cannot read (and each other message) goes through `Json.parse`. -/

/-- The index directly after the first `pat` in `b` at or after `i`. -/
private def findAfter (b pat : ByteArray) (i : Nat := 0) : Option Nat := Id.run do
  if pat.size == 0 then return some i
  let mut k := i
  while k + pat.size ≤ b.size do
    if b[k]! == pat[0]! then
      let mut ok := true
      for j in [1:pat.size] do
        if b[k + j]! != pat[j]! then ok := false; break
      if ok then return some (k + pat.size)
    k := k + 1
  return none

/-- The decimal number at `i` in `b`. -/
private def natAt? (b : ByteArray) (i : Nat) : Option Nat := Id.run do
  let mut k := i
  let mut v := 0
  while k < b.size && 48 ≤ b[k]! && b[k]! ≤ 57 do
    v := v * 10 + (b[k]! - 48).toNat
    k := k + 1
  return if k == i then none else some v

/-- `(uri, version, fatal, first line)` of a `$/lean/fileProgress` body (UTF-8), or `none` when
it is another message or not the expected compact JSON (an escape in the URI, …). -/
def fastProgressBytes? (b : ByteArray) : Option (String × Option Nat × Bool × Option Nat) := do
  let _ ← findAfter b "\"method\":\"$/lean/fileProgress\"".toUTF8
  let u ← findAfter b "\"uri\":\"".toUTF8
  let e ← findAfter b "\"".toUTF8 u
  let uri ← String.fromUTF8? (b.extract u (e - 1))
  if uri.contains '\\' then none
  let version? := (findAfter b "\"version\":".toUTF8).bind (natAt? b)
  let p ← findAfter b "\"processing\":[".toUTF8
  if b[p]? == some 93 then return (uri, version?, false, none)  -- `]`
  -- ranges' keys come sorted (`end` before `start`); kind 2 is `fatalError`
  let fatal := (findAfter b "\"kind\":2".toUTF8 p).isSome
  let st ← findAfter b "\"start\":{".toUTF8 p
  let ln ← (findAfter b "\"line\":".toUTF8 st).bind (natAt? b)
  return (uri, version?, fatal, some ln)

/-- `fastProgressBytes?` of a text body. -/
def fastProgress? (body : String) : Option (String × Option Nat × Bool × Option Nat) :=
  fastProgressBytes? body.toUTF8

/-- The LSP code of an error answer. -/
def errorCodeInt (c : ErrorCode) : Int :=
  match (toJson c).getInt? with
  | .ok n => n
  | .error _ => 0

/-- Handles one parsed message:

* an answer resolves its request;
* diagnostics and progress go into the state;
* a request from the server (`client/registerCapability`, `workspace/inlayHint/refresh`,
  `workspace/semanticTokens/refresh`, …) gets the answer `null`. -/
def handleMessage (st : State) (msg : JsonRpc.Message) : IO Unit := do
  match msg with
  | .response id result => st.client.resolve id (.ok (.ok result))
  | .responseError id code message _ =>
    st.client.resolve id (.ok (.error (errorCodeInt code, message)))
  | .notification "textDocument/publishDiagnostics" (some params) =>
    if let .ok p := fromJson? (α := PublishDiagnosticsParams) (toJson params) then
      handleDiagnostics st p
  | .notification "$/lean/fileProgress" (some params) =>
    if let .ok p := fromJson? (α := LeanFileProgressParams) (toJson params) then
      handleProgress st p
  | .request id _ _ =>
    -- before `initialized` is sent the answer waits (`spawn` sends it then)
    let now ← st.handshake.modifyGet fun (done, q) =>
      if done then (true, (done, q)) else (false, (done, q.push id))
    if now then send st (.response id .null)
  | _ => pure ()

/-- How `lean --server` starts a `$/lean/fileProgress` body (compact JSON, keys sorted). -/
def progressPrefix : ByteArray :=
  "{\"jsonrpc\":\"2.0\",\"method\":\"$/lean/fileProgress\",\"params\":{\"processing\":[".toUTF8

/-- True if `b` is a `$/lean/fileProgress` notification that still lists ranges in progress (a
prefix test, with no search). -/
def busyProgress (b : ByteArray) : Bool := Id.run do
  let n := progressPrefix.size
  if b.size ≤ n then return false
  for i in [0:n] do
    if b[i]! != progressPrefix[i]! then return false
  return b[n]! != 93  -- not `]`

/-- True if a busy `fileProgress` body (`busyProgress`) lists a range of kind `fatalError` (a
stopped worker, which the rate limit never drops). -/
def fatalProgress (b : ByteArray) : Bool :=
  (findAfter b "\"kind\":2".toUTF8 progressPrefix.size).isSome

/-- The reader drops a busy `fileProgress` without a read if it comes less than this many ms after
the last one handled. (The worker sends one for each command, thousands each second on a big file of
short declarations.) Only the newest progress is shown. The reader always reads the last progress
(nothing in progress, so not `busyProgress`) and the progress of a stopped worker (`fatalProgress`).
-/
def progressEveryMs : Nat := 100

/-- One message body from the server: `fileProgress` by its fields (`fastProgressBytes?`), the
rest through `Json.parse`. -/
def handleBody (st : State) (body : ByteArray) : IO Unit := do
  try
    match fastProgressBytes? body with
    | some (uri, v, fatal, first?) => handleProgressOf st uri v fatal first?
    | none =>
      let text ← match String.fromUTF8? body with
        | some t => pure t
        | none => throw (IO.userError "LSP body is not UTF-8")
      match Json.parse text >>= fromJson? (α := JsonRpc.Message) with
      | .ok msg => handleMessage st msg
      | .error e => st.lastError.set (some s!"bad message: {e}")
  catch e => st.lastError.set (some s!"bad message: {e}")

/-- How long the reader waits for the exit code of the server, after the output of the server ended,
before it reports the exit (ms). -/
def exitReportMs : Nat := 500

/-- The stdout of the server, one LSP message at a time, until it ends. The bodies are bytes, and
`progressEveryMs` limits the rate of busy progress. The state of the fold is the time when the last
busy progress was handled. Then the exit report. -/
def readerLoop (st : State) (c : Conn) (stdout : Fd) : IO Unit := do
  let isCurrent : IO Bool := return (← st.conn.get).map (·.gen) == some c.gen
  let fr ← Client.FrameReader.new stdout.readSome
  Client.readLoop fr.next (s := 0)
    (fun lastProgMs body => do
      let current ← isCurrent
      let now ← IO.monoMsNow
      let busyP := busyProgress body
      if busyP && now < lastProgMs + progressEveryMs && !fatalProgress body then
        if current then st.pendingProgress.set (some body)
        return lastProgMs
      if current then
        if busyP || (fastProgressBytes? body).isSome then st.pendingProgress.set none
        handleBody st body
      return if busyP then now else lastProgMs)
    (do
      try stdout.close catch _ => pure ()
      st.client.endOfOutput c.toLink isCurrent exitReportMs
        (fun code tail => do
          st.lastError.set (some (Client.exitReport st.cfg.label code tail))
          st.docs.modify fun m =>
            m.fold (init := m) fun m u d => m.insert u { d with busy := false })
        s!"{st.cfg.label} exited" (recheck := true))

/-- The server's stderr into the tail, until it ends. -/
def stderrLoop (st : State) (fd : Fd) : IO Unit := do
  let rd ← Ideil.Rt.IO.LineReader.new fd
  Client.readLoop rd.next (s := ())
    (fun () line => st.client.pushTail line.trimAsciiEnd.copy)
    (try fd.close catch _ => pure ())

/-- Kills the server (if any and not exited yet). Its reader then sees EOF but is no longer
current. -/
def kill (st : State) : IO Unit := do
  let some c ← st.conn.get | return
  st.client.kill c.toLink (st.conn.set none) (why := s!"{st.cfg.label} restarted") do
    if (← c.exitCode.get).isNone then
      try c.child.kill catch _ => pure ()
    try c.stdin.close catch _ => pure ()

/-- The reason why a server that stopped the read of its input was stopped
(`Client.Link.watchWrites`). -/
def stoppedReadingNote (label : String) (ms : Nat) : String :=
  s!"{label} stopped reading its input (a message waited {ms} ms), so it was stopped"

/-- Starts the server (through `Ideil.Rt.Permit.spawn`, with the permit that `Config.gate` gives),
and does the `initialize` handshake. -/
def spawn (st : State) : IO Unit := do
  kill st
  let permit ← st.cfg.gate
  let gen ← st.client.nextGen
  let child ← permit.spawn {
    cmd := st.cfg.leanCmd
    args := #["--server"] ++ st.cfg.serverArgs
    cwd := st.cfg.cwd
    env := st.cfg.env
    stdin := .piped, stdout := .piped, stderr := .piped
  }
  let (some stdin, some stdout, some stderr) := (child.stdin?, child.stdout?, child.stderr?)
    | throw (IO.userError s!"{st.cfg.label}: no pipes")
  let c : Conn := { toLink := ← Client.Link.new gen, child, stdin }
  st.handshake.set (false, #[])
  st.conn.set (some c)
  -- reaped by the waiter (`Child.wait` forgets it for the app's exit, `Ideil.Rt.Signal`)
  c.watchExit child.wait
  -- a server that stops reading its input is killed once a frame has waited for it too long
  c.watchWrites (deadlineMs := st.cfg.writeDeadlineMs) do
    -- the exit report ends with the stderr tail: the reason is its last line
    st.client.pushTail s!"IDEiL: {stoppedReadingNote st.cfg.label st.cfg.writeDeadlineMs}"
    st.lastError.set (some (stoppedReadingNote st.cfg.label st.cfg.writeDeadlineMs))
    try child.kill catch _ => pure ()
  st.client.stderrTail.set #[]
  Client.background (readerLoop st c stdout)
  Client.background (stderrLoop st stderr)
  let params : InitializeParams := {
    processId? := none
    initializationOptions? := some { hasWidgets? := some false, logCfg? := none }
    capabilities := {}
  }
  match ← call st "initialize" params st.cfg.initTimeoutMs with
  | .ok res =>
    st.caps.set ((res.getObjVal? "capabilities").toOption.getD .null)
    notify st "initialized" InitializedParams.mk
    -- the server's requests that came before `initialized` (Lean 4.8's watchdog registers its
    -- file watcher before it reads `initialized`, and reads nothing else first)
    for id in ← st.handshake.modifyGet fun (_, q) => (q, (true, #[])) do
      send st (.response id .null)
  | .error _ e | .failed e =>
    st.lastError.set (some s!"initialize failed: {(← st.lastError.get).getD e}")
  | .timeout => st.lastError.set (some "initialize timed out")

/-- Sends `didOpen` for document `d`. -/
def sendOpen (st : State) (d : DocInfo) : IO Unit :=
  notify st "textDocument/didOpen"
    ({ textDocument := { uri := d.uri, languageId := "lean", version := d.version, text := d.raw } }
      : DidOpenTextDocumentParams)

/-- The crash strikes and switch-offs of the document `uri` are forgotten (its text changed, it
was closed). -/
def forgetCrashes (st : State) (uri : String) : IO Unit := do
  st.crashOff.modify (·.filter (·.1 != uri))
  st.crashStrikes.modify (·.filter (·.1 != uri))

/-- A new version of the current document with `text` (`didChange`, full text). A document that is
reported stopped runs again (the server starts a new worker for the new version). -/
def updateText (st : State) (text : String) : IO Unit := do
  let some d ← currentDoc? st | throw <| .userError "Engine.update before openDoc"
  let raw := text.crlfToLf
  let fm := raw.toFileMap
  let v ← st.nextVersion.modifyGet fun n => (n, n + 1)
  modifyDoc st d.uri fun d =>
    { d.remember v fm with version := v, text := fm, raw, busy := true, stop := .running,
                           stopNoted := false, crashResentAt := none }
  -- a new text: the features its old text crashed are asked again
  forgetCrashes st d.uri
  notify st "textDocument/didChange"
    ({ textDocument := { uri := d.uri, version? := some v },
       contentChanges := #[.fullChange raw] } : DidChangeTextDocumentParams)

/-- `Engine.openDoc`: makes `path` the current document. A document that the server already has open
stays elaborated (with a `didChange` only when `text` is different from what it holds). A different
document is opened (`didOpen`). The documents opened before stay open until `closeDoc`. -/
def openDoc (st : State) (path : System.FilePath) (text : String) : IO Unit := do
  let uri ← pathToUri path
  st.current.set (some uri)
  if let some d := (← st.docs.get)[uri]? then
    if d.raw != text.crlfToLf then updateText st text
    return
  let raw := text.crlfToLf
  let fm := raw.toFileMap
  let v ← st.nextVersion.modifyGet fun n => (n, n + 1)
  let d := DocInfo.remember { path, uri, version := v, text := fm, raw } v fm
  st.docs.modify (·.insert uri d)
  sendOpen st d

/-- `Engine.closeDoc`: closes `path` on the server (its file worker ends). The function does nothing
when the document is not open. The current document stays the current one until a different document
is opened. -/
def closeDoc (st : State) (path : System.FilePath) : IO Unit := do
  let uri ← pathToUri path
  let some _ ← st.docs.modifyGet (fun m => (m[uri]?, m.erase uri)) | return
  st.recoveredAt.modify (·.erase uri)
  forgetCrashes st uri
  if (← st.current.get) == some uri then st.current.set none
  notify st "textDocument/didClose"
    ({ textDocument := { uri } } : DidCloseTextDocumentParams)

/-- `Engine.goalsAt`: `$/lean/plainGoal`, or else `$/lean/plainTermGoal` (a term goal). Each waits
up to the goal timeout, and a timeout sends the document again (the `recover` of `callDoc`). The
result is `none` at once when the worker of the document is reported stopped (`callDoc`). -/
def goalsAt (st : State) (pos : Pos) : IO (Option Goals) := do
  let t := st.cfg.goalTimeoutMs
  let some j :=
      (← callDoc st "$/lean/plainGoal" (docPosParams · pos) t (recover := true)).result?
    | return none
  if let .ok (g : PlainGoal) := fromJson? j then
    return some { goals := g.goals }
  let some j := (← callDoc st "$/lean/plainTermGoal" (docPosParams · pos) t
      (recover := true)).result?
    | return none
  if let .ok (g : PlainTermGoal) := fromJson? j then
    return some { goals := #[g.goal], isTermGoal := true }
  return none

/-- The symbol kind of the engine for an LSP symbol kind, as `Embedded.flattenSymbols` maps it. Lean
reports namespaces and sections as `namespace` (an anonymous section is named `<section>`), and each
declaration as `method`. -/
def symbolKindOf (name : String) (k : Lsp.SymbolKind) : SymbolKind :=
  match k with
  | .namespace => if name == "<section>" then .section else .namespace
  | _ => .declaration

/-- A hierarchical `DocumentSymbol[]`, preorder with the nesting depth. -/
partial def hierarchicalSymbols (text : FileMap) (depth : Nat) (arr : Array Json)
    (acc : Array Symbol) : Array Symbol :=
  arr.foldl (init := acc) fun acc x =>
    match x.getObjValAs? String "name", x.getObjValAs? Lsp.SymbolKind "kind",
        x.getObjValAs? Lsp.Range "range" with
    | .ok name, .ok k, .ok r =>
      let sel := (x.getObjValAs? Lsp.Range "selectionRange").toOption.getD r
      let acc := acc.push { name, kind := symbolKindOf name k, range := Range.ofLsp text r,
                            selection := Range.ofLsp text sel, depth }
      let children := (x.getObjValAs? (Array Json) "children").toOption.getD #[]
      hierarchicalSymbols text (depth + 1) children acc
    | _, _, _ => acc

/-- A flat `SymbolInformation[]`, sorted by position. The depth is the number of earlier symbols
whose range contains the range of the symbol. The selection is the whole range, because there is no
selection. -/
def flatSymbols (text : FileMap) (arr : Array Json) : Array Symbol := Id.run do
  let xs := arr.filterMap fun x =>
    match x.getObjValAs? String "name", x.getObjValAs? Lsp.SymbolKind "kind",
        (x.getObjVal? "location").bind (·.getObjValAs? Lsp.Range "range") with
    | .ok name, .ok k, .ok r => some (name, symbolKindOf name k, Range.ofLsp text r)
    | _, _, _ => none
  let xs := xs.qsort fun (_, _, a) (_, _, b) =>
    compare a.start b.start == .lt || (a.start == b.start && compare a.stop b.stop == .gt)
  let mut stack : Array Range := #[]
  let mut out : Array Symbol := #[]
  for (name, kind, r) in xs do
    while stack.size > 0 && !(compare stack.back!.start r.start != .gt &&
        compare r.stop stack.back!.stop != .gt) do
      stack := stack.pop
    out := out.push { name, kind, range := r, selection := r, depth := stack.size }
    stack := stack.push r
  return out

/-- The outline from a `textDocument/documentSymbol` answer. The answer is a `DocumentSymbol[]`
(what the server of Lean sends) or a `SymbolInformation[]` (entries with a `location`). All other
answers give an empty outline. -/
def symbolsOfJson (text : FileMap) (j : Json) : Array Symbol :=
  match j.getArr? with
  | .error _ => #[]
  | .ok arr =>
    if arr.any fun x => (x.getObjVal? "location").isOk then flatSymbols text arr
    else hierarchicalSymbols text 0 arr #[]

/-- `textDocument/documentSymbol`. The server of Lean answers after the whole file is elaborated
(its handler waits for each command). Thus, the bridge asks only when the server is idle. -/
def symbols (st : State) : IO (Array Symbol) := do
  let (r, d?) ← callDocWith st "textDocument/documentSymbol"
    (fun d => json% {textDocument: {uri: $(d.uri)}}) st.cfg.goalTimeoutMs
  let (some j, some d) := (r.result?, d?) | return #[]
  return symbolsOfJson d.text j

/-- `Engine.waitIdle`: `textDocument/waitForDiagnostics` (`{uri, version}`) for the current version,
for at most `timeoutMs`. On its answer, the document is idle unless a newer version was sent in the
meantime.

The result is true when the server answered in time. It is also true when the worker of the document
is `stopped`, because the server answers nothing more about it and its diagnostics are final. When
the engine probes a stopped worker, the function waits for the result (`probeStopped`). After a
crash, it waits for the version that was sent again. -/
def waitIdle (st : State) (timeoutMs : Nat) : IO Bool := do
  let deadline := (← IO.monoMsNow) + timeoutMs
  repeat
    let now ← IO.monoMsNow
    let some d ← currentDoc? st | return true
    if let .stopped _ := d.stop then return true
    if now ≥ deadline then return false
    if d.stop == .probing then
      IO.sleep 50
      continue
    let t ← IO.asTask (prio := .dedicated) (call st "textDocument/waitForDiagnostics"
        ({ uri := d.uri, version := d.version } : WaitForDiagnosticsParams) (deadline - now))
    -- the version waited for was reported stopped or replaced meanwhile: wait for what came of it
    let moved : IO Bool := return (← currentDoc? st).all fun d' =>
      d'.uri != d.uri || d'.version != d.version || d'.crashed
    let mut changed := false
    repeat
      if ← IO.hasFinished t then break
      if ← moved then changed := true; break
      IO.sleep 50
    if changed then continue
    match t.get with
    | .ok (.ok _) =>
      if ← moved then continue
      modifyDoc st d.uri fun d' =>
        if d'.version == d.version then { d' with busy := false } else d'
      return true
    | _ => if ← moved then continue else return false
  return false

/-- The orderly LSP shutdown (`Client.stop`): `shutdown`, `exit`, then the kill. If a frame is in
the process of a write, only the kill is sent. (It is possible that the server stopped the read of
its input, and the quit never waits for the write lock.) -/
def shutdown (st : State) : IO Unit := do
  let some c ← st.conn.get | return
  -- a write in progress (a server that may have stopped reading) is not waited for
  if (← c.writingSince.get).isSome then
    kill st
    return
  Client.stop (some c.toLink)
    (do
      let _ ← call st "shutdown" Json.null Client.shutdownReplyMs
      notify st "exit" Json.null)
    -- detach first so the reader does not report the expected EOF as a crash
    (st.conn.set (some { c with gen := 0 }))
    (kill st)

/-- `Engine.restart`: a new server. The current document is opened in it again. The other documents
are forgotten, because the editor opens a document again when it is shown. -/
def restart (st : State) : IO Unit := do
  st.lastError.set none
  -- the features a crash switched off are asked again
  st.crashOff.set #[]
  st.crashStrikes.set #[]
  spawn st
  let cur? ← currentDoc? st
  st.docs.set {}
  st.recoveredAt.set {}
  if let some d := cur? then
    let v ← st.nextVersion.modifyGet fun n => (n, n + 1)
    let d := DocInfo.remember
      { path := d.path, uri := d.uri, version := v, text := d.text, raw := d.raw } v d.text
    st.docs.modify (·.insert d.uri d)
    sendOpen st d

/-- How often (ms) at most the server's memory is sampled (`memoryMb`). -/
def memorySampleMs : Nat := 3000

/-- The resident memory (KB) of process `pid` and all its descendants, in a process table `table` as
`ps -ax -o pid=,ppid=,rss=` prints it (one process on each line). The result is 0 when `pid` is not
in the table. -/
def treeRssKb (pid : Nat) (table : String) : Nat := Id.run do
  let rows := (table.splitOn "\n").toArray.filterMap fun l =>
    match (l.splitOn " ").filter (!·.isEmpty) with
    | [p, pp, r] => do return (← p.toNat?, ← pp.toNat?, ← r.toNat?)
    | _ => none
  let mut tree : Array Nat := if rows.any (·.1 == pid) then #[pid] else #[]
  let mut kb := 0
  let mut i := 0
  -- breadth first over the children (a pid is taken once, so a cycle cannot loop)
  for _ in [0:rows.size + 1] do
    if h : i < tree.size then
      let p := tree[i]
      i := i + 1
      for (c, pp, r) in rows do
        if c == p then kb := kb + r
        if pp == p && !tree.contains c then tree := tree.push c
    else break
  return kb

/-- The resident memory (MB) of process `pid` and its descendants (the file workers). Each sample is
one `/bin/ps` over the whole process table, and the tree comes from the parent ids (`treeRssKb`). -/
def sampleRss (pid : Nat) : IO (Option Nat) := do
  let ps : Ideil.Rt.IO.SpawnArgs := { cmd := "/bin/ps", args := #["-ax", "-o", "pid=,ppid=,rss="] }
  let some o ← Ideil.Rt.IO.runUngated ps
      (some 2000)
    | return none
  let kb := treeRssKb pid o.stdout
  return if kb == 0 then none else some (kb / 1024)

/-- `Engine.memoryMb`: the resident memory of the server and its workers. A dedicated task samples
it at most every `memorySampleMs`. In the meantime, the function gives the last sample. -/
def memoryMb (st : State) : IO (Option Nat) := do
  let now ← IO.monoMsNow
  let (mb?, at_) ← st.rss.get
  if at_ == 0 || now ≥ at_ + memorySampleMs then
    st.rss.set (mb?, now)
    if let some c ← st.conn.get then
      let pid := c.child.pid.toNat
      Client.background do
        let s ← try sampleRss pid catch _ => pure none
        st.rss.modify fun (_, t) => (s, t)
  return mb?

/-- The status of the engine: the progress of the current document, with the pid of the server in
the label. It is `busy` when the engine probes a worker that is reported stopped. It is `stopped`
after the worker is found stopped (with its note, one time). -/
def status (st : State) : IO EngineStatus := do
  -- a progress the reader dropped for the rate limit is read here
  if let some b ← st.pendingProgress.swap none then handleBody st b
  let (pid, alive) ← match ← st.conn.get with
    | some c => pure (s!" (pid {c.child.pid})", ← c.alive.get)
    | none => pure ("", false)
  let d? ← currentDoc? st
  -- a stopped document is announced once, when it is the current one: a worker that died twice
  -- on a file whose imports failed (an error on the first line; Lean 4.8's worker exits then) is
  -- said as an alive one is
  if let some d := d? then
    if let .stopped crash := d.stop then
      if !d.stopNoted then
        modifyDoc st d.uri ({ · with stopNoted := true })
        let imports := d.diags.any fun x => x.severity == .error && x.range.start.line == 0
        st.notes.modify (·.push (if crash && !imports then
            Limits.workerCrashLoop st.cfg.toolchain st.cfg.label
          else Limits.workerCrashed st.cfg.toolchain st.cfg.label))
  let note? ← st.notes.modifyGet fun ns => (ns[0]?, ns.extract 1 ns.size)
  -- while the engine probes a stopped worker the document is not checked yet
  let lastError ← st.lastError.get
  -- finished: the live server said the current document's version is processed (a progress
  -- without a range for it, or its answer to the wait for its diagnostics: the only places that
  -- clear `busy` on a running document); never for a server that ended or a stopped document
  let finished := d?.bind fun d =>
    if alive && lastError.isNone && !d.busy && d.stop == .running then some d.version else none
  return { busy := alive && (d?.any fun d => d.busy || d.stop == .probing),
           progressLine := d?.bind (·.progressLine),
           stopped := d?.any fun d => d.stop matches .stopped _,
           lastError, label := s!"{st.cfg.label}{pid}", note?, finished }

/-- The `Engine` over a started state. The modules that make further requests add them to this
record (`Ideil.Engine.External.Nav.extend`, `Ideil.Engine.Beam.extend`). -/
def engineOf (st : State) : Engine := {
  openDoc := openDoc st
  update := fun _ text => updateText st text
  status := status st
  diagnostics := do return ((← currentDoc? st).map (·.diags)).getD #[]
  goalsAt := goalsAt st
  symbols := symbols st
  waitIdle := waitIdle st
  restart := restart st
  shutdown := shutdown st
  closeDoc := closeDoc st
  memoryMb := memoryMb st
}

/-- A state for `cfg` with no server yet. -/
def State.new (cfg : Config) : IO State :=
  return {
    cfg
    conn := ← IO.mkRef none
    client := ← Client.Client.new 0
    docs := ← IO.mkRef {}
    current := ← IO.mkRef none
    nextVersion := ← IO.mkRef 0
    pendingProgress := ← IO.mkRef none
    lastError := ← IO.mkRef none
    recoveredAt := ← IO.mkRef {}
    recoveries := ← IO.mkRef 0
    rss := ← IO.mkRef (none, 0)
    handshake := ← IO.mkRef (false, #[])
    caps := ← IO.mkRef .null
    off := ← IO.mkRef #[]
    notes := ← IO.mkRef #[]
    crashOff := ← IO.mkRef #[]
    crashStrikes := ← IO.mkRef #[]
  }

/-- Starts the server for `cfg` (it waits up to `Config.initTimeoutMs` for the handshake), and
returns its state. `engineOf` makes the engine. -/
def start (cfg : Config) : IO State := do
  let st ← State.new cfg
  spawn st
  return st

/--
The external engine. It starts `lean --server` and does the `initialize` handshake (it waits up to
30 s for it).

* `cwd`: the working directory of the server. The server runs `lake setup-file` when it finds a Lake
  project there. Thus, give the project root (or a directory without a lakefile for standalone
  files).
* `leanCmd`: the `lean` to start. In a Lake project, this is the full path of the toolchain of the
  project (see `Ideil.Project.binDir`). Thus, the server obeys the `lean-toolchain` of the project
  without the default of elan.
* `gate`: asked before each server start (`Config.gate`).
-/
def create (gate : IO (Ideil.Rt.Permit .engine)) (cwd : Option System.FilePath := none)
    (serverArgs : Array String := #[]) (goalTimeoutMs : Nat := 5000) (leanCmd : String := "lean") :
    IO Engine := do
  return engineOf (← start { cwd, serverArgs, goalTimeoutMs, leanCmd, gate })

end Ideil.Engine.External
