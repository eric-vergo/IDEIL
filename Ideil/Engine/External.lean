import Lean.Data.Lsp
import Std.Sync.Mutex
import Ideil.Engine.Types

/-!
# External engine

Drives a `lean --server` child process over stdio LSP, following the pattern of
`Lean.Lsp.Ipc` but with a background reader task so the UI thread never blocks
on the pipe:

* `initialize` (no widgets) + `initialized` on spawn,
* `textDocument/didOpen` / full-text `textDocument/didChange`,
* `textDocument/publishDiagnostics` and `$/lean/fileProgress` are folded into refs,
* `textDocument/waitForDiagnostics` implements `waitIdle`,
* `$/lean/plainGoal` (falling back to `$/lean/plainTermGoal`) implements `goalsAt`,
* `textDocument/documentSymbol` implements `symbols` (WP5-O1).

A dead child is reported through `status.lastError`; `restart` respawns it.
-/

namespace Ideil.Engine.External

open Lean Lean.Lsp Lean.JsonRpc

def stdioCfg : IO.Process.StdioConfig where
  stdin := .piped
  stdout := .piped
  stderr := .piped

structure Conn where
  /-- Increases with every spawn; messages of an old child are ignored. -/
  gen : Nat
  child : IO.Process.Child stdioCfg
  stdin : IO.FS.Stream
  alive : IO.Ref Bool
  /-- Set by the single waiter task; nobody else calls `wait`/`tryWait`. -/
  exitCode : IO.Ref (Option UInt32)

structure DocInfo where
  path : System.FilePath
  uri : DocumentUri
  version : Nat
  text : FileMap
  raw : String

structure State where
  conn : IO.Ref (Option Conn)
  genCounter : IO.Ref Nat
  nextId : IO.Ref Nat
  pending : IO.Ref (Std.HashMap RequestID (IO.Promise (Except String Json)))
  writeLock : Std.Mutex Unit
  doc : IO.Ref (Option DocInfo)
  /-- Texts of recent versions, to convert UTF-16 positions of late messages. -/
  texts : IO.Ref (Array (Nat × FileMap))
  /-- Merged raw diagnostics and the version they belong to. -/
  diagParams : IO.Ref (Option (Nat × PublishDiagnosticsParams))
  diags : IO.Ref (Array Diagnostic)
  busy : IO.Ref Bool
  progressLine : IO.Ref (Option Nat)
  /-- A3 (QA8-318): the newest busy `fileProgress` body the reader dropped unread (rate limit);
  `status` reads it, so the last progress before a quiet spell (a `fatalError`, too) is not lost. -/
  pendingProgress : IO.Ref (Option ByteArray)
  lastError : IO.Ref (Option String)
  stderrTail : IO.Ref (Array String)
  goalTimeoutMs : Nat
  cwd : Option System.FilePath
  serverArgs : Array String
  /-- The `lean` executable (WP-05: a Lake project's toolchain, by full path). -/
  leanCmd : String := "lean"

def send (st : State) (msg : JsonRpc.Message) : IO Unit := do
  let some c ← st.conn.get | return
  unless ← c.alive.get do return
  try
    st.writeLock.atomically (m := IO) do c.stdin.writeLspMessage msg
  catch e =>
    c.alive.set false
    st.lastError.set (some s!"write to lean --server failed: {e}")

def notify {α : Type} [ToJson α] (st : State) (method : String) (params : α) : IO Unit :=
  send st (Notification.mk method params)

/-- Sends a request, returns its id and the promise its response resolves. -/
def request {α : Type} [ToJson α] (st : State) (method : String) (params : α) :
    IO (RequestID × IO.Promise (Except String Json)) := do
  let n ← st.nextId.modifyGet fun n => (n, n + 1)
  let id : RequestID := .num n
  let p ← IO.Promise.new
  st.pending.modify (·.insert id p)
  send st (Request.mk id method params)
  return (id, p)

/-- Awaits a response; `none` on timeout (the request is then cancelled). -/
def await (st : State) (id : RequestID) (p : IO.Promise (Except String Json))
    (timeoutMs : Nat) : IO (Option (Except String Json)) := do
  match ← waitTimeout p.result? timeoutMs with
  | some (some r) => return some r
  | some none => return some (.error "request dropped")
  | none =>
    st.pending.modify (·.erase id)
    notify st "$/cancelRequest" (CancelParams.mk id)
    return none

def failPending (st : State) (why : String) : IO Unit := do
  let ps ← st.pending.modifyGet fun m => (m, {})
  for (_, p) in ps do p.resolve (.error why)

def textForVersion (st : State) (v : Nat) : IO (Option FileMap) := do
  return (← st.texts.get).findSome? fun (v', t) => if v == v' then some t else none

def handleDiagnostics (st : State) (p : PublishDiagnosticsParams) : IO Unit := do
  let some d ← st.doc.get | return
  if p.uri != d.uri then return
  let v := p.version?.map Int.toNat |>.getD d.version
  let prev ← st.diagParams.get
  let merged ← match prev with
    | some (pv, pp) =>
      if v < pv then return  -- stale
      else if v == pv then pure (Ipc.mergePublishDiagnosticsParams (some pp) p)
      else pure (Ipc.mergePublishDiagnosticsParams none p)
    | none => pure (Ipc.mergePublishDiagnosticsParams none p)
  st.diagParams.set (some (v, merged))
  let some text ← textForVersion st v | return
  st.diags.set <| sortDiagnostics <| merged.diagnostics.filterMap (Diagnostic.ofLsp? text)

def workerCrashedMsg : String :=
  "Lean worker crashed (likely a stack overflow or a bug)"

/-- A `$/lean/fileProgress` notification by the fields IDEiL reads: the document, its version,
whether a range has kind `fatalError`, and the first range's start line (`none`: nothing is being
processed). -/
def handleProgressOf (st : State) (uri : String) (version? : Option Nat) (fatal : Bool)
    (first? : Option Nat) : IO Unit := do
  let some d ← st.doc.get | return
  if uri != d.uri then return
  -- The watchdog reports a crashed `lean --worker` as one `fatalError` range
  -- (and restarts the worker only on the next `didChange`). Surface it as an
  -- error instead of "busy" forever (QA1-05, WP-08); any version.
  if fatal then
    st.lastError.set (some workerCrashedMsg)
    st.busy.set false
    st.progressLine.set none
    return
  if version?.getD d.version != d.version then return
  -- normal progress after a crash: the respawned worker is running again
  if (← st.lastError.get) == some workerCrashedMsg then st.lastError.set none
  st.busy.set first?.isSome
  st.progressLine.set first?

def handleProgress (st : State) (p : LeanFileProgressParams) : IO Unit :=
  handleProgressOf st p.textDocument.uri p.textDocument.version?
    (p.processing.any (·.kind == .fatalError)) (p.processing[0]?.map (·.range.start.line))

/-! A3 (QA8-318): `$/lean/fileProgress` comes for every command the worker elaborates; reading it
with a full JSON parse was most of the reader thread's time on a big file. The reader takes each
message's body as bytes and reads these few fields straight from them (byte search, the first
range only); anything it cannot read (and every other message) goes through `Json.parse`. -/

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

/-- One LSP message's body (`none` at the end of the stream). -/
partial def readBody (h : IO.FS.Stream) : IO (Option ByteArray) := do
  let mut len : Option Nat := none
  repeat
    let line ← h.getLine
    if line.isEmpty then return none
    let t := line.trimAscii.toString
    if t.isEmpty then break
    if t.startsWith "Content-Length:" then len := (t.drop 15).trimAscii.toString.toNat?
  let some n := len | throw (IO.userError "LSP header without Content-Length")
  let mut b := ByteArray.empty
  while b.size < n do
    let chunk ← h.read (n - b.size).toUSize
    if chunk.isEmpty then return none
    b := b ++ chunk
  return some b

def handleMessage (st : State) (msg : JsonRpc.Message) : IO Unit := do
  match msg with
  | .response id result =>
    if let some p := (← st.pending.modifyGet fun m => (m[id]?, m.erase id)) then
      p.resolve (.ok result)
  | .responseError id _ message _ =>
    if let some p := (← st.pending.modifyGet fun m => (m[id]?, m.erase id)) then
      p.resolve (.error message)
  | .notification "textDocument/publishDiagnostics" (some params) =>
    if let .ok p := fromJson? (α := PublishDiagnosticsParams) (toJson params) then
      handleDiagnostics st p
  | .notification "$/lean/fileProgress" (some params) =>
    if let .ok p := fromJson? (α := LeanFileProgressParams) (toJson params) then
      handleProgress st p
  | .request id _ _ =>
    -- server-to-client requests (e.g. refresh): acknowledge with `null`
    send st (.response id .null)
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

/-- A3 (QA8-318): a busy `fileProgress` less than this many ms after the last one handled is
dropped unread (the worker sends one per command, thousands a second on a big file of short
declarations): only the newest progress is shown, and the last one (nothing processing, so not
`busyProgress`) is always read. -/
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

partial def readerLoop (st : State) (c : Conn) (stdout : IO.FS.Stream) (lastProgMs : Nat := 0) :
    IO Unit := do
  let body? ← try readBody stdout catch _ => pure none
  let current := (← st.conn.get).map (·.gen) == some c.gen
  match body? with
  | some body =>
    let now ← IO.monoMsNow
    let busyP := busyProgress body
    if busyP && now < lastProgMs + progressEveryMs then
      if current then st.pendingProgress.set (some body)
      readerLoop st c stdout lastProgMs
    else
    if current then
      if busyP || (fastProgressBytes? body).isSome then st.pendingProgress.set none
      handleBody st body
    readerLoop st c stdout (if busyP then now else lastProgMs)
  | none =>
    c.alive.set false
    if current then
      let deadline := (← IO.monoMsNow) + 500
      while (← c.exitCode.get).isNone && (← IO.monoMsNow) < deadline do IO.sleep 10
      let code := match ← c.exitCode.get with
        | some code => s!" (exit code {code})"
        | none => ""
      let tail := "\n".intercalate (← st.stderrTail.get).toList
      st.lastError.set (some s!"lean --server exited{code}{if tail.isEmpty then "" else ": " ++ tail}")
      st.busy.set false
      failPending st "lean --server exited"

partial def stderrLoop (st : State) (h : IO.FS.Handle) : IO Unit := do
  let line ← try h.getLine catch _ => pure ""
  if line.isEmpty then return
  st.stderrTail.modify fun a => (if a.size ≥ 20 then a.eraseIdxIfInBounds 0 else a).push line.trimAsciiEnd.copy
  stderrLoop st h

def kill (st : State) : IO Unit := do
  let some c ← st.conn.get | return
  st.conn.set none
  c.alive.set false
  if (← c.exitCode.get).isNone then
    try c.child.kill catch _ => pure ()
  failPending st "lean --server restarted"

/-- Spawns the server and performs the `initialize` handshake. -/
def spawn (st : State) : IO Unit := do
  kill st
  let gen ← st.genCounter.modifyGet fun g => (g + 1, g + 1)
  let child ← IO.Process.spawn {
    toStdioConfig := stdioCfg
    cmd := st.leanCmd
    args := #["--server"] ++ st.serverArgs
    cwd := st.cwd
  }
  let stdout := IO.FS.Stream.ofHandle child.stdout
  let c : Conn := { gen, child, stdin := IO.FS.Stream.ofHandle child.stdin,
                    alive := ← IO.mkRef true, exitCode := ← IO.mkRef none }
  st.conn.set (some c)
  let _ ← IO.asTask (prio := .dedicated) do
    let code ← try child.wait catch _ => pure 255
    c.exitCode.set (some code)
  st.stderrTail.set #[]
  let _ ← IO.asTask (prio := .dedicated) (readerLoop st c stdout)
  let _ ← IO.asTask (prio := .dedicated) (stderrLoop st child.stderr)
  let params : InitializeParams := {
    processId? := none
    initializationOptions? := some { hasWidgets? := some false, logCfg? := none }
    capabilities := {}
  }
  let (id, p) ← request st "initialize" params
  match ← await st id p 30000 with
  | some (.ok _) => notify st "initialized" InitializedParams.mk
  | some (.error e) => st.lastError.set (some s!"initialize failed: {(← st.lastError.get).getD e}")
  | none => st.lastError.set (some "initialize timed out")

def rememberText (st : State) (version : Nat) (text : FileMap) : IO Unit :=
  st.texts.modify fun a => (if a.size ≥ 8 then a.eraseIdxIfInBounds 0 else a).push (version, text)

def sendOpen (st : State) : IO Unit := do
  let some d ← st.doc.get | return
  st.busy.set true
  notify st "textDocument/didOpen"
    ({ textDocument := { uri := d.uri, languageId := "lean", version := d.version, text := d.raw } }
      : DidOpenTextDocumentParams)

def goalsAt (st : State) (pos : Pos) : IO (Option Goals) := do
  let some d ← st.doc.get | return none
  let td : TextDocumentIdentifier := { uri := d.uri }
  let position := pos.toLsp d.text
  let (id, p) ← request st "$/lean/plainGoal" ({ textDocument := td, position } : PlainGoalParams)
  let some (.ok j) ← await st id p st.goalTimeoutMs | return none
  if let .ok (g : PlainGoal) := fromJson? j then
    return some { goals := g.goals }
  let (id, p) ← request st "$/lean/plainTermGoal" ({ textDocument := td, position } : PlainTermGoalParams)
  let some (.ok j) ← await st id p st.goalTimeoutMs | return none
  if let .ok (g : PlainTermGoal) := fromJson? j then
    return some { goals := #[g.goal], isTermGoal := true }
  return none

-- WP5-O1 begin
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
  let some d ← st.doc.get | return #[]
  let (id, p) ← request st "textDocument/documentSymbol"
    ({ textDocument := { uri := d.uri } } : DocumentSymbolParams)
  let some (.ok j) ← await st id p st.goalTimeoutMs | return #[]
  return symbolsOfJson d.text j
-- WP5-O1 end

def waitIdle (st : State) (timeoutMs : Nat) : IO Bool := do
  let some d ← st.doc.get | return true
  let (id, p) ← request st "textDocument/waitForDiagnostics"
    ({ uri := d.uri, version := d.version } : WaitForDiagnosticsParams)
  match ← await st id p timeoutMs with
  | some (.ok _) =>
    if (← st.doc.get).map (·.version) == some d.version then st.busy.set false
    return true
  | _ => return false

def shutdown (st : State) : IO Unit := do
  let some c ← st.conn.get | return
  if ← c.alive.get then
    let (id, p) ← request st "shutdown" Json.null
    let _ ← await st id p 2000
    notify st "exit" Json.null
    -- detach first so the reader does not report the expected EOF as a crash
    st.conn.set (some { c with gen := 0 })
    let deadline := (← IO.monoMsNow) + 2000
    while (← c.exitCode.get).isNone && (← IO.monoMsNow) < deadline do
      IO.sleep 10
  kill st

/--
`cwd`: working directory of the server. The server runs `lake setup-file` when
it finds a Lake project there, so pass the project root (or a directory without
a lakefile for standalone files). `leanCmd`: the `lean` to spawn; inside a
Lake project the full path of the project's toolchain (see
`Ideil.Project.binDir`), so its `lean-toolchain` is honoured without elan's
default.
-/
def create (cwd : Option System.FilePath := none) (serverArgs : Array String := #[])
    (goalTimeoutMs : Nat := 5000) (leanCmd : String := "lean") : IO Engine := do
  let st : State := {
    conn := ← IO.mkRef none
    genCounter := ← IO.mkRef 0
    nextId := ← IO.mkRef 0
    pending := ← IO.mkRef {}
    writeLock := ← Std.Mutex.new ()
    doc := ← IO.mkRef none
    texts := ← IO.mkRef #[]
    diagParams := ← IO.mkRef none
    diags := ← IO.mkRef #[]
    busy := ← IO.mkRef false
    progressLine := ← IO.mkRef none
    pendingProgress := ← IO.mkRef none
    lastError := ← IO.mkRef none
    stderrTail := ← IO.mkRef #[]
    goalTimeoutMs, cwd, serverArgs, leanCmd
  }
  spawn st
  return {
    openDoc := fun path text => do
      let raw := text.crlfToLf
      let fm := raw.toFileMap
      if let some old ← st.doc.get then
        notify st "textDocument/didClose" ({ textDocument := { uri := old.uri } } : DidCloseTextDocumentParams)
      st.doc.set (some { path, uri := ← pathToUri path, version := 0, text := fm, raw })
      st.texts.set #[]
      rememberText st 0 fm
      st.diagParams.set none
      st.diags.set #[]
      sendOpen st
    update := fun version text => do
      let some d ← st.doc.get | throw <| .userError "Engine.update before openDoc"
      let raw := text.crlfToLf
      let fm := raw.toFileMap
      st.doc.set (some { d with version, text := fm, raw })
      rememberText st version fm
      st.busy.set true
      notify st "textDocument/didChange"
        ({ textDocument := { uri := d.uri, version? := some version },
           contentChanges := #[.fullChange raw] } : DidChangeTextDocumentParams)
    status := do
      -- A3 (QA8-318): a progress the reader dropped for the rate limit, read now
      if let some b ← st.pendingProgress.swap none then handleBody st b
      let pid ← match ← st.conn.get with
        | some c => pure s!" (pid {c.child.pid})"
        | none => pure ""
      let alive ← match ← st.conn.get with
        | some c => c.alive.get
        | none => pure false
      return { busy := alive && (← st.busy.get), progressLine := ← st.progressLine.get,
               lastError := ← st.lastError.get, label := s!"lean --server{pid}" }
    diagnostics := st.diags.get
    goalsAt := goalsAt st
    symbols := symbols st  -- WP5-O1
    waitIdle := waitIdle st
    restart := do
      st.lastError.set none
      spawn st
      st.diagParams.set none
      st.diags.set #[]
      sendOpen st
    shutdown := shutdown st
  }

end Ideil.Engine.External
