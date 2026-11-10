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

def handleProgress (st : State) (p : LeanFileProgressParams) : IO Unit := do
  let some d ← st.doc.get | return
  if p.textDocument.uri != d.uri then return
  -- The watchdog reports a crashed `lean --worker` as one `fatalError` range
  -- (and restarts the worker only on the next `didChange`). Surface it as an
  -- error instead of "busy" forever (QA1-05, WP-08); any version.
  if p.processing.any (·.kind == .fatalError) then
    st.lastError.set (some workerCrashedMsg)
    st.busy.set false
    st.progressLine.set none
    return
  if p.textDocument.version?.getD d.version != d.version then return
  -- normal progress after a crash: the respawned worker is running again
  if (← st.lastError.get) == some workerCrashedMsg then st.lastError.set none
  st.busy.set !p.processing.isEmpty
  st.progressLine.set <| p.processing[0]?.map (·.range.start.line)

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

partial def readerLoop (st : State) (c : Conn) (stdout : IO.FS.Stream) : IO Unit := do
  let msg? ← try some <$> stdout.readLspMessage catch _ => pure none
  let current := (← st.conn.get).map (·.gen) == some c.gen
  match msg? with
  | some msg =>
    if current then
      try handleMessage st msg catch e => st.lastError.set (some s!"bad message: {e}")
    readerLoop st c stdout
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
