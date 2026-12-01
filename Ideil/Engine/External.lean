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

IDEiL's LSP client for Lean's own language server: a `lean --server` child process of the
project's toolchain over stdio, the way VS Code's Lean extension talks to it. The same client
serves both routes `Ideil.Project.createExternal` chooses: Lean's server with lean-beam's plugin
loaded (toolchains 4.36 and newer, `Ideil.Engine.Beam`) and plain `lean --server` (older
toolchains); they differ only in the server's arguments and in the extra requests Beam answers.

* `initialize` (no widgets) + `initialized` on spawn; the server's own requests
  (`client/registerCapability`, `workspace/*/refresh`) are answered with `null`, those that come
  before `initialized` is sent right after it (an older server reads nothing else first).
* Several open documents (`didOpen` / full-text `didChange` / `didClose`): the server keeps a file
  worker per open document, so `openDoc` of a document already open only makes it the current one
  again, and `closeDoc` closes it.
* `textDocument/publishDiagnostics` and `$/lean/fileProgress` are folded into each document's
  state; the engine reports the current document's.
* `textDocument/waitForDiagnostics` implements `waitIdle`; `$/lean/plainGoal` (falling back to
  `$/lean/plainTermGoal`) implements `goalsAt`; `textDocument/documentSymbol` implements `symbols`.

## Requests

Every request goes through `call` (or `callDoc` for one about the current document) and has a
deadline: when it passes the request is cancelled with `$/cancelRequest` and the answer is
`Reply.timeout`. Every write has one too (`Client.Link.watchWrites`): a frame the server has not
taken within `Client.writeDeadlineMs` (it stopped reading its input) kills the server, which is
then reported as exited; the blocked write fails at once, so neither the other writers nor a
restart or the quit wait for it. The server's error answers keep their code (`Reply.error`):
`callDoc` retries once
when the server says the document changed meanwhile (`contentModified`). A dead server answers
nothing: its exit is reported through `status.lastError` and pending requests fail at once;
`restart` respawns it.

## A worker that stops

The server reports a file worker that stopped with one `fatalError` progress for the document,
for two different reasons that the report does not tell apart: the worker itself sends it when
the file's imports could not be built (every version from 4.3 to 4.36; the worker stays alive and
answers requests at once), and Lean's watchdog sends it for every worker that exits with an error,
a kill or a crash included (it then answers the requests pending for that document with
`workerCrashed` or `workerExited`, publishes nothing, and starts a new worker only on the next
`didChange`). So a report makes the document `Stop.probing` and asks the worker whether it is alive
(`probeStopped`: `textDocument/waitForDiagnostics` with a short deadline, `stopProbeMs`): an alive
worker answers, and the document is `Stop.stopped` until its next edit (one note,
`Limits.workerCrashed`; requests answer nothing at once, `waitIdle` returns); a dead one does not,
and the document is sent again as a new version (`sendAgain`), which starts a new worker that checks
it afresh: once per text within `crashLoopMs`, so a file that crashes its worker every time stops
after the second crash with `Limits.workerCrashLoop` (with `Limits.workerCrashed` when the file's
imports failed: Lean 4.8's worker exits after reporting them). A stopped or probing document is
never
reported idle and clean: `status` says `busy` while the engine probes and `stopped` after.

A report for an older version than the one last sent is late and ignored (the newer version has
a worker of its own). The note for a stopped document is handed out when it is the current one
(`status`), so a file that stopped in the background is announced when it is shown. A request made
with `recover := true` that reaches its deadline re-sends its document as well (`resend`), for a
worker that stopped without any report; at most once per `recoverEveryMs`.

The navigation requests of both routes (`Ideil.Engine.External.Nav`) and Beam's own
(`Ideil.Engine.Beam`) are functions over `State` that build their parameters with `docPosParams`
and send them with `callDoc`; their `extend` adds them to the `Engine` record `engineOf` returns.
A method the server answers with `methodNotFound` switches its feature off (`State.off`), with a
one-shot note for the message line (`State.notes`, read by `status`).

## Implementation notes

The server's positions are UTF-16 and refer to the version they were computed for, so each
document keeps the texts of its last eight versions (`DocInfo.texts`) and converts each late
message against its own version's text. Versions on the wire are the engine's own counter
(`State.nextVersion`, increasing over every document), not the editor's, so a document re-sent
for recovery never collides with the editor's next version.

The server sends a `$/lean/fileProgress` notification for every command it elaborates
(thousands a second on a long file of short declarations), so the reader recognises one from its
bytes without parsing the JSON (`fastProgressBytes?`) and drops busy ones that arrive within
`progressEveryMs` of the last one it handled; the newest dropped one is kept and read by
`status`, and the final one (nothing processing) is always read.

The server starts through `Ideil.Rt.IO.spawn` (the crash-port reset of IDEiL's children, tracked
for the app's exit) with the environment `Config.env` adds (Lake's search paths, as `lake serve`
gives them to the server under VS Code); its file workers run `lake setup-file` themselves.
-/

namespace Ideil.Engine.External

open Lean Lean.Lsp Lean.JsonRpc
open Ideil.Rt.IO (Fd)

/-- How the server is started and how long its requests may take. -/
structure Config where
  /-- The `lean` executable (for a Lake project its toolchain's, by full path). -/
  leanCmd : String := "lean"
  /-- Arguments after `--server` (Beam's plugin, `Ideil.Engine.Beam.serverArgs`). -/
  serverArgs : Array String := #[]
  /-- The server's working directory (the project root). -/
  cwd : Option System.FilePath := none
  /-- Environment variables set (or, with `none`, unset) for the server. -/
  env : Array (String × Option String) := #[]
  /-- How long a goal, outline or position request waits (ms). -/
  goalTimeoutMs : Nat := 5000
  /-- How long the `initialize` handshake waits (ms). -/
  initTimeoutMs : Nat := 30000
  /-- The name in the status label and the exit report (`lean --server`, `lean --server + beam`). -/
  label : String := "lean --server"
  /-- The project's toolchain as the status bar tags it (`v4.8.0`), for the messages about what
  its server does not answer; empty for IDEiL's own. -/
  toolchain : String := ""
  /-- Asked before every server start, the first and every restart, after the old server was
  killed: the proof that workspace trust allows an engine for the folder now
  (`Ideil.Rt.Permit.ask .engine`); it throws when it does not, and no server starts without the
  permit it gives. -/
  gate : IO (Ideil.Rt.Permit .engine)
  /-- How long (ms) one frame may wait for the server to take it before the server is stopped
  (`Client.Link.watchWrites`). -/
  writeDeadlineMs : Nat := Client.writeDeadlineMs

/-- The connection to one server: its `Client.Link` (generation, liveness, exit code), the child
and the parent's end of its stdin. -/
structure Conn extends Client.Link where
  /-- The server process. -/
  child : Ideil.Rt.IO.Child
  /-- The server's stdin, where frames are written (under the client's write lock). -/
  stdin : Fd

/-- What the server's report of a stopped file worker (a `fatalError` progress) came to for a
document (module docstring, "A worker that stops"). -/
inductive Stop where
  /-- The worker runs, or a new one checks the version last sent. -/
  | running
  /-- The server reported the worker stopped; the engine asks whether it is alive
  (`probeStopped`). -/
  | probing
  /-- The worker stopped for this text, until the next edit: alive with imports that do not
  build (`crash` false), or crashed again after it was sent again (`crash` true). -/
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
  /-- The same text as a string, with `\r\n` normalised to `\n` (what is sent). -/
  raw : String
  /-- Texts of recent versions, to convert UTF-16 positions of late messages. -/
  texts : Array (Nat × FileMap) := #[]
  /-- Merged raw diagnostics and the version they belong to. -/
  diagParams : Option (Nat × PublishDiagnosticsParams) := none
  /-- `diagParams` converted and sorted (`Engine.diagnostics`). -/
  diags : Array Diagnostic := #[]
  /-- Set by `didOpen` / `didChange`; cleared by an idle or fatal progress, `waitIdle` and the
  server's exit. -/
  busy : Bool := true
  /-- The line being elaborated, from the latest progress. -/
  progressLine : Option Nat := none
  /-- Whether the server reported this document's worker stopped, and what came of it (`Stop`);
  `running` again when a new version is sent. -/
  stop : Stop := .running
  /-- The note of a `stopped` document was handed out (`status`). -/
  stopNoted : Bool := false
  /-- When this text was last sent again after its worker crashed (`probeStopped`); `none` since
  the last edit. A crash within `crashLoopMs` of it stops the document. -/
  crashResentAt : Option Nat := none
  deriving Inhabited

/-- Whether the document's worker is reported stopped (probed or found stopped): requests about
it answer nothing at once. -/
def DocInfo.crashed (d : DocInfo) : Bool := d.stop != .running

/-- `d` with the text of `version` remembered, keeping the last eight. -/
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
  /-- No answer by the deadline; the request was cancelled. -/
  | timeout
  /-- The request could not be answered: the server is gone, or there is no document. -/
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

/-- Lean's codes for the answer to a request whose file worker exited while it was pending
(`workerExited`, the worker's exit code 1) or crashed (`workerCrashed`, any other): Lean's
watchdog answers every request pending for that document with one of them. -/
def workerGoneCodes : Array Int := #[-32901, -32902]

/-- The engine's state, shared by the UI thread, the reader and the stderr task. -/
structure State where
  /-- How the server is started. -/
  cfg : Config
  /-- The current server; `none` before the first spawn and after a kill. -/
  conn : IO.Ref (Option Conn)
  /-- Ids (from 0), pending requests, the write lock, generations and the stderr tail. -/
  client : Client.Client RequestID Answer
  /-- The open documents by URI. -/
  docs : IO.Ref (Std.HashMap String DocInfo)
  /-- The URI of the current document (`openDoc`); `none` before the first. -/
  current : IO.Ref (Option String)
  /-- The next version sent for any document. -/
  nextVersion : IO.Ref Nat
  /-- The newest busy `fileProgress` body the reader dropped unread (rate limit); `status` reads
  it, so the last progress before a quiet spell is not lost. A `fatalError` is never dropped. -/
  pendingProgress : IO.Ref (Option ByteArray)
  /-- The last engine-level failure (exit report, crashed file worker, write or parse error). -/
  lastError : IO.Ref (Option String)
  /-- When a document was last re-sent after a request timed out (`resend`), by URI. -/
  recoveredAt : IO.Ref (Std.HashMap String Nat)
  /-- How many documents were re-sent after a timeout (for the status line and the tests). -/
  recoveries : IO.Ref Nat
  /-- The server's and its workers' resident memory in MB, and when it was sampled. -/
  rss : IO.Ref (Option Nat × Nat)
  /-- Whether `initialized` was sent to the current server, and the server's requests that came
  before it (answered right after it: older servers read `initialized` before anything else). -/
  handshake : IO.Ref (Bool × Array RequestID)
  /-- The server's capabilities from its `initialize` answer (`Json.null` before it); the
  semantic tokens' legend is read from them. -/
  caps : IO.Ref Json
  /-- The methods the server answered with "method not found": the features they serve are off
  (`Ideil.Engine.External.Nav`), and are not asked again. -/
  off : IO.Ref (Array String)
  /-- One-shot notes for the message line (a feature switched off), handed out one at a time by
  `status`. -/
  notes : IO.Ref (Array String)
  /-- The (document URI, method) pairs whose request crashed the document's worker twice for the
  same text: the feature is off for that document until it is edited, closed or the engine
  restarts (`Ideil.Engine.External.Nav`). -/
  crashOff : IO.Ref (Array (String × String))
  /-- The (document URI, method) pairs whose request was pending when the document's worker
  crashed once for its current text (the first strike; the second switches it off). -/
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

/-- Sends a request, returns its id and the promise its answer resolves. A request to a dead
server is refused at once (the reader has already reported the exit). -/
def request {α : Type} [ToJson α] (st : State) (method : String) (params : α) :
    IO (RequestID × IO.Promise (Except String Answer)) := do
  let alive ← match ← st.conn.get with
    | some c => c.alive.get
    | none => pure false
  st.client.request (fun n => .num n) (fun id => send st (Request.mk id method params))
    (refuse? := if alive then none else some s!"{st.cfg.label} is not running")

/-- Awaits an answer for at most `timeoutMs`; on timeout the request is cancelled with
`$/cancelRequest`. -/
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

/-- Sends the document `uri` again as a new version with the text it holds, as `f` leaves its
record (it is `running` and busy again, its stop note cleared): the server then starts a new file
worker for it when its worker is gone. The text is taken in the same step that records the new
version, so an edit that came meanwhile is what is sent; nothing when `uri` is not open. -/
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

/-- Sends the document `uri` again (`sendAgain`) after a request about it reached its deadline:
the server then starts a new file worker for it when its worker is gone without a report. At most
once per `recoverEveryMs` per document, and never for a document reported stopped (that report has
its own rule, `probeStopped`). -/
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

/-- `{textDocument: {uri, version}, position}` for `pos` in document `d` (Beam's requests, which
need the exact current version). -/
def docVersionPosParams (d : DocInfo) (pos : Pos) : Json :=
  json% {textDocument: {uri: $(d.uri), version: $(d.version)}, position: $(pos.toLsp d.text)}

/-- `d` with a `publishDiagnostics` folded in: a stale version is dropped, those of the same
version merged (the server publishes incrementally); the result is converted against its own
version's text. -/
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

/-- How long (ms) the engine waits for a worker reported stopped to answer (`probeStopped`): an
alive worker (imports that do not build) answers at once, a dead one never. -/
def stopProbeMs : Nat := 2000

/-- A crash of a document's worker within this many ms of the last time the same text was sent
again after a crash (`DocInfo.crashResentAt`) stops the document instead: the text crashes its
worker every time. -/
def crashLoopMs : Nat := 60000

/-- After the server reported the worker of document `uri` stopped at version `v`: asks the worker
(`textDocument/waitForDiagnostics`, deadline `stopProbeMs`). An answer that is not the watchdog's
`workerGoneCodes` means it is alive (its imports do not build): the document is `stopped` until
its next edit. No answer means it is gone: the document is sent again (`sendAgain`), once per text
within `crashLoopMs`; a second crash in that time stops it (`stopped true`). Nothing when the
document was edited, re-sent or closed meanwhile. -/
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

/-- The server says the worker of document `uri` stopped at version `v` (a `fatalError` progress,
or a request about it answered with `workerGoneCodes`): a running document at that version becomes
`probing` (`probeStopped`, on a task of its own); a report for an older version is late and
dropped. -/
def reportStopped (st : State) (uri : String) (v : Nat) : IO Unit := do
  let fresh ← st.docs.modifyGet fun m => match m[uri]? with
    | some d =>
      if d.stop != .running || v < d.version then (false, m)
      else (true, m.insert uri { d with busy := false, progressLine := none, stop := .probing })
    | none => (false, m)
  if fresh then Client.background (probeStopped st uri v)

/-- The text of a request's failure when the current document's worker is reported stopped. -/
def stoppedReason : String := "the worker for this file stopped"

/-- A request about the current document: `params` builds its parameters from the document (its
URI, version and text), sent with a deadline of `timeoutMs`. A `contentModified` answer (the
document changed meanwhile) is retried once with the parameters of the document as it is then;
the answer comes with the record of the document it was asked for (positions in it refer to that
version's text). With `recover`, a timeout re-sends the document (`resend`). `failed` without a
document, and at once (`stoppedReason`) while the document's worker is reported stopped
(`DocInfo.crashed`: the server answers nothing for it); an answer saying the worker died
(`workerGoneCodes`) reports it stopped (`reportStopped`). -/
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

/-- Document `d` after a progress notice of version `version?` (`none`: the document's own) whose
first processed line is `first?`: busy while a line is processed, unchanged for a notice of
another version than the one `d` holds. -/
def progressOf (version? : Option Nat) (first? : Option Nat) (d : DocInfo) : DocInfo :=
  if version?.getD d.version != d.version then d
  else { d with busy := first?.isSome, progressLine := first? }

/-- A `$/lean/fileProgress` notification by the fields IDEiL reads: the document, its version,
whether a range has kind `fatalError`, and the first range's start line (`none`: nothing is being
processed). A `fatalError` for the version last sent makes a running document `probing`
(`probeStopped`, on a task of its own); one for an older version is late and dropped. The version
is compared inside the one update of the document (`progressOf`): a notice of an older version
that arrives while `updateText` hands over a newer one leaves the newer one's `busy` as it is. -/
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

`$/lean/fileProgress` comes for every command the server elaborates; a full JSON parse of each
would take most of the reader thread's time on a big file. The reader takes each message's body
as bytes and reads these few fields straight from them (byte search, the first range only);
anything it cannot read (and every other message) goes through `Json.parse`. -/

/-- The index just after the first `pat` in `b` at or after `i`. -/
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

/-- Handles one parsed message: an answer resolves its request; diagnostics and progress are
folded into the state; a request from the server (`client/registerCapability`,
`workspace/inlayHint/refresh`, `workspace/semanticTokens/refresh`, …) is answered with `null`. -/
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

/-- Whether `b` is a `$/lean/fileProgress` notification that still lists ranges being processed
(a prefix test, no search). -/
def busyProgress (b : ByteArray) : Bool := Id.run do
  let n := progressPrefix.size
  if b.size ≤ n then return false
  for i in [0:n] do
    if b[i]! != progressPrefix[i]! then return false
  return b[n]! != 93  -- not `]`

/-- Whether a busy `fileProgress` body (`busyProgress`) lists a range of kind `fatalError` (a
stopped worker: never dropped by the rate limit). -/
def fatalProgress (b : ByteArray) : Bool :=
  (findAfter b "\"kind\":2".toUTF8 progressPrefix.size).isSome

/-- A busy `fileProgress` less than this many ms after the last one handled is
dropped unread (the worker sends one per command, thousands a second on a big file of short
declarations): only the newest progress is shown, and the last one (nothing processing, so not
`busyProgress`) and a stopped worker's (`fatalProgress`) are always read. -/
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

/-- How long the reader waits, once the server's output ended, for its exit code before
reporting the exit (ms). -/
def exitReportMs : Nat := 500

/-- The server's stdout, one LSP message at a time (bodies as bytes, busy progress rate-limited by
`progressEveryMs`; the fold's state is when the last busy progress was handled), until it ends;
then the exit report. -/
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

/-- Why a server that stopped reading its input was stopped (`Client.Link.watchWrites`). -/
def stoppedReadingNote (label : String) (ms : Nat) : String :=
  s!"{label} stopped reading its input (a message waited {ms} ms), so it was stopped"

/-- Spawns the server (through `Ideil.Rt.Permit.spawn`, with the permit `Config.gate` gives) and
performs the `initialize` handshake. -/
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

/-- A new version of the current document with `text` (`didChange`, full text); a document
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

/-- `Engine.openDoc`: makes `path` the current document. A document the server already has open
stays elaborated (a `didChange` only when `text` differs from what it holds); another is opened
(`didOpen`). The documents opened before stay open until `closeDoc`. -/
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

/-- `Engine.closeDoc`: closes `path` on the server (its file worker ends); nothing when it is not
open. The current document stays the current one until another is opened. -/
def closeDoc (st : State) (path : System.FilePath) : IO Unit := do
  let uri ← pathToUri path
  let some _ ← st.docs.modifyGet (fun m => (m[uri]?, m.erase uri)) | return
  st.recoveredAt.modify (·.erase uri)
  forgetCrashes st uri
  if (← st.current.get) == some uri then st.current.set none
  notify st "textDocument/didClose"
    ({ textDocument := { uri } } : DidCloseTextDocumentParams)

/-- `Engine.goalsAt`: `$/lean/plainGoal`, else `$/lean/plainTermGoal` (a term goal); each waits
up to the goal timeout, and a timeout re-sends the document (`callDoc`'s `recover`). `none` at once
while the document's worker is reported stopped (`callDoc`). -/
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

/-- The engine's symbol kind for an LSP one, as `Embedded.flattenSymbols` maps it: Lean reports
namespaces and sections as `namespace` (an anonymous section is named `<section>`), every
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

/-- A flat `SymbolInformation[]`: sorted by position, the depth is the number of earlier symbols
whose range contains the symbol's (the selection is the whole range: there is none). -/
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

/-- The outline from a `textDocument/documentSymbol` answer: `DocumentSymbol[]` (what Lean's
server sends) or `SymbolInformation[]` (entries with a `location`); anything else is empty. -/
def symbolsOfJson (text : FileMap) (j : Json) : Array Symbol :=
  match j.getArr? with
  | .error _ => #[]
  | .ok arr =>
    if arr.any fun x => (x.getObjVal? "location").isOk then flatSymbols text arr
    else hierarchicalSymbols text 0 arr #[]

/-- `textDocument/documentSymbol`. Lean's server answers once the whole file is elaborated (its
handler waits for every command), so the bridge asks only while the server is idle. -/
def symbols (st : State) : IO (Array Symbol) := do
  let (r, d?) ← callDocWith st "textDocument/documentSymbol"
    (fun d => json% {textDocument: {uri: $(d.uri)}}) st.cfg.goalTimeoutMs
  let (some j, some d) := (r.result?, d?) | return #[]
  return symbolsOfJson d.text j

/-- `Engine.waitIdle`: `textDocument/waitForDiagnostics` (`{uri, version}`) for the current
version, for at most `timeoutMs`; on its answer the document is idle unless a newer version was
sent meanwhile. True when the server answered in time, and when the document's worker is
`stopped` (the server answers nothing more about it, and its diagnostics are final); while the
engine probes a stopped worker it waits for the outcome (`probeStopped`), and after a crash it
waits for the version sent again. -/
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

/-- The orderly LSP shutdown (`Client.stop`): `shutdown`, `exit`, then the kill; the kill alone
while a frame is being written (the server may have stopped reading, and the quit never waits for
the write lock). -/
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

/-- `Engine.restart`: a new server; the current document is opened in it again (the others are
forgotten: the editor re-opens a document when it is shown). -/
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

/-- The resident memory (KB) of process `pid` and all its descendants in a process table `table`
as `ps -ax -o pid=,ppid=,rss=` prints it (one process per line); 0 when `pid` is not in it. -/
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

/-- The resident memory (MB) of process `pid` and its descendants (the file workers): one
`/bin/ps` over the whole process table per sample, its tree taken from the parent ids
(`treeRssKb`). -/
def sampleRss (pid : Nat) : IO (Option Nat) := do
  let ps : Ideil.Rt.IO.SpawnArgs := { cmd := "/bin/ps", args := #["-ax", "-o", "pid=,ppid=,rss="] }
  let some o ← Ideil.Rt.IO.runUngated ps
      (some 2000)
    | return none
  let kb := treeRssKb pid o.stdout
  return if kb == 0 then none else some (kb / 1024)

/-- `Engine.memoryMb`: the server's and its workers' resident memory, sampled on a dedicated
task at most every `memorySampleMs`; the last sample meanwhile. -/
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

/-- The engine's status: the current document's progress, the server's pid in the label; `busy`
while the engine probes a worker reported stopped, `stopped` once it is (with its note, once). -/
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

/-- The `Engine` over a started state. Further requests are added to this record by the modules
that implement them (`Ideil.Engine.External.Nav.extend`, `Ideil.Engine.Beam.extend`). -/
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

/-- Starts the server for `cfg` (waiting up to `Config.initTimeoutMs` for the handshake) and
returns its state; `engineOf` makes the engine. -/
def start (cfg : Config) : IO State := do
  let st ← State.new cfg
  spawn st
  return st

/--
The external engine: spawns `lean --server` and performs the `initialize` handshake (waiting up
to 30 s for it). `cwd`: working directory of the server. The server runs `lake setup-file` when
it finds a Lake project there, so pass the project root (or a directory without
a lakefile for standalone files). `leanCmd`: the `lean` to spawn; inside a
Lake project the full path of the project's toolchain (see
`Ideil.Project.binDir`), so its `lean-toolchain` is honoured without elan's
default. `gate`: asked before every server start (`Config.gate`).
-/
def create (gate : IO (Ideil.Rt.Permit .engine)) (cwd : Option System.FilePath := none)
    (serverArgs : Array String := #[]) (goalTimeoutMs : Nat := 5000) (leanCmd : String := "lean") :
    IO Engine := do
  return engineOf (← start { cwd, serverArgs, goalTimeoutMs, leanCmd, gate })

end Ideil.Engine.External
