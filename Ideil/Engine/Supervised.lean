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
RSS watchdog (`IDEIL_WORKER_RSS_POLL_MS`, default 3000, `0` disables; F-2 rule in `Watch`
below: growth over the post-import baseline or the hard cap, idle and no request in flight →
respawn with `status.note?`). A respawn replays the current document (`openDoc`, then
`update` to the current version). The same poll replaces a worker that stays CPU-busy while
idle after an update (an uncancellable `#eval` loop, QA6-208). F-3 (QA7-311): while a scratch
evaluation is pending, `evalScratch` samples the worker's RSS every `IDEIL_SCRATCH_RSS_POLL_MS`
(500) and replaces it once it grew by more than `IDEIL_SCRATCH_RSS_MB` (8192; `off` disables)
over its RSS at the start, with the row `scratchRssRestartedMsg`.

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
  /-- F-2: when this worker was spawned (ms, `IO.monoMsNow`). -/
  spawnedMs : Nat
  /-- F-2: RSS (MB) when its first elaboration after an import went idle. -/
  baseline : IO.Ref (Option Nat)
  /-- F-V (QA6-520): RSS (MB) at the last idle poll that followed work (an update or a
  request); the growth rule measures from here. `none`: use `baseline`. -/
  idleRef : IO.Ref (Option Nat)
  /-- F-4 (QA6-102): the worker said `hello` (it started). -/
  hello : IO.Ref Bool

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
  /-- F-2: when the last `update` was sent (cleared by a respawn): the stuck-worker rule. -/
  updateSentMs : IO.Ref (Option Nat)
  /-- F-V (QA6-520): bumped by every mutation and request sent; the watchdog re-measures its
  reference RSS at the first idle poll after a change. -/
  workEpoch : IO.Ref Nat
  /-- F-2: the current worker printed Lean's stack overflow (or deep recursion) report. -/
  sawOverflow : IO.Ref Bool
  /-- F-4 (QA6-102): a worker that has not said `hello` this long after its spawn is reported
  as not responding (`IDEIL_WORKER_HELLO_MS`, default 10 000). -/
  helloMs : Nat := 10000
  /-- F-4: environment overrides for the worker (tests: `IDEIL_FAULT`). -/
  env : Array (String × Option String) := #[]
  /-- F-4: the not-responding note was given for the current worker. -/
  helloWarned : IO.Ref Bool
  /-- F-3 (QA7-311): the RSS growth (MB) a scratch evaluation may add to the worker before it
  is replaced (`IDEIL_SCRATCH_RSS_MB`, default 8192; `off` / `0`: `none`, no cap). -/
  scratchRssCapMb : Option Nat := some 8192
  /-- F-3 (QA7-311): how often (ms) the worker's RSS is sampled while a scratch evaluation is
  pending (`IDEIL_SCRATCH_RSS_POLL_MS`, default 500). -/
  scratchPollMs : Nat := 500

/-- F-4 (QA6-102): appended to the status label while the worker has not said `hello`. -/
def noAnswerTag : String := " [no answer]"
/-- F-4 (QA6-102): the status detail and one-shot message for it. -/
def stalledNote : String := "worker not responding: a macOS permission prompt may be open"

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
  st.workEpoch.modify (· + 1)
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
  | .notify (.hello _) => c.hello.set true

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
      -- F-2 (QA6-215): Lean's overflow report is followed by a backtrace that fills the tail
      if ← st.sawOverflow.get then
        st.lastError.set (some s!"worker exited: stack overflow{code}")
      else
        st.lastError.set (some s!"worker exited{code}{if tail.isEmpty then "" else ": " ++ tail}")
      st.busy.set false
      st.progressLine.set none
      failPending st "worker exited"

partial def stderrLoop (st : State) (c : Conn) (rd : LineReader) (fd : Fd) : IO Unit := do
  let line? ← try rd.next catch _ => pure none
  match line? with
  | some line =>
    if ← isCurrent st c then
      pushTail st line.trimAsciiEnd.copy
      if (line.splitOn "Stack overflow").length > 1 || (line.splitOn "deep recursion was detected").length > 1 then
        st.sawOverflow.set true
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
  st.sawOverflow.set false
  let sa : SpawnArgs := {
    cmd := st.exe
    args := st.workerArgs
    env := st.env
    stdin := .piped
    stdout := .piped
    stderr := .piped
  }
  let child ← Ideil.Rt.IO.spawn sa
  let (some stdin, some stdout, some stderr) := (child.stdin?, child.stdout?, child.stderr?)
    | throw <| .userError "worker spawn: missing pipe"
  let c : Conn := { gen, child, stdin, alive := ← IO.mkRef true, seq := ← IO.mkRef 0,
                    exitCode := ← IO.mkRef none, stderrDone := ← IO.mkRef false,
                    hasDoc := ← IO.mkRef false, spawnedMs := ← IO.monoMsNow,
                    baseline := ← IO.mkRef none, idleRef := ← IO.mkRef none,
                    hello := ← IO.mkRef false }
  st.helloWarned.set false
  st.conn.set (some c)
  st.busy.set false
  st.progressLine.set none
  st.workerError.set none
  st.diags.set #[]
  st.rssMb.set none
  st.updateSentMs.set none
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
  st.workEpoch.modify (· + 1)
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

/-! ## Watchdog policy (F-2, QA6-201/202/208)

Pure, so `ideil-engine-test` checks it on made-up samples. A worker's memory is judged against
its own `baseline`: the RSS when its first elaboration after an import went idle (a Mathlib
import alone is 2–6 GB). An idle worker with no request in flight is replaced when it grew by
more than `growthMb` over the baseline, or when it is above the hard cap `hardMb` (60 % of the
physical memory by default); a cap that the baseline already exceeds only applies as growth.
Never within `graceMs` of a spawn, and at most one RSS respawn per `minGapMs`. -/

structure WatchCfg where
  growthMb : Nat := 2048
  hardMb : Nat := 14000
  graceMs : Nat := 5000
  minGapMs : Nat := 60000
  stuckMs : Nat := 5000
  deriving Repr, Inhabited

/-- One watchdog poll. -/
structure WatchSample where
  nowMs : Nat
  rssMb : Nat
  /-- The worker has a document and reports it idle (`busy = false` for the current version). -/
  idle : Bool
  /-- An awaited request (goals, kernel check, audit, code actions, …) is pending. -/
  inFlight : Bool := false
  spawnedMs : Nat := 0
  /-- When the watchdog last replaced a worker for its RSS. -/
  lastKillMs? : Option Nat := none
  baseline? : Option Nat := none
  /-- F-V (QA6-520): the RSS at the last idle point after work (`none`: the baseline). -/
  ref? : Option Nat := none
  /-- F-V: an update or a request went out since the previous idle poll of this worker. -/
  worked : Bool := false
  deriving Repr, Inhabited

inductive WatchAct where
  | none
  | setBaseline (mb : Nat)
  /-- F-V: the first idle poll after work: growth is measured from this RSS from now on. -/
  | rebase (mb : Nat)
  | kill (mb baseline : Nat)
  deriving Repr, BEq, Inhabited

/-- The RSS above which an idle worker with this baseline is replaced (never below the
baseline: a hard cap the fresh worker already exceeds only allows `growthMb` more). -/
def watchLimit (cfg : WatchCfg) (baseline : Nat) : Nat :=
  let growth := baseline + cfg.growthMb
  if baseline ≥ cfg.hardMb then growth else min growth cfg.hardMb

/-- F-V (QA6-520): what an elaboration or a request grew while it ran is never held against
the worker (an `exact?` builds the library-search cache, +2 GB on Mathlib): the first idle
poll after work re-measures the reference (`rebase`), and the growth limit applies from
there. The hard cap still applies to that poll, against the post-import baseline. -/
def watchDecide (cfg : WatchCfg) (s : WatchSample) : WatchAct :=
  if !s.idle || s.inFlight then .none
  else match s.baseline? with
    | none => .setBaseline s.rssMb
    | some b =>
      let mayKill := s.nowMs ≥ s.spawnedMs + cfg.graceMs &&
        !s.lastKillMs?.any (fun k => s.nowMs < k + cfg.minGapMs)
      if s.worked then
        if mayKill && b < cfg.hardMb && s.rssMb > cfg.hardMb then .kill s.rssMb b
        else .rebase s.rssMb
      else if !mayKill then .none
      else
        let r := s.ref?.getD b
        let limit := if b ≥ cfg.hardMb then r + cfg.growthMb else min (r + cfg.growthMb) cfg.hardMb
        if s.rssMb > limit then .kill s.rssMb b
        else .none

/-- QA6-208: the worker reports the current version idle but burned at least 80 % of a core
over the last two polls, `stuckMs` or more after an update was sent: the previous
elaboration (an interpreted loop never checks for cancellation) did not stop. -/
def stuckDecide (cfg : WatchCfg) (nowMs : Nat) (updateSentMs? : Option Nat) (idle inFlight : Bool)
    (hotPolls : Nat) : Bool :=
  idle && !inFlight && hotPolls ≥ 2 && updateSentMs?.any (fun u => nowMs ≥ u + cfg.stuckMs)

/-- `ps -o time=` (`[[dd-]hh:]mm:ss.cc`) in ms. -/
def parseCpuTime (s : String) : Option Nat := do
  let (days, hms) ← match s.trimAscii.toString.splitOn "-" with
    | [t] => some (0, t)
    | [d, t] => d.toNat?.map (·, t)
    | _ => none
  let parts := hms.splitOn ":"
  let mut ms := 0
  for p in parts do
    let (w, f) := match p.splitOn "." with
      | [w, f] => (w, f)
      | _ => (p, "")
    let w ← w.toNat?
    let f3 := (f.take 3).toString
    let fms := if f3.isEmpty then 0 else
      (f3.toNat?.getD 0) * (match f3.length with | 1 => 100 | 2 => 10 | _ => 1)
    ms := ms * 60 + w * 1000 + fms
  return days * 86400000 + ms

/-- Hard cap default: 60 % of `sysctl -n hw.memsize` (14 000 MB when unknown). -/
def defaultHardMb : IO Nat := do
  let sa : SpawnArgs := { cmd := "sysctl", args := #["-n", "hw.memsize"] }
  let o? ← try Ideil.Rt.IO.run sa (timeoutMs? := some 2000) catch _ => pure none
  match o?.bind (·.stdout.trimAscii.toString.toNat?) with
  | some b => return b / 1048576 * 6 / 10
  | none => return 14000

/-- RSS (MB) and CPU time (ms) of `pid`; `IDEIL_WORKER_RSS_FAKE=<file>` (tests) replaces the
RSS by the number in that file. -/
def sample (pid : Nat) (fake? : Option String) : IO (Option (Nat × Nat)) := do
  let ps : SpawnArgs := { cmd := "ps", args := #["-o", "rss=,time=", "-p", toString pid] }
  let o? ← try Ideil.Rt.IO.run ps (timeoutMs? := some 2000) catch _ => pure none
  let some o := o? | return none
  let ws := (o.stdout.trimAscii.toString.splitOn " ").filter (!·.isEmpty)
  let some kb := ws[0]?.bind (·.toNat?) | return none
  let cpu := (ws[1]?.bind parseCpuTime).getD 0
  let mb ← match fake? with
    | some f => do
      let t ← try Ideil.Rt.IO.readFile f catch _ => pure ""
      pure (t.trimAscii.toString.toNat?.getD (kb / 1024))
    | none => pure (kb / 1024)
  return some (mb, cpu)

/-- Every `pollMs`: the worker's RSS and CPU time from `ps`; `watchDecide` and `stuckDecide`. -/
partial def watchdog (st : State) (pollMs : Nat) (cfg : WatchCfg) : IO Unit := do
  let fake? := (← IO.getEnv "IDEIL_WORKER_RSS_FAKE").filter (!·.isEmpty)
  let mut waited := 0
  let mut lastKill? : Option Nat := none
  -- (worker gen, ms, cpu ms) of the previous poll, and consecutive hot idle polls
  let mut prev? : Option (Nat × Nat × Nat) := none
  let mut hot := 0
  -- F-V: (worker gen, work epoch) at the previous idle poll
  let mut seenWork : Option (Nat × Nat) := none
  repeat
    if ← st.stopped.get then return
    IO.sleep 100
    waited := waited + 100
    if waited < pollMs then continue
    waited := 0
    let some c ← st.conn.get | continue
    unless ← c.alive.get do continue
    let some (mb, cpu) ← sample c.child.pid.toNat fake? | continue
    unless ← isCurrent st c do continue
    st.rssMb.set (some mb)
    let now ← IO.monoMsNow
    let idle := (← c.hasDoc.get) && !(← st.busy.get)
    let inFlight := !(← st.pending.get).isEmpty
    -- CPU over the last poll (same worker only)
    let busyCpu := match prev? with
      | some (g, t0, c0) => g == c.gen && now > t0 && (cpu - c0) * 10 ≥ (now - t0) * 8
      | none => false
    prev? := some (c.gen, now, cpu)
    hot := if busyCpu && idle && !inFlight then hot + 1 else 0
    if stuckDecide cfg now (← st.updateSentMs.get) idle inFlight hot then
      st.mutLock.atomically (m := IO) do
        if (← isCurrent st c) && (← st.pending.get).isEmpty then
          respawn st
          st.note.set (some "worker restarted (previous elaboration did not stop)")
      hot := 0
      continue
    let epoch ← st.workEpoch.get
    let worked := seenWork.any (fun (g, e) => g == c.gen && e != epoch)
    if idle && !inFlight then seenWork := some (c.gen, epoch)
    let s : WatchSample := { nowMs := now, rssMb := mb, idle, inFlight, spawnedMs := c.spawnedMs,
                             lastKillMs? := lastKill?, baseline? := ← c.baseline.get,
                             ref? := ← c.idleRef.get, worked }
    match watchDecide cfg s with
    | .none => pure ()
    | .setBaseline b => c.baseline.set (some b)
    | .rebase b => c.idleRef.set (some b)
    | .kill mb b =>
      if ← st.stopped.get then continue
      let killed ← st.mutLock.atomically (m := IO) do
        -- re-checked under the lock: a request may have gone out since the sample
        if (← isCurrent st c) && (← st.pending.get).isEmpty && !(← st.busy.get) then
          respawn st
          st.note.set (some s!"worker restarted at {mb} MB (baseline {b} MB)")
          return true
        return false
      if killed then lastKill? := some now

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

/-- F-3 (QA7-311): `IDEIL_SCRATCH_RSS_MB`: the growth cap of a scratch evaluation in MB
(default 8192); `off` or `0` disables it. -/
def scratchRssCapFromEnv : IO (Option Nat) := do
  match (← IO.getEnv "IDEIL_SCRATCH_RSS_MB").map (·.trimAscii.toString) with
  | some "off" | some "0" => return none
  | some v => return some (v.toNat?.getD 8192)
  | none => return some 8192

/-- `args`: the worker's command line after the executable (`Worker.Args.toList`, starting
with `--serve`). Spawns the worker now; throws when it cannot be started. -/
def create (exe : System.FilePath) (args : Array String) (goalTimeoutMs : Nat := 5000)
    (env : Array (String × Option String) := #[]) (helloMs? : Option Nat := none)
    (scratchRssCapMb? : Option (Option Nat) := none) : IO Engine := do
  let helloMs ← match helloMs? with
    | some n => pure n
    | none => envNat "IDEIL_WORKER_HELLO_MS" 10000
  -- F-3 (QA7-311): the scratch memory cap (tests pass theirs)
  let scratchRssCapMb ← match scratchRssCapMb? with
    | some c => pure c
    | none => scratchRssCapFromEnv
  let scratchPollMs ← envNat "IDEIL_SCRATCH_RSS_POLL_MS" 500
  let st : State := {
    helloMs, env, helloWarned := ← IO.mkRef false
    scratchRssCapMb, scratchPollMs := max 50 scratchPollMs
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
    updateSentMs := ← IO.mkRef none
    workEpoch := ← IO.mkRef 0
    sawOverflow := ← IO.mkRef false
  }
  spawn st
  let pollMs ← envNat "IDEIL_WORKER_RSS_POLL_MS" 3000
  if pollMs > 0 then
    let cfg : WatchCfg := {
      growthMb := ← envNat "IDEIL_WORKER_GROWTH_MB" 2048
      hardMb := ← envNat "IDEIL_WORKER_MAX_RSS_MB" (← defaultHardMb)
      graceMs := ← envNat "IDEIL_WORKER_GRACE_MS" 5000
      minGapMs := ← envNat "IDEIL_WORKER_RESPAWN_GAP_MS" 60000
      stuckMs := ← envNat "IDEIL_WORKER_STUCK_MS" 5000 }
    let _ ← IO.asTask (prio := .dedicated) (watchdog st pollMs cfg)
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
        -- F-2: an import in the same worker: its baseline is measured again
        if key != (← st.headerKey.get) then
          st.headerKey.set key
          if let some c ← st.conn.get then
            c.baseline.set none
            c.idleRef.set none
        mutate st (.update version text)
        st.updateSentMs.set (some (← IO.monoMsNow))
    status := do
      let (pid, alive) ← match ← st.conn.get with
        | some c => pure (s!" (pid {c.child.pid})", ← c.alive.get)
        | none => pure ("", false)
      let rss := match ← st.rssMb.get with | some mb => s!" rss={mb}M" | none => ""
      let lastError := (← st.lastError.get) <|> (← st.workerError.get)
      let note? ← st.note.modifyGet fun n => (n, none)
      -- F-4 (QA6-102): a worker that never said `hello` (blocked before it started, e.g. by a
      -- macOS permission prompt): the label says so, the note once
      let noAnswer ← match ← st.conn.get with
        | some c => do pure ((← c.alive.get) && !(← c.hello.get) && (← IO.monoMsNow) ≥ c.spawnedMs + st.helloMs)
        | none => pure false
      let note? ← if noAnswer && !(← st.helloWarned.get) then do
          st.helloWarned.set true; pure (some stalledNote)
        else pure note?
      return { busy := alive && (← st.busy.get), progressLine := ← st.progressLine.get,
               lastError, label := s!"supervised{pid}{rss}{if noAnswer then noAnswerTag else ""}", note? }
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
      -- F-V (QA6-522): an empty range may run `exact?` in the worker (its own bound)
      let t := if r.start == r.stop then q + exactTimeoutMs st.goalTimeoutMs else q
      match ← call st (.codeActionsAt r) t with
      | some (.codeActions cas) => return cas
      | _ => return #[]
    -- B6: the worker waits a goal timeout for the file and bounds the commands by two more.
    -- F-2 (QA7-202): a timed-out evaluation keeps spinning in the worker (interpreted code is
    -- not cancellable), so the worker is replaced at once (`respawn` replays the document); the
    -- next scratch command runs in the new worker.
    -- F-3 (QA7-311): while the answer is pending the worker's RSS is sampled every
    -- `scratchPollMs`; growth beyond `scratchRssCapMb` over the RSS at the start replaces the
    -- worker at once (QA saw 44 GB inside the 10 s window), with its own row.
    evalScratch := fun t => do
      let restart (why : String) : IO Unit := do
        if ← st.stopped.get then return  -- a scratch pending at shutdown must not spawn a worker
        st.mutLock.atomically (m := IO) (respawn st)
        st.note.set (some s!"worker restarted ({why})")
      let (id, p) ← request st (.evalScratch t)
      let pid? ← (← st.conn.get).mapM fun c => pure c.child.pid.toNat
      let startMb? ← match st.scratchRssCapMb, pid? with
        | some _, some pid => pure ((← sample pid none).map (·.1))
        | _, _ => pure none
      let deadline := (← IO.monoMsNow) + q + 2 * st.goalTimeoutMs
      let mut answer : Option (Option (Except String Resp)) := none  -- `some none`: timed out
      let mut exceeded? : Option (Nat × Nat) := none  -- (RSS now, cap)
      repeat
        match ← waitTimeout p.result? st.scratchPollMs with
        | some (some r) => answer := some (some r); break
        | some none => answer := some (some (.error "request dropped")); break
        | none => pure ()
        if (← IO.monoMsNow) ≥ deadline then answer := some none; break
        if let (some cap, some start, some pid) := (st.scratchRssCapMb, startMb?, pid?) then
          if let some (mb, _) ← sample pid none then
            if mb > start + cap then exceeded? := some (mb, cap); break
      if let some (mb, cap) := exceeded? then
        st.pending.modify (·.erase id)
        restart s!"a scratch evaluation exceeded {cap} MB of growth"
        return #[scratchError (scratchRssRestartedMsg mb cap)]
      match answer with
      | some (some (.ok (.scratch ds))) =>
        if ds.any isScratchTimeout then
          restart "a scratch evaluation did not stop"
          return ds.map fun d => if isScratchTimeout d then
            { d with message := scratchTimeoutRestartedMsg (2 * st.goalTimeoutMs) } else d
        return ds
      | some (some (.ok (.error e))) => return #[scratchError s!"scratch: {e}"]
      | _ =>
        st.pending.modify (·.erase id)
        restart "no answer to a scratch evaluation"
        return #[scratchError "scratch: no answer from the worker; the worker was restarted"]
  }

end Ideil.Engine.Supervised
