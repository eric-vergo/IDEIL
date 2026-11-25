/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Std.Sync.Mutex
import Std.Data.HashMap
import Ideil.Engine.Types
import Ideil.Engine.Protocol
import Ideil.Engine.Client
import Ideil.Rt.IO
import Ideil.Rt.Permit
import Ideil.Rt.Qos
import Ideil.Rt.Proc

/-!
# Supervised engine

The embedded engine in a child process (`ideil-engine --serve`, `Ideil.Engine.Worker`), driven
like `Ideil.Engine.External` drives `lean --server`: a reader task resolves request promises
and folds the worker's pushed `status`/`diagnostics` into refs (so `status` and `diagnostics`
never block), a stderr task keeps the last lines for crash reports, a waiter task reaps the
child. Every `Engine` field is one `Req` and one `Resp`; a missing, late or mismatched answer
gives the field's default.

## Main definitions

* `create`: spawns the worker and returns the `Engine`.
* `Fallback`: the worker to switch to when the first one cannot be launched.
* `State`, `Conn`: the supervisor's state and its connection to the current worker.
* `WatchCfg`, `WatchSample`, `WatchAct`, `watchDecide`, `StuckRun`, `stuckStep`, `stuckDecide`: the
  watchdog's policy, as pure functions.
* `findWorker`: where the worker executable is.

## Implementation notes

Memory: imported environments are never freed inside a process, so every operation that imports
again starts a new worker instead: `restart`, an `openDoc` after the first, an `update` whose
`import` lines differ (`IDEIL_WORKER_RESPAWN_ON_HEADER`, default `1`), and the RSS watchdog
(`IDEIL_WORKER_RSS_POLL_MS`, default 3000, `0` disables; the rule is in "Watchdog policy" below:
growth over the post-import baseline or the hard cap, idle and no request in flight → respawn
with `status.note?`). A respawn replays the current document (`openDoc`, then `update` to the
current version). The same poll replaces a worker that keeps using CPU while idle after an update
(an `#eval` loop, which never checks for cancellation): counted in CPU time, so that a loop that
gets only part of a core on a busy machine is still found (`stuckStep`). While a scratch
evaluation is pending, `evalScratch` samples the worker's RSS every `IDEIL_SCRATCH_RSS_POLL_MS`
(500) and replaces it once it grew by more than `IDEIL_SCRATCH_RSS_MB` (8192; `off` disables)
over its RSS at the start, answering `scratchRssRestartedMsg`.

A worker that dies is reported once in `status.lastError` (`worker exited (exit code N): <stderr
tail>`); pending requests answer their defaults, and a request to a dead worker is refused at
once; `restart` starts a new one. A launcher that cannot start its worker (`Fallback`: the
shared-runtime worker's launcher, `Ideil.Engine.SharedRuntime`) is replaced instead by the
fallback's worker with the current document, after its requests were failed, and `waitIdle`
waits for that worker. A worker that has not said `hello` within `helloMs` (on macOS,
one blocked behind a permission prompt) is labelled `[no answer]` and noted once.

Scheduling: the worker runs its threads at user-initiated's priority; `Engine.setParked true`
lowers them to utility's (SIGUSR1 to the worker, `Ideil.Rt.Qos.park`) and `false` raises them
again. The choice is kept in `State.parked` and sent once the worker has said `hello` (before
that the signal would end it), so a respawned worker gets it too.

Locking: `mutLock` serialises every mutation and respawn (the UI thread and the watchdog both
respawn); every line to the worker is written under the client's write lock.

## References

* `docs/design/engine-worker.md`: why an imported environment is never freed in-process.
* `docs/design/frame-pacing.md`: the worker's scheduling classes.
-/

namespace Ideil.Engine.Supervised

open Ideil.Engine.Protocol Ideil.Rt.IO

/-- The connection to one worker: its `Client.Link` (generation, liveness, exit code, end of
stderr), the child and its stdin, and what the supervisor tracks per worker. -/
structure Conn extends Client.Link where
  /-- The worker process. -/
  child : Child
  /-- The worker's stdin, where requests are written (under the client's write lock). -/
  stdin : Fd
  /-- Mutations sent to this worker (`Notify.*.seq` older than this are stale). -/
  seq : IO.Ref Nat
  /-- The worker has a document (the next `openDoc` respawns). -/
  hasDoc : IO.Ref Bool
  /-- When this worker was spawned (ms, `IO.monoMsNow`). -/
  spawnedMs : Nat
  /-- RSS (MB) when its first elaboration after an import went idle. -/
  baseline : IO.Ref (Option Nat)
  /-- RSS (MB) at the last idle poll that followed work (an update or a
  request); the growth rule measures from here. `none`: use `baseline`. -/
  idleRef : IO.Ref (Option Nat)
  /-- The worker said `hello` (it started). -/
  hello : IO.Ref Bool
  /-- The worker's process id: the spawned child's until `hello`, then the one `hello` reports.
  They differ when a test's worker (`findWorker`) is a wrapper that starts the worker as its own
  child, and
  the watchdog must sample the worker, not the wrapper. -/
  pid : IO.Ref Nat

/-- The worker to start instead when the current one cannot be launched: a shared-runtime
worker whose launcher exits with `code` before the worker said `hello` is replaced by `exe` with
`args`, and `onSwitch` (given the launcher's stderr tail) returns the message to show. -/
structure Fallback where
  /-- The launcher's exit status that means "could not start" (not a crash of the worker). -/
  code : UInt32
  /-- The program to run instead. -/
  exe : String
  /-- Its command line after the program. -/
  args : Array String
  /-- Records the switch and returns the one-time message (`none`: no message). -/
  onSwitch : String → IO (Option String)

/-- The supervisor's state, shared by the UI thread, the reader and stderr tasks of the current
worker and the watchdog. -/
structure State where
  /-- The worker executable and its command line after it (the worker's own starts with
  `--serve`); the fallback's once a launch failed. -/
  cmd : IO.Ref (String × Array String)
  /-- The worker to switch to when the launch fails (`Fallback`); `none` once used. -/
  fallback : IO.Ref (Option Fallback)
  /-- Set from the switch to the fallback until its worker is started (`waitIdle` waits). -/
  switching : IO.Ref Bool
  /-- The worker whose end switched to the fallback (its generation) and the message: its
  reader starts the fallback's worker once it has failed the requests it had. -/
  relaunch : IO.Ref (Option (Nat × Option String))
  /-- The goal timeout (ms); queries wait `queryTimeout`, which is derived from it. -/
  goalTimeoutMs : Nat
  /-- Replace the worker when an `update` changes the import header
  (`IDEIL_WORKER_RESPAWN_ON_HEADER`, on unless `0`). -/
  respawnOnHeader : Bool
  /-- The current worker; `none` before the first spawn, after a kill and after a failed spawn. -/
  conn : IO.Ref (Option Conn)
  /-- Ids (from 1; mutations use them too), pending requests, the write lock, generations and
  the stderr tail. -/
  client : Client.Client Nat Resp
  /-- Serialises mutations: the UI thread and the RSS watchdog both respawn. -/
  mutLock : Std.Mutex Unit
  /-- The worker is parked (`Engine.setParked`): its threads at utility's priority. -/
  parked : IO.Ref Bool
  /-- The document as the editor last gave it: path, version and text (what a respawn replays). -/
  current : IO.Ref (Option (System.FilePath × Nat × String))
  /-- `Protocol.importKey` of the current text. -/
  headerKey : IO.Ref String
  /-- The worker's `busy`, from its latest current push; set at once by a mutation. -/
  busy : IO.Ref Bool
  /-- The version the current worker stated as finished (`EngineStatus.finished` of its latest
  current push), when it is the version it was last given, with the generation of the worker that
  stated it (`Conn.gen`); cleared by every mutation, start, kill and end of a worker. `status`
  reports a finished check only from this, and only of the present worker's generation. -/
  finished : IO.Ref (Option (Nat × Nat))
  /-- The worker's `progressLine`, from its latest current push. -/
  progressLine : IO.Ref (Option Nat)
  /-- The worker's own `lastError` (from `Notify.status`). -/
  workerError : IO.Ref (Option String)
  /-- The worker's diagnostics, from its latest current push (`Engine.diagnostics`). -/
  diags : IO.Ref (Array Diagnostic)
  /-- Supervisor-level failure (worker died, spawn failed). -/
  lastError : IO.Ref (Option String)
  /-- The one-shot note for `EngineStatus.note?` (why the worker was replaced). -/
  note : IO.Ref (Option String)
  /-- The worker's RSS (MB) at the watchdog's last sample, shown in the status label. -/
  rssMb : IO.Ref (Option Nat)
  /-- Set by `shutdown`: the watchdog stops and nothing respawns a worker any more. -/
  stopped : IO.Ref Bool
  /-- When the last `update` was sent (cleared by a respawn): the stuck-worker rule. -/
  updateSentMs : IO.Ref (Option Nat)
  /-- Bumped by every mutation and request sent; the watchdog re-measures its
  reference RSS at the first idle poll after a change. -/
  workEpoch : IO.Ref Nat
  /-- The current worker printed Lean's stack overflow (or deep recursion) report. -/
  sawOverflow : IO.Ref Bool
  /-- A worker that has not said `hello` this long after its spawn is reported
  as not responding (`IDEIL_WORKER_HELLO_MS`, default 10 000). -/
  helloMs : Nat := 10000
  /-- Environment overrides for the worker (tests: a fault for a test build of the worker). -/
  env : Array (String × Option String) := #[]
  /-- The not-responding note was given for the current worker. -/
  helloWarned : IO.Ref Bool
  /-- The RSS growth (MB) a scratch evaluation may add to the worker before it
  is replaced (`IDEIL_SCRATCH_RSS_MB`, default 8192; `off` / `0`: `none`, no cap). -/
  scratchRssCapMb : Option Nat := some 8192
  /-- How often (ms) the worker's RSS is sampled while a scratch evaluation is
  pending (`IDEIL_SCRATCH_RSS_POLL_MS`, default 500). -/
  scratchPollMs : Nat := 500
  /-- Asked before every worker start, the first and every replacement (a restart, a later
  `openDoc`, a header change, the watchdog's), after the old worker was killed: the proof that
  workspace trust allows an engine for the folder now (`Ideil.Rt.Permit.ask .engine`); it throws
  when it does not, and no worker starts without the permit it gives. -/
  gate : IO (Ideil.Rt.Permit .engine)

/-- Appended to the status label while the worker has not said `hello`. -/
def noAnswerTag : String := " [no answer]"
/-- The error a shut-down engine reports (`status`), and why it starts no worker any more: its
document is never shown as checked. -/
def stoppedError : String := "worker shut down: this engine checks nothing any more"
/-- The status detail for a worker that has not said `hello`. -/
def noAnswerNote : String := "worker not responding"
/-- The one-shot note for a worker that has not said `hello` and has used almost no CPU since it
started (`idleSince`): it waits for something, as a process does while macOS asks the user for a
permission. -/
def stalledNote : String :=
  "worker not responding: it has used no CPU since it started, as when a macOS permission \
    prompt is waiting for an answer"
/-- The one-shot note for a worker that has not said `hello` but has been working since it
started: it is still loading (the machine is busy). -/
def slowStartNote : String :=
  "worker not responding yet: it is still starting (the machine is busy)"

/-- Whether a process that used `cpuMs` of CPU time in the `elapsedMs` since it started is idle,
waiting rather than working: no more than its start costs (250 ms), or under 5 % of the time. -/
def idleSince (cpuMs elapsedMs : Nat) : Bool := cpuMs ≤ 250 || cpuMs * 20 < elapsedMs

/-- The one-shot note for worker `pid`, spawned `elapsedMs` ago, that has not said `hello`:
`stalledNote` when its CPU time says it is idle, `slowStartNote` when it has been working,
`noAnswerNote` when its CPU time cannot be read. -/
def noAnswerNoteFor (pid elapsedMs : Nat) : IO String := do
  match ← Ideil.Rt.Proc.sample pid with
  | some (_, some cpu) => return if idleSince cpu elapsedMs then stalledNote else slowStartNote
  | _ => return noAnswerNote

/-- `c` is still the current worker (not replaced or killed since). -/
def isCurrent (st : State) (c : Conn) : IO Bool :=
  return (← st.conn.get).map (·.gen) == some c.gen

/-- Writes one line to `c`'s stdin under the write lock; a failed write sets `lastError` unless
one is set already. -/
def writeLine (st : State) (c : Conn) (line : String) : IO Unit :=
  st.client.write c.toLink (c.stdin.writeAll (Client.lineFrame line)) fun e => do
    -- the reader reports the exit; a write error alone (EPIPE) means the same
    if (← st.lastError.get).isNone then st.lastError.set (some s!"write to worker failed: {e}")

/-- Sends request `id` to the current worker; nothing without one. -/
def send (st : State) (id : Nat) (req : Req) : IO Unit := do
  let some c ← st.conn.get | return
  writeLine st c (encodeLine ({ id, req } : ReqMsg))

/-- Sends a request; its promise resolves with the answer (or an error when the worker dies).
Without a live worker nothing is sent and the promise already holds the error `no worker`, so
the caller gets its default at once instead of after its timeout. -/
def request (st : State) (req : Req) : IO (Nat × IO.Promise (Except String Resp)) := do
  let alive ← match ← st.conn.get with
    | some c => c.alive.get
    | none => pure false
  st.client.request id (refuse? := if alive then none else some "no worker") fun id => do
    st.workEpoch.modify (· + 1)
    send st id req

/-- The answer to `req`, `none` on timeout (a late answer is ignored; nothing is cancelled: the
worker has no cancellation) or error. -/
def call (st : State) (req : Req) (timeoutMs : Nat) : IO (Option Resp) := do
  let (id, p) ← request st req
  match ← st.client.await id p timeoutMs with
  | some (.ok r) => return some r
  | _ => return none

/-- Queries block at most for two goal timeouts in the worker (it first waits for the
processor hand-off), plus the round trip. -/
def queryTimeout (st : State) : Nat := 2 * st.goalTimeoutMs + 2000

/-- Sends worker `c` its level (`State.parked`, `Ideil.Rt.Qos.park`) once it has said `hello`;
nothing for a worker that has not, or that ended. -/
def sendLevel (st : State) (c : Conn) : IO Unit := do
  unless (← c.hello.get) && (← c.alive.get) do return
  if (← c.child.status.get).isSome then return
  -- the pid `hello` reported: the worker itself, also behind a wrapper (`IDEIL_WORKER_EXE`)
  let sig := Ideil.Rt.Qos.parkSignal (← st.parked.get)
  try discard <| sysKill (← c.pid.get).toUInt64 sig catch _ => pure ()

/-- Folds one message of worker `c` into the state: an answer resolves its request; a push older
than `c`'s last mutation is dropped. -/
def handleMsg (st : State) (c : Conn) : Msg → IO Unit
  | .resp id r => st.client.resolve id (.ok r)
  | .notify (.status seq s) => do
    if seq < (← c.seq.get) then return
    st.busy.set s.busy
    st.progressLine.set s.progressLine
    st.workerError.set s.lastError
    -- the worker's statement, kept only for the version this side last gave it
    let version? := (← st.current.get).map (·.2.1)
    -- (with the worker that made it: a statement of a worker since replaced is never read as
    -- the present one's, `status`)
    st.finished.set
      (if s.finished.isSome && s.finished == version? then s.finished.map (·, c.gen) else none)
  | .notify (.diagnostics seq ds) => do
    if seq < (← c.seq.get) then return
    st.diags.set ds
  | .notify (.hello pid) => do
    c.pid.set pid
    c.hello.set true
    -- the worker started: its launch can no longer fail over to the fallback
    st.fallback.set none
    if ← st.parked.get then sendLevel st c

/-- How long the reader waits, once the worker's output ended, for its exit code and the rest of
its stderr (the crash report) before reporting the exit (ms). -/
def exitReportMs : Nat := 1000

/-- Kills the worker (if any) and closes its stdin. Its reader then sees EOF but is no longer
current. -/
def kill (st : State) (why : String := "worker restarted") : IO Unit := do
  let some c ← st.conn.get | return
  st.finished.set none
  st.client.kill c.toLink (st.conn.set none) (why := why) do
    try c.child.kill catch _ => pure ()
    st.client.writeLock.atomically (m := IO) (c.stdin.close)

/-- The worker's stderr into the tail (and whether it reported a stack overflow), until it
ends. -/
def stderrLoop (st : State) (c : Conn) (rd : LineReader) (fd : Fd) : IO Unit :=
  Client.readLoop rd.next (s := ()) (fun () line => do
      if ← isCurrent st c then
        st.client.pushTail line.trimAsciiEnd.copy
        if (line.splitOn "Stack overflow").length > 1 ||
            (line.splitOn "deep recursion was detected").length > 1 then
          st.sawOverflow.set true)
    (do
      fd.close
      c.stderrDone.set true)

/-- A mutation: answered by the worker, never awaited (the answer is dropped). -/
def mutate (st : State) (req : Req) : IO Unit := do
  let some c ← st.conn.get | return
  unless ← c.alive.get do return
  c.seq.modify (· + 1)
  st.busy.set true
  st.finished.set none
  st.workEpoch.modify (· + 1)
  let id ← st.client.allocId
  send st id req

/-- Sends the current document to a fresh worker, at the current version. -/
def replay (st : State) : IO Unit := do
  let some (path, version, text) ← st.current.get | return
  mutate st (.openDoc path text)
  if version > 0 then mutate st (.update version text)
  if let some c ← st.conn.get then c.hasDoc.set true

/-! The worker's start, its reader, and the switch to the fallback, which starts a worker again
from the reader: one mutual block. -/

/-- The diagnostics shown when a message of the worker was longer than the line cap and was lost
(the worker cuts its messages to fit, `Worker.capMessages`, so this is a defence): one error at
the file's start that says so, so the file never looks checked with its messages missing. -/
def lostMessagesDiag : Diagnostic :=
  { range := { start := ⟨0, 0⟩, stop := ⟨0, 0⟩ }, severity := .error,
    message := s!"The engine's report for this file was larger than \
      {Ideil.Rt.IO.maxLineBytes / (1024 * 1024)} MiB and was lost: its messages are not shown. \
      Edit the file (or restart the engine) to check it again." }

mutual

/-- Kills the current worker, if any, and starts a new one with empty state (no document yet),
with its waiter, reader and stderr tasks. Throws when the process cannot be started. -/
partial def spawn (st : State) : IO Unit := do
  kill st
  let permit ← st.gate
  let gen ← st.client.nextGen
  st.client.stderrTail.set #[]
  st.sawOverflow.set false
  let (cmd, args) ← st.cmd.get
  let sa : SpawnArgs := {
    cmd
    args
    env := st.env
    stdin := .piped
    stdout := .piped
    stderr := .piped
  }
  let child ← permit.spawn sa
  let (some stdin, some stdout, some stderr) := (child.stdin?, child.stdout?, child.stderr?)
    | throw <| .userError "worker spawn: missing pipe"
  let c : Conn := { toLink := ← Client.Link.new gen, child, stdin, seq := ← IO.mkRef 0,
                    hasDoc := ← IO.mkRef false, spawnedMs := ← IO.monoMsNow,
                    baseline := ← IO.mkRef none, idleRef := ← IO.mkRef none,
                    hello := ← IO.mkRef false, pid := ← IO.mkRef child.pid.toNat }
  st.helloWarned.set false
  -- a worker that has checked nothing: busy until it says otherwise for a document (`replay`
  -- follows under the same lock; a reader of the status in between sees no finished check)
  st.finished.set none
  st.busy.set true
  st.conn.set (some c)
  st.progressLine.set none
  st.workerError.set none
  st.diags.set #[]
  st.rssMb.set none
  st.updateSentMs.set none
  c.watchExit child.wait
  Client.background do
    readerLoop st c (← LineReader.new stdout) stdout
  Client.background do
    stderrLoop st c (← LineReader.new stderr) stderr

/-- New worker with the current document. Call under `mutLock`. Once the engine was shut down
(`stopped`) nothing starts: the engine reports `stoppedError` instead, so a stopped engine that is
still asked to elaborate (an `openDoc`, an `update` that changes the header, a restart) never runs a
worker that nothing would stop. -/
partial def respawn (st : State) : IO Unit := do
  if ← st.stopped.get then
    st.lastError.set (some stoppedError)
    return
  st.lastError.set none
  try
    spawn st
    replay st
  catch e =>
    st.lastError.set (some s!"worker spawn failed: {e}")

/-- When worker `c` ended with the fallback's launch-failure status before it said `hello`: the
fallback becomes the worker command and `c`'s reader is to start its worker (`relaunch`); `true`
then (the exit is not reported as a crash). -/
partial def switchToFallback (st : State) (c : Conn) (code? : Option UInt32) (tail : String) :
    IO Bool := do
  -- a worker already replaced (by an `openDoc` that found it ended) is not the one to judge
  unless ← isCurrent st c do return false
  let some fb ← st.fallback.get | return false
  -- any other end of the first worker: the fallback no longer applies
  st.fallback.set none
  unless code? == some fb.code && !(← c.hello.get) do return false
  if ← st.stopped.get then return false
  st.switching.set true
  st.cmd.set (fb.exe, fb.args)
  st.relaunch.set (some (c.gen, ← fb.onSwitch tail))
  return true

/-- After worker `c`'s end was reported and its requests failed: the fallback's worker with the
current document, when `c`'s end switched to it (`switchToFallback`), and the message as the
one-shot note. Started only now, so that no request to the new worker is failed with `c`'s. -/
partial def relaunchAfter (st : State) (c : Conn) : IO Unit := do
  let some (g, note?) ← st.relaunch.get | return
  unless g == c.gen do return
  st.relaunch.set none
  try
    st.mutLock.atomically (m := IO) do
      if (← st.stopped.get) then return
      respawn st
      if let some n := note? then st.note.set (some n)
  finally st.switching.set false

/-- The worker's stdout, one message per line, until it ends; then the exit report (Lean's
stack overflow report is followed by a backtrace that would fill the tail, so it is reported by
name). Lines that are not messages are stray output of the worker and go to the tail; a message cut
at the line cap replaces the diagnostics with `lostMessagesDiag` and ends the busy state: the status
it may have carried (the worker's last, when the check had ended) is lost with it, and a worker
still checking sends its next status anyway. -/
partial def readerLoop (st : State) (c : Conn) (rd : LineReader) (fd : Fd) : IO Unit :=
  Client.readLoop rd.next (s := ()) (fun () line => do
      if ← isCurrent st c then
        if !line.trimAscii.isEmpty then
          match decodeLine (α := Msg) line with
          | .ok m => try handleMsg st c m catch e => st.client.pushTail s!"bad message: {e}"
          | .error _ =>
            if line.endsWith (truncationMarker rd.maxLine) then
              st.diags.set #[lostMessagesDiag]
              st.busy.set false
              st.progressLine.set none
            st.client.pushTail (line.take 200).copy)
    (do
      c.alive.set false
      if ← isCurrent st c then st.finished.set none
      fd.close
      st.client.endOfOutput c.toLink (isCurrent st c) exitReportMs (stderr := true)
        (fun code tail => do
          if ← switchToFallback st c code tail then return
          if ← st.sawOverflow.get then
            st.lastError.set (some s!"worker exited: stack overflow{Client.exitSuffix code}")
          else
            st.lastError.set (some (Client.exitReport "worker" code tail))
          st.busy.set false
          st.progressLine.set none)
        "worker exited"
      relaunchAfter st c)

end

/-- The orderly shutdown (`Client.stop`): the `shutdown` request, then the kill. -/
def shutdown (st : State) : IO Unit := do
  st.stopped.set true
  let some c ← st.conn.get | return
  Client.stop (some c.toLink)
    (do
      let (id, p) ← request st .shutdown
      discard <| st.client.await id p Client.shutdownReplyMs)
    -- detach first so the reader does not report the expected EOF as a crash
    (st.conn.set (some { c with gen := 0 }))
    (kill st "worker shut down")

/-- The environment variable `name` as a number; `default` when unset or not a number. -/
def envNat (name : String) (default : Nat) : IO Nat := do
  return ((← IO.getEnv name).bind String.toNat?).getD default

/-! ### Watchdog policy

Pure, so `ideil-engine-test` checks it on made-up samples. A worker's memory is judged against
its own `baseline`: the RSS when its first elaboration after an import went idle (a Mathlib
import alone is 2–6 GB). An idle worker with no request in flight is replaced when it grew by
more than `growthMb` over the baseline, or when it is above the hard cap `hardMb` (60 % of the
physical memory by default); a cap that the baseline already exceeds only applies as growth.
Never within `graceMs` of a spawn, and at most one RSS respawn per `minGapMs`. -/

/-- The watchdog's thresholds (`create` reads them from `IDEIL_WORKER_*`). -/
structure WatchCfg where
  /-- Growth (MB) over the reference an idle worker may have (`IDEIL_WORKER_GROWTH_MB`). -/
  growthMb : Nat := 2048
  /-- The hard cap (MB) on an idle worker's RSS (`IDEIL_WORKER_MAX_RSS_MB`; `create` defaults it
  to `defaultHardMb`). -/
  hardMb : Nat := 14000
  /-- No RSS respawn this soon (ms) after a spawn (`IDEIL_WORKER_GRACE_MS`). -/
  graceMs : Nat := 5000
  /-- At least this long (ms) between two RSS respawns (`IDEIL_WORKER_RESPAWN_GAP_MS`). -/
  minGapMs : Nat := 60000
  /-- How long (ms) after an update a hot idle worker counts as stuck (`IDEIL_WORKER_STUCK_MS`). -/
  stuckMs : Nat := 5000
  /-- CPU time (ms) an idle worker must burn, over consecutive busy polls, to count as stuck. -/
  stuckCpuMs : Nat := 2000
  /-- A poll in which an idle worker used less than this share (percent) of the poll's wall time
  ends its run of busy polls: an idle worker uses next to nothing. -/
  stuckFloorPct : Nat := 5
  deriving Repr, Inhabited

/-- One watchdog poll. -/
structure WatchSample where
  /-- The time of the poll (ms, `IO.monoMsNow`). -/
  nowMs : Nat
  /-- The worker's RSS (MB). -/
  rssMb : Nat
  /-- The worker has a document and reports it idle (`busy = false` for the current version). -/
  idle : Bool
  /-- An awaited request (goals, kernel check, audit, code actions, …) is pending. -/
  inFlight : Bool := false
  /-- When the worker was spawned (ms). -/
  spawnedMs : Nat := 0
  /-- When the watchdog last replaced a worker for its RSS. -/
  lastKillMs? : Option Nat := none
  /-- The worker's baseline (`Conn.baseline`); `none` until it is measured. -/
  baseline? : Option Nat := none
  /-- The RSS at the last idle point after work (`none`: the baseline). -/
  ref? : Option Nat := none
  /-- An update or a request went out since the previous idle poll of this worker. -/
  worked : Bool := false
  deriving Repr, Inhabited

/-- What one watchdog poll decides. -/
inductive WatchAct where
  /-- Nothing. -/
  | none
  /-- The first idle poll after an import: `mb` becomes the worker's baseline. -/
  | setBaseline (mb : Nat)
  /-- The first idle poll after work: growth is measured from this RSS from then on. -/
  | rebase (mb : Nat)
  /-- Replace the worker, which is at `mb` MB against its `baseline`. -/
  | kill (mb baseline : Nat)
  deriving Repr, BEq, Inhabited

/-- The RSS above which an idle worker with this baseline is replaced, growth measured from `ref`
(the RSS at the last idle point after work; default the baseline). Never below `ref`: a hard cap
the fresh worker's baseline already exceeds only allows `growthMb` more. -/
def watchLimit (cfg : WatchCfg) (baseline : Nat) (ref : Nat := baseline) : Nat :=
  let growth := ref + cfg.growthMb
  if baseline ≥ cfg.hardMb then growth else min growth cfg.hardMb

/-- The watchdog's decision on one sample. What an elaboration or a request grew while it ran is
never held against the worker (an `exact?` builds the library-search cache, +2 GB on Mathlib):
the first idle poll after work re-measures the reference (`rebase`), and the growth limit
applies from there. The hard cap still applies to that poll, against the post-import
baseline. -/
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
        if s.rssMb > watchLimit cfg b (s.ref?.getD b) then .kill s.rssMb b
        else .none

/-- The run of consecutive polls in which an idle worker with nothing in flight kept using CPU:
how many polls and how much CPU time (ms) they used. -/
structure StuckRun where
  /-- Polls in the run. -/
  polls : Nat := 0
  /-- CPU time (ms) the worker used during them. -/
  cpuMs : Nat := 0
  deriving Repr, BEq, Inhabited

/-- Folds one poll into the run: `wallMs` and `cpuMs` are the wall and CPU time since the previous
poll of the same worker. A poll that is not idle, has a request in flight, or used less than
`stuckFloorPct` of its wall time ends the run. CPU time, not a share of a core: on a saturated
machine a runaway loop gets a fraction of a core but still adds up, while an idle worker adds
nothing however busy the machine is. -/
def stuckStep (cfg : WatchCfg) (run : StuckRun) (idle inFlight : Bool) (wallMs cpuMs : Nat) :
    StuckRun :=
  if idle && !inFlight && wallMs > 0 && cpuMs * 100 ≥ wallMs * cfg.stuckFloorPct then
    { polls := run.polls + 1, cpuMs := run.cpuMs + cpuMs }
  else {}

/-- Whether the worker is stuck: it reports the current version idle, nothing is in flight, it
used at least `stuckCpuMs` of CPU over two or more consecutive polls (`stuckStep`), and the last
update went out `stuckMs` or more ago: the previous elaboration (an interpreted loop never checks
for cancellation) did not stop. -/
def stuckDecide (cfg : WatchCfg) (nowMs : Nat) (updateSentMs? : Option Nat)
    (idle inFlight : Bool) (run : StuckRun) : Bool :=
  idle && !inFlight && run.polls ≥ 2 && run.cpuMs ≥ cfg.stuckCpuMs &&
    updateSentMs?.any (fun u => nowMs ≥ u + cfg.stuckMs)

export Ideil.Rt.Proc (parseCpuTime)

/-- Hard cap default: 60 % of `sysctl -n hw.memsize` (14 000 MB when unknown). -/
def defaultHardMb : IO Nat := do
  let sa : SpawnArgs :=
    { cmd := if System.Platform.isOSX then "/usr/sbin/sysctl" else "sysctl",
      args := #["-n", "hw.memsize"] }
  let o? ← try Ideil.Rt.IO.runUngated sa (timeoutMs? := some 2000) catch _ => pure none
  match o?.bind (·.stdout.trimAscii.toString.toNat?) with
  | some b => return b / 1048576 * 6 / 10
  | none => return 14000

/-- RSS (MB) and CPU time (ms) of `pid`; `fake?` (the test build's `workerRssFake` hook: a file)
replaces the RSS by the number in that file. -/
def sample (pid : Nat) (fake? : Option String) : IO (Option (Nat × Nat)) := do
  let some (kb, cpu?) ← Ideil.Rt.Proc.sample pid | return none
  let mb ← match fake? with
    | some f => do
      let t ← try Ideil.Rt.IO.readFile f catch _ => pure ""
      pure (t.trimAscii.toString.toNat?.getD (kb / 1024))
    | none => pure (kb / 1024)
  return some (mb, cpu?.getD 0)

/-- Every `pollMs`: the worker's RSS and CPU time (`Ideil.Rt.Proc.sample`); `watchDecide` and
`stuckDecide`. -/
partial def watchdog (st : State) (pollMs : Nat) (cfg : WatchCfg) : IO Unit := do
  let fake? := (← Ideil.Rt.TestHooks.get .workerRssFake).filter (!·.isEmpty)
  let mut waited := 0
  let mut lastKill? : Option Nat := none
  -- (worker gen, ms, cpu ms) of the previous poll, and the run of busy idle polls
  let mut prev? : Option (Nat × Nat × Nat) := none
  let mut run : StuckRun := {}
  -- (worker gen, work epoch) at the previous idle poll
  let mut seenWork : Option (Nat × Nat) := none
  repeat
    if ← st.stopped.get then return
    IO.sleep 100
    waited := waited + 100
    if waited < pollMs then continue
    waited := 0
    let some c ← st.conn.get | continue
    unless ← c.alive.get do continue
    let some (mb, cpu) ← sample (← c.pid.get) fake? | continue
    unless ← isCurrent st c do continue
    st.rssMb.set (some mb)
    let now ← IO.monoMsNow
    let idle := (← c.hasDoc.get) && !(← st.busy.get) &&
      (← st.finished.get).any (·.2 == c.gen)
    let inFlight ← st.client.inFlight
    -- wall and CPU time since the last poll (same worker only)
    let (wallMs, cpuMs) := match prev? with
      | some (g, t0, c0) => if g == c.gen then (now - t0, cpu - c0) else (0, 0)
      | none => (0, 0)
    prev? := some (c.gen, now, cpu)
    run := stuckStep cfg run idle inFlight wallMs cpuMs
    if stuckDecide cfg now (← st.updateSentMs.get) idle inFlight run then
      st.mutLock.atomically (m := IO) do
        if (← isCurrent st c) && !(← st.client.inFlight) then
          respawn st
          st.note.set (some "worker restarted (previous elaboration did not stop)")
      run := {}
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
        if (← isCurrent st c) && !(← st.client.inFlight) && !(← st.busy.get) then
          respawn st
          st.note.set (some s!"worker restarted at {mb} MB (baseline {b} MB)")
          return true
        return false
      if killed then lastKill? := some now

/-- The worker executable: the test build's `workerExe` hook (`IDEIL_WORKER_EXE`,
`Ideil.Rt.TestHooks`; the product reads none), else `ideil-engine` next to this program; in the
test build only, else the one on `PATH`. Throws when none exists. -/
def findWorker : IO String := do
  if let some e ← Ideil.Rt.TestHooks.get .workerExe then
    if !e.isEmpty then return e
  if let some d := (← IO.appPath).parent then
    let p := d / "ideil-engine"
    if ← fileExists p then return p.toString
  -- `PATH` only in the test build: the product runs the worker beside it and no other, so no
  -- folder on the `PATH` of the app's environment can supply the program that elaborates
  if ← Ideil.Rt.TestHooks.isTestBuild then
    for dir in ((← IO.getEnv "PATH").getD "").splitOn ":" do
      if dir.isEmpty then continue
      let p := System.FilePath.mk dir / "ideil-engine"
      if ← fileExists p then return p.toString
  throw <| .userError "ideil-engine (the engine worker) not found beside this program"

/-- `IDEIL_SCRATCH_RSS_MB`: the growth cap of a scratch evaluation in MB
(default 8192); `off` or `0` disables it. -/
def scratchRssCapFromEnv : IO (Option Nat) := do
  match (← IO.getEnv "IDEIL_SCRATCH_RSS_MB").map (·.trimAscii.toString) with
  | some "off" | some "0" => return none
  | some v => return some (v.toNat?.getD 8192)
  | none => return some 8192

/-- The supervised engine running worker `exe`. `args`: the worker's command line after the
executable (`Worker.Args.toList`, starting with `--serve`, after a launcher's own arguments).
`fallback?`: the worker to run instead when this one cannot be launched (`Fallback`). `note?`: a
message the engine's first status carries (`EngineStatus.note?`). `gate`: asked before every
worker start (`State.gate`). Spawns the worker now; throws
when it cannot be started. -/
def create (exe : System.FilePath) (args : Array String) (goalTimeoutMs : Nat := 5000)
    (env : Array (String × Option String) := #[]) (helloMs? : Option Nat := none)
    (scratchRssCapMb? : Option (Option Nat) := none) (fallback? : Option Fallback := none)
    (note? : Option String := none) (gate : IO (Ideil.Rt.Permit .engine)) : IO Engine := do
  let helloMs ← match helloMs? with
    | some n => pure n
    | none => envNat "IDEIL_WORKER_HELLO_MS" 10000
  -- the scratch memory cap (tests pass theirs)
  let scratchRssCapMb ← match scratchRssCapMb? with
    | some c => pure c
    | none => scratchRssCapFromEnv
  let scratchPollMs ← envNat "IDEIL_SCRATCH_RSS_POLL_MS" 500
  let st : State := {
    helloMs, env, gate, helloWarned := ← IO.mkRef false
    scratchRssCapMb, scratchPollMs := max 50 scratchPollMs
    cmd := ← IO.mkRef (exe.toString, args), fallback := ← IO.mkRef fallback?, goalTimeoutMs
    switching := ← IO.mkRef false, relaunch := ← IO.mkRef none
    respawnOnHeader := (← IO.getEnv "IDEIL_WORKER_RESPAWN_ON_HEADER") != some "0"
    conn := ← IO.mkRef none
    client := ← Client.Client.new 1
    mutLock := ← Std.Mutex.new ()
    parked := ← IO.mkRef false
    current := ← IO.mkRef none
    headerKey := ← IO.mkRef ""
    busy := ← IO.mkRef false
    finished := ← IO.mkRef none
    progressLine := ← IO.mkRef none
    workerError := ← IO.mkRef none
    diags := ← IO.mkRef #[]
    lastError := ← IO.mkRef none
    note := ← IO.mkRef note?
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
  -- the export and the re-check are not bounded by the goal timeout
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
        -- an import in the same worker: its baseline is measured again
        if key != (← st.headerKey.get) then
          st.headerKey.set key
          if let some c ← st.conn.get then
            c.baseline.set none
            c.idleRef.set none
        mutate st (.update version text)
        st.updateSentMs.set (some (← IO.monoMsNow))
    status := do
      let (pid, alive) ← match ← st.conn.get with
        | some c => pure (s!" (pid {← c.pid.get})", ← c.alive.get)
        | none => pure ("", false)
      let rss := match ← st.rssMb.get with | some mb => s!" rss={mb}M" | none => ""
      -- a shut-down engine holds no worker: never idle and clean
      let err := (← st.lastError.get) <|> (← st.workerError.get)
      let lastError := if ← st.stopped.get then some stoppedError else err
      let note? ← st.note.modifyGet fun n => (n, none)
      -- a worker that never said `hello` (blocked before it started, e.g. by a
      -- macOS permission prompt, or slow under load): the label says so, the note once, which
      -- names a permission prompt only when the worker has been idle (`noAnswerNoteFor`)
      let now ← IO.monoMsNow
      let noAnswer? ← match ← st.conn.get with
        | some c => do
          let late := (← c.alive.get) && !(← c.hello.get) && now ≥ c.spawnedMs + st.helloMs
          let pid ← c.pid.get
          pure (if late then some (pid, now - c.spawnedMs) else none)
        | none => pure none
      let noAnswer := noAnswer?.isSome
      let note? ← if noAnswer && !(← st.helloWarned.get) then do
          st.helloWarned.set true
          let (pid, elapsed) := noAnswer?.getD (0, 0)
          pure (some (← noAnswerNoteFor pid elapsed))
        else pure note?
      -- a worker whose output ended is not idle: until its exit is reported (`lastError`, after
      -- the reader waited for its exit code) the engine is busy finding out, never finished
      let ending := !alive && lastError.isNone && (← st.conn.get).isSome
      -- the run: the workers started so far; a finished check is the statement of that run's
      -- worker only (one a worker since replaced left behind is not the present run's)
      let run ← st.client.genCounter.get
      -- finished: the live worker's own statement for the version it was last given
      let finished ← if alive && lastError.isNone then
          pure (((← st.finished.get).filter (·.2 == run)).map (·.1))
        else pure none
      return { busy := (alive && (← st.busy.get)) || ending,
               progressLine := ← st.progressLine.get,
               lastError, label := s!"supervised{pid}{rss}{if noAnswer then noAnswerTag else ""}",
               note?, finished, run }
    runs := st.client.genCounter.get
    inputs := do
      match ← call st .inputs q with
      | some (.inputs i) => return i
      -- no answer is no statement about the inputs: the caller is told so, not "not tracked"
      | _ => throw (IO.userError "the worker gave no answer about its inputs")
    diagnostics := st.diags.get
    goalsAt := fun pos => do
      match ← call st (.goalsAt pos) q with
      | some (.goals g) => return g
      | _ => return none
    waitIdle := fun t => do
      -- while a launch may still fail over to the fallback (no worker said `hello` yet) or the
      -- switch is under way, a failed answer is not the end: ask the next worker; also when the
      -- switch was made and its worker started while this call was failing (a slow caller)
      let t0 ← IO.monoMsNow
      repeat
        let left := t - min t ((← IO.monoMsNow) - t0)
        let pending ← (·.isSome) <$> st.fallback.get
        let gen ← st.client.genCounter.get
        match ← call st (.waitIdle left) (left + 2000) with
        | some (.bool b) => return b
        | _ =>
          let switched := pending && (← st.client.genCounter.get) != gen
          let launching := (← st.fallback.get).isSome || (← st.switching.get) || switched
          if !launching || left == 0 then return false
          IO.sleep 50
      return false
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
    auditDecls := do
      match ← call st .auditDecls q with
      | some (.audit a) => return a
      | _ => return none
    verify := fun checker timeoutMs => do
      -- the export runs before the checker's own timeout starts
      match ← call st (.verify checker timeoutMs) (timeoutMs + kernelTimeout) with
      | some (.verdict v) => return v
      | _ => return none
    hoverGoalTerm := fun pos g part line col width => do
      match ← call st (.hoverGoalTerm pos g part line col width) q with
      | some (.goalHover h) => return h
      | _ => return none
    codeActionsAt := fun r => do
      -- An empty range may run `exact?` in the worker, which has its own time bound.
      let t := if r.start == r.stop then q + exactTimeoutMs st.goalTimeoutMs else q
      match ← call st (.codeActionsAt r) t with
      | some (.codeActions cas) => return cas
      | _ => return #[]
    -- The worker waits a goal timeout for the file and bounds the commands by two more.
    -- A timed-out evaluation keeps spinning in the worker (interpreted code is not
    -- cancellable), so the worker is replaced at once (`respawn` replays the document); the
    -- next scratch command runs in the new worker.
    -- While the answer is pending the worker's RSS is sampled every `scratchPollMs`; growth
    -- beyond `scratchRssCapMb` over the RSS at the start replaces the worker at once (a runaway
    -- reached 44 GB inside the 10 s window), with its own answer.
    setParked := fun p => do
      st.parked.set p
      if let some c ← st.conn.get then sendLevel st c
    memoryMb := st.rssMb.get
    evalScratch := fun t => do
      let restart (why : String) : IO Unit := do
        if ← st.stopped.get then return  -- a scratch pending at shutdown must not spawn a worker
        st.mutLock.atomically (m := IO) (respawn st)
        st.note.set (some s!"worker restarted ({why})")
      let (id, p) ← request st (.evalScratch t)
      let pid? ← (← st.conn.get).mapM fun c => c.pid.get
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
        st.client.forget id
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
        st.client.forget id
        restart "no answer to a scratch evaluation"
        return #[scratchError "scratch: no answer from the worker; the worker was restarted"]
  }

end Ideil.Engine.Supervised
