import Std.Sync.Mutex
import Std.Data.HashMap
import Ideil.Engine.Types
import Ideil.Engine.Protocol
import Ideil.Rt.IO

/-!
# Supervised engine (E4a, docs/plan3/engine.md §5.1)

The embedded engine in a child process (`ideil-engine --serve`, `Ideil.Engine.Worker`), driven
like `Ideil.Engine.External` drives `lean --server`: a reader task resolves request promises
and folds the worker's pushed `status`/`diagnostics` into refs (so `status` and `diagnostics`
never block), a stderr task keeps the last lines for crash reports, a waiter task reaps the
child. Every `Engine` field is one `Req` and one `Resp`; a missing, late or mismatched answer
gives the field's default.

Memory: imported environments are never freed inside a process (WP2-F1a), so every operation
that imports again starts a new worker instead: `restart`, an `openDoc` after the first, an
`update` whose `import` lines differ (`IDEIL_WORKER_RESPAWN_ON_HEADER`, default `1`), and the
RSS watchdog (`IDEIL_WORKER_RSS_POLL_MS`, default 3000, `0` disables; above
`IDEIL_WORKER_MAX_RSS_MB`, default 4096, and idle → respawn with `status.note?`). A respawn
replays the current document (`openDoc`, then `update` to the current version).

A worker that dies is reported once in `status.lastError` (`worker exited (exit code N): <stderr
tail>`); pending requests answer their defaults; `restart` starts a new one.
-/

namespace Ideil.Engine.Supervised

open Ideil.Engine.Protocol Ideil.Rt.IO

structure Conn where
  /-- Increases with every spawn; lines of an old worker are ignored. -/
  gen : Nat
  child : Child
  stdin : Fd
  alive : IO.Ref Bool
  /-- Mutations sent to this worker (`Notify.*.seq` older than this are stale). -/
  seq : IO.Ref Nat
  /-- Set by the waiter task, the only caller of `Child.wait`. -/
  exitCode : IO.Ref (Option UInt32)
  stderrDone : IO.Ref Bool
  /-- The worker has a document (the next `openDoc` respawns). -/
  hasDoc : IO.Ref Bool

structure State where
  exe : String
  workerArgs : Array String
  goalTimeoutMs : Nat
  respawnOnHeader : Bool
  conn : IO.Ref (Option Conn)
  genCounter : IO.Ref Nat
  nextId : IO.Ref Nat
  pending : IO.Ref (Std.HashMap Nat (IO.Promise (Except String Resp)))
  writeLock : Std.Mutex Unit
  /-- Serialises mutations: the UI thread and the RSS watchdog both respawn. -/
  mutLock : Std.Mutex Unit
  current : IO.Ref (Option (System.FilePath × Nat × String))
  headerKey : IO.Ref String
  busy : IO.Ref Bool
  progressLine : IO.Ref (Option Nat)
  /-- The worker's own `lastError` (from `Notify.status`). -/
  workerError : IO.Ref (Option String)
  diags : IO.Ref (Array Diagnostic)
  diagRev : IO.Ref Nat
  stderrTail : IO.Ref (Array String)
  /-- Supervisor-level failure (worker died, spawn failed). -/
  lastError : IO.Ref (Option String)
  note : IO.Ref (Option String)
  rssMb : IO.Ref (Option Nat)
  stopped : IO.Ref Bool

def isCurrent (st : State) (c : Conn) : IO Bool :=
  return (← st.conn.get).map (·.gen) == some c.gen

def writeLine (st : State) (c : Conn) (line : String) : IO Unit := do
  unless ← c.alive.get do return
  try
    st.writeLock.atomically (m := IO) do c.stdin.writeAll (line ++ "\n").toUTF8
  catch e =>
    -- the reader reports the exit; a write error alone (EPIPE) means the same
    c.alive.set false
    if (← st.lastError.get).isNone then st.lastError.set (some s!"write to worker failed: {e}")

def send (st : State) (id : Nat) (req : Req) : IO Unit := do
  let some c ← st.conn.get | return
  writeLine st c (encodeLine ({ id, req } : ReqMsg))

/-- Sends a request; its promise resolves with the answer (or an error when the worker dies). -/
def request (st : State) (req : Req) : IO (Nat × IO.Promise (Except String Resp)) := do
  let id ← st.nextId.modifyGet fun n => (n + 1, n + 1)
  let p ← IO.Promise.new
  let alive ← match ← st.conn.get with
    | some c => c.alive.get
    | none => pure false
  if !alive then
    p.resolve (.error "no worker")
    return (id, p)
  st.pending.modify (·.insert id p)
  send st id req
  return (id, p)

/-- `none` on timeout; the promise is then dropped (a late answer is ignored). -/
def await (st : State) (id : Nat) (p : IO.Promise (Except String Resp)) (timeoutMs : Nat) :
    IO (Option (Except String Resp)) := do
  match ← waitTimeout p.result? timeoutMs with
  | some (some r) => return some r
  | some none => return some (.error "request dropped")
  | none =>
    st.pending.modify (·.erase id)
    return none

def call (st : State) (req : Req) (timeoutMs : Nat) : IO (Option Resp) := do
  let (id, p) ← request st req
  match ← await st id p timeoutMs with
  | some (.ok r) => return some r
  | _ => return none

/-- Queries block at most for two goal timeouts in the worker (it first waits for the
processor hand-off), plus the round trip. -/
def queryTimeout (st : State) : Nat := 2 * st.goalTimeoutMs + 2000

def failPending (st : State) (why : String) : IO Unit := do
  let ps ← st.pending.modifyGet fun m => (m, {})
  for (_, p) in ps do p.resolve (.error why)

def handleMsg (st : State) (c : Conn) : Msg → IO Unit
  | .resp id r => do
    if let some p := (← st.pending.modifyGet fun m => (m[id]?, m.erase id)) then
      p.resolve (.ok r)
  | .notify (.status seq s) => do
    if seq < (← c.seq.get) then return
    st.busy.set s.busy
    st.progressLine.set s.progressLine
    st.workerError.set s.lastError
  | .notify (.diagnostics seq rev ds) => do
    if seq < (← c.seq.get) then return
    st.diags.set ds
    st.diagRev.set rev
  | .notify (.hello _) => pure ()

def pushTail (st : State) (line : String) : IO Unit :=
  st.stderrTail.modify fun a => (if a.size ≥ 20 then a.eraseIdxIfInBounds 0 else a).push line

partial def readerLoop (st : State) (c : Conn) (rd : LineReader) (fd : Fd) : IO Unit := do
  let line? ← try rd.next catch _ => pure none
  match line? with
  | some line =>
    if ← isCurrent st c then
      if !line.trimAscii.isEmpty then
        match decodeLine (α := Msg) line with
        | .ok m => try handleMsg st c m catch e => pushTail st s!"bad message: {e}"
        | .error _ => pushTail st (line.take 200).copy  -- stray stdout output of the worker
    readerLoop st c rd fd
  | none =>
    c.alive.set false
    fd.close
    if ← isCurrent st c then
      let deadline := (← IO.monoMsNow) + 1000
      while ((← c.exitCode.get).isNone || !(← c.stderrDone.get)) && (← IO.monoMsNow) < deadline do
        IO.sleep 10
      let code := match ← c.exitCode.get with
        | some code => s!" (exit code {code})"
        | none => ""
      let tail := "\n".intercalate (← st.stderrTail.get).toList
      st.lastError.set (some s!"worker exited{code}{if tail.isEmpty then "" else ": " ++ tail}")
      st.busy.set false
      st.progressLine.set none
      failPending st "worker exited"

partial def stderrLoop (st : State) (c : Conn) (rd : LineReader) (fd : Fd) : IO Unit := do
  let line? ← try rd.next catch _ => pure none
  match line? with
  | some line =>
    if ← isCurrent st c then pushTail st line.trimAsciiEnd.copy
    stderrLoop st c rd fd
  | none =>
    fd.close
    c.stderrDone.set true

/-- Kills the worker (if any). Its reader then sees EOF but is no longer current. -/
def kill (st : State) (why : String := "worker restarted") : IO Unit := do
  let some c ← st.conn.get | return
  st.conn.set none
  c.alive.set false
  try c.child.kill catch _ => pure ()
  st.writeLock.atomically (m := IO) (c.stdin.close)
  failPending st why

def spawn (st : State) : IO Unit := do
  kill st
  let gen ← st.genCounter.modifyGet fun g => (g + 1, g + 1)
  st.stderrTail.set #[]
  let sa : SpawnArgs := {
    cmd := st.exe
    args := st.workerArgs
    stdin := .piped
    stdout := .piped
    stderr := .piped
  }
  let child ← Ideil.Rt.IO.spawn sa
  let (some stdin, some stdout, some stderr) := (child.stdin?, child.stdout?, child.stderr?)
    | throw <| .userError "worker spawn: missing pipe"
  let c : Conn := { gen, child, stdin, alive := ← IO.mkRef true, seq := ← IO.mkRef 0,
                    exitCode := ← IO.mkRef none, stderrDone := ← IO.mkRef false,
                    hasDoc := ← IO.mkRef false }
  st.conn.set (some c)
  st.busy.set false
  st.progressLine.set none
  st.workerError.set none
  st.diags.set #[]
  st.rssMb.set none
  let _ ← IO.asTask (prio := .dedicated) do
    let code ← try child.wait catch _ => pure 255
    c.exitCode.set (some code)
  let _ ← IO.asTask (prio := .dedicated) do
    readerLoop st c (← LineReader.new stdout) stdout
  let _ ← IO.asTask (prio := .dedicated) do
    stderrLoop st c (← LineReader.new stderr) stderr

/-- A mutation: answered by the worker, never awaited (the answer is dropped). -/
def mutate (st : State) (req : Req) : IO Unit := do
  let some c ← st.conn.get | return
  unless ← c.alive.get do return
  c.seq.modify (· + 1)
  st.busy.set true
  let id ← st.nextId.modifyGet fun n => (n + 1, n + 1)
  send st id req

/-- Sends the current document to a fresh worker, at the current version. -/
def replay (st : State) : IO Unit := do
  let some (path, version, text) ← st.current.get | return
  mutate st (.openDoc path text)
  if version > 0 then mutate st (.update version text)
  if let some c ← st.conn.get then c.hasDoc.set true

/-- New worker with the current document. Call under `mutLock`. -/
def respawn (st : State) : IO Unit := do
  st.lastError.set none
  try
    spawn st
    replay st
  catch e =>
    st.lastError.set (some s!"worker spawn failed: {e}")

def shutdown (st : State) : IO Unit := do
  st.stopped.set true
  let some c ← st.conn.get | return
  if ← c.alive.get then
    let (id, p) ← request st .shutdown
    let _ ← await st id p 2000
    -- detach first so the reader does not report the expected EOF as a crash
    st.conn.set (some { c with gen := 0 })
    let deadline := (← IO.monoMsNow) + 2000
    while (← c.exitCode.get).isNone && (← IO.monoMsNow) < deadline do
      IO.sleep 10
  kill st "worker shut down"

def envNat (name : String) (default : Nat) : IO Nat := do
  return ((← IO.getEnv name).bind String.toNat?).getD default

/-- Every `pollMs`: the worker's RSS from `ps`; above `maxMb` and idle, a new worker. -/
partial def watchdog (st : State) (pollMs maxMb : Nat) : IO Unit := do
  let mut waited := 0
  repeat
    if ← st.stopped.get then return
    IO.sleep 100
    waited := waited + 100
    if waited < pollMs then continue
    waited := 0
    let some c ← st.conn.get | continue
    unless ← c.alive.get do continue
    let ps : SpawnArgs := { cmd := "ps", args := #["-o", "rss=", "-p", toString c.child.pid] }
    let o? ← try Ideil.Rt.IO.run ps (timeoutMs? := some 2000) catch _ => pure none
    let some o := o? | continue
    let some kb := o.stdout.trimAscii.toString.toNat? | continue
    let mb := kb / 1024
    unless ← isCurrent st c do continue
    st.rssMb.set (some mb)
    if mb > maxMb && !(← st.busy.get) && !(← st.stopped.get) then
      st.mutLock.atomically (m := IO) do
        if ← isCurrent st c then
          respawn st
          st.note.set (some s!"worker restarted at {mb} MB")

/-- The worker executable: `IDEIL_WORKER_EXE`, else `ideil-engine` next to this program, else
on `PATH`. Throws when none exists. -/
def findWorker : IO String := do
  if let some e ← IO.getEnv "IDEIL_WORKER_EXE" then
    if !e.isEmpty then return e
  if let some d := (← IO.appPath).parent then
    let p := d / "ideil-engine"
    if ← fileExists p then return p.toString
  for dir in ((← IO.getEnv "PATH").getD "").splitOn ":" do
    if dir.isEmpty then continue
    let p := System.FilePath.mk dir / "ideil-engine"
    if ← fileExists p then return p.toString
  throw <| .userError "ideil-engine (the engine worker) not found: build it or set IDEIL_WORKER_EXE"

/-- `args`: the worker's command line after the executable (`Worker.Args.toList`, starting
with `--serve`). Spawns the worker now; throws when it cannot be started. -/
def create (exe : System.FilePath) (args : Array String) (goalTimeoutMs : Nat := 5000) :
    IO Engine := do
  let st : State := {
    exe := exe.toString, workerArgs := args, goalTimeoutMs
    respawnOnHeader := (← IO.getEnv "IDEIL_WORKER_RESPAWN_ON_HEADER") != some "0"
    conn := ← IO.mkRef none
    genCounter := ← IO.mkRef 0
    nextId := ← IO.mkRef 0
    pending := ← IO.mkRef {}
    writeLock := ← Std.Mutex.new ()
    mutLock := ← Std.Mutex.new ()
    current := ← IO.mkRef none
    headerKey := ← IO.mkRef ""
    busy := ← IO.mkRef false
    progressLine := ← IO.mkRef none
    workerError := ← IO.mkRef none
    diags := ← IO.mkRef #[]
    diagRev := ← IO.mkRef 0
    stderrTail := ← IO.mkRef #[]
    lastError := ← IO.mkRef none
    note := ← IO.mkRef none
    rssMb := ← IO.mkRef none
    stopped := ← IO.mkRef false
  }
  spawn st
  let pollMs ← envNat "IDEIL_WORKER_RSS_POLL_MS" 3000
  if pollMs > 0 then
    let maxMb ← envNat "IDEIL_WORKER_MAX_RSS_MB" 4096
    let _ ← IO.asTask (prio := .dedicated) (watchdog st pollMs maxMb)
  let q := queryTimeout st
  -- E4b: the lean4lean replay and the export are not bounded by the goal timeout
  let kernelTimeout ← envNat "IDEIL_WORKER_KERNEL_TIMEOUT_MS" 600000
  return {
    openDoc := fun path text => st.mutLock.atomically (m := IO) do
      st.current.set (some (path, 0, text))
      st.headerKey.set (importKey text)
      let fresh ← match ← st.conn.get with
        | some c => do pure ((← c.alive.get) && !(← c.hasDoc.get))
        | none => pure false
      -- a second document would import again inside the same worker: start a new one
      if fresh then replay st else respawn st
    update := fun version text => st.mutLock.atomically (m := IO) do
      let some (path, _, _) ← st.current.get
        | throw <| .userError "Engine.update before openDoc"
      st.current.set (some (path, version, text))
      let key := importKey text
      if st.respawnOnHeader && key != (← st.headerKey.get) then
        st.headerKey.set key
        respawn st
      else
        mutate st (.update version text)
    status := do
      let (pid, alive) ← match ← st.conn.get with
        | some c => pure (s!" (pid {c.child.pid})", ← c.alive.get)
        | none => pure ("", false)
      let rss := match ← st.rssMb.get with | some mb => s!" rss={mb}M" | none => ""
      let lastError := (← st.lastError.get) <|> (← st.workerError.get)
      let note? ← st.note.modifyGet fun n => (n, none)
      return { busy := alive && (← st.busy.get), progressLine := ← st.progressLine.get,
               lastError, label := s!"supervised{pid}{rss}", note? }
    diagnostics := st.diags.get
    goalsAt := fun pos => do
      match ← call st (.goalsAt pos) q with
      | some (.goals g) => return g
      | _ => return none
    waitIdle := fun t => do
      match ← call st (.waitIdle t) (t + 2000) with
      | some (.bool b) => return b
      | _ => return false
    restart := st.mutLock.atomically (m := IO) (respawn st)
    shutdown := st.mutLock.atomically (m := IO) (shutdown st)
    elabResult := pure none
    hoverAt := fun pos => do
      match ← call st (.hoverAt pos) q with
      | some (.hover h) => return h
      | _ => return none
    definitionAt := fun pos => do
      match ← call st (.definitionAt pos) q with
      | some (.locations ls) => return ls
      | _ => return #[]
    completionsAt := fun pos maxItems resolveTop => do
      match ← call st (.completionsAt pos maxItems resolveTop) q with
      | some (.completions c) => return c
      | _ => return none
    semanticTokens := do
      match ← call st .semanticTokens q with
      | some (.tokens t) => return t.map WireTokens.toTokens
      | _ => return none
    symbols := do
      match ← call st .symbols q with
      | some (.symbols ss) => return ss
      | _ => return #[]
    referencesAt := fun pos => do
      match ← call st (.referencesAt pos) q with
      | some (.ranges rs) => return rs
      | _ => return #[]
    renameAt := fun pos newName => do
      match ← call st (.renameAt pos newName) q with
      | some (.edits es) => return es
      | _ => return none
    goalsStructuredAt := fun pos width spans => do
      match ← call st (.goalsStructuredAt pos width spans) q with
      | some (.structured g) => return g
      | _ => return none
    declStatus := do
      match ← call st .declStatus q with
      | some (.declStatus d) => return d
      | _ => return none
    -- E4b
    auditDecls := do
      match ← call st .auditDecls q with
      | some (.audit a) => return a
      | _ => return none
    kernelCheck := do
      match ← call st .kernelCheck kernelTimeout with
      | some (.kernel o) => return o
      | _ => return none
    verify := fun checker timeoutMs => do
      -- the export runs before the checker's own timeout starts
      match ← call st (.verify checker timeoutMs) (timeoutMs + kernelTimeout) with
      | some (.verdict v) => return v
      | _ => return none
    -- E2b
    hoverGoalTerm := fun pos g part line col width => do
      match ← call st (.hoverGoalTerm pos g part line col width) q with
      | some (.goalHover h) => return h
      | _ => return none
    -- E3
    codeActionsAt := fun r => do
      match ← call st (.codeActionsAt r) q with
      | some (.codeActions cas) => return cas
      | _ => return #[]
  }

end Ideil.Engine.Supervised
